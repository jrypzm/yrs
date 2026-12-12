// The bot's brain. A classic alpha-beta negamax search with iterative deepening, a transposition table,
// quiescence search (so it doesn't stop counting in the middle of a capture sequence), move ordering,
// and a check extension. Everything is time-boxed so it always answers quickly on an A9 / iPhone 6s and
// never hangs. Difficulty is set by how deep it looks and how much "noise" nudges it off the best move.
//
// Pure Swift, no UIKit — runs on a background thread; the caller hands in a position and gets a move back.

import Foundation

final class Engine {

    enum Level: String, CaseIterable { case easy, medium, hard, extreme
        var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    private struct Config { let maxDepth: Int; let timeMs: Int; let noise: Int; let randomChance: Double; let useBook: Bool }
    // Search budgets are kept short on purpose: the bot's "thinking" pause is mostly a calm, human-feeling
    // wait added by the game screen (1–2.5 s), not a long CPU burn. Extreme still searches as deep as it can
    // in ~1.9 s, so even the strongest bot answers in about two seconds on an iPhone 6s.
    private func config(_ level: Level) -> Config {
        switch level {
        case .easy:    return Config(maxDepth: 2,  timeMs: 300,  noise: 0, randomChance: 0, useBook: false)
        case .medium:  return Config(maxDepth: 4,  timeMs: 600,  noise: 0, randomChance: 0, useBook: true)
        case .hard:    return Config(maxDepth: 8,  timeMs: 1200, noise: 12,  randomChance: 0.0,  useBook: true)
        case .extreme: return Config(maxDepth: 30, timeMs: 1900, noise: 0,   randomChance: 0.0,  useBook: true)
        }
    }

    /// What a search found: the best move, its score for the side to move (centipawns; ±(MATE − plies)
    /// for a forced mate) and how deep it got.
    struct Analysis { var move: Move?; var score: Int; var depth: Int }

    // Transposition table.
    private struct TTEntry { var key: UInt64 = 0; var move: UInt16 = 0; var depth: Int16 = 0; var score: Int16 = 0; var flag: UInt8 = 0 }
    private let ttBits = 18          // 4 MB: only Easy/Medium and the no-Stockfish fallback use it
    private var tt: [TTEntry]
    private var ttMask: UInt64 { UInt64(tt.count - 1) }

    private var killers: [[UInt16]] = Array(repeating: [0, 0], count: Engine.maxPly)
    private var nodes = 0
    private var deadline = DispatchTime.now()
    private var aborted = false
    private var noiseAmp = 0
    private var nodeLimit = 600_000
    private var salt: UInt64 = 0
    /// Every root move with its score from the last fully completed iteration (best first).
    private(set) var lastRootScores: [(Move, Int)] = []

    static let INF = 1_000_000
    static let MATE = 30_000
    static let MATE_THRESHOLD = 29_000
    static let maxPly = 64

    init() { tt = [] }       // the table is only allocated if this engine actually searches

    // MARK: - Public entry point

    /// The move the bot chooses for the side to move in `position`, at the given difficulty.
    /// `budgetMs` caps the search (the bot's clock in timed games). Blocking — call it off the main thread.
    func bestMove(for position: Position, level: Level, budgetMs: Int? = nil) -> Move? {
        let pos = position.copy()                 // never disturb the caller's position
        let legal = pos.legalMoves()
        if legal.isEmpty { return nil }
        if legal.count == 1 { return legal[0] }

        let cfg = config(level)
        let saving = Power.saving
        func cap(_ ms: Int) -> Int { min(saving ? ms / 2 : ms, budgetMs ?? Int.max) }
        if cfg.useBook, !pos.chess960, let bm = Book.move(for: pos, among: legal) { return bm }
        // Hard and Extreme are Stockfish: Hard limited to ~1800 Elo, Extreme at full strength. In the first
        // few moves Extreme picks among its top three (within 0.25 pawns) so games don't all repeat.
        if level == .hard || level == .extreme, Stockfish.available {
            let fen = pos.fen()
            let opening = pos.fullmove <= 6
            if level == .hard, let r = Stockfish.search(fen: fen, limits: .init(depth: 18, nodes: 600_000, movetime: cap(900)), elo: 1800, chess960: pos.chess960),
               let m = pos.move(uci: r.best) { return m }
            if level == .extreme, let r = Stockfish.search(fen: fen, limits: .init(depth: 40, nodes: 2_500_000, movetime: cap(1800)),
                                                          elo: nil, multiPV: opening ? 3 : 1, chess960: pos.chess960) {
                let good = r.lines.filter { $0.score >= r.score - 25 }.compactMap { pos.move(uci: $0.move) }
                if opening, let pick = good.randomElement() { return pick }
                if let m = pos.move(uci: r.best) { return m }
            }
        }
        if level == .easy || level == .medium {
            // Human-like: score every move honestly, then choose like a club player would (see `humanPick`).
            let a = root(pos, legal: legal, maxDepth: cfg.maxDepth, timeMs: cap(cfg.timeMs), noise: 0, nodeLimit: 300_000, margin: 800)
            return humanPick(pos, scored: lastRootScores, best: a.move, level: level)
        }
        return root(pos, legal: legal, maxDepth: cfg.maxDepth, timeMs: cap(cfg.timeMs), noise: cfg.noise, nodeLimit: 600_000).move
    }

    /// How Pip (Easy) and Rook (Medium) choose a move from honestly scored candidates.
    ///  • Mostly a weighted pick among moves close to the best (Easy tolerates ~1.2 pawns, Medium ~0.4).
    ///  • Human errors: Easy sometimes grabs a "natural" move (a capture, a check, a pawn push) that is
    ///    worse, and once in a while plays something loose; Medium occasionally plays a 0.6–1.5 pawn
    ///    inaccuracy but never a move that loses ~a queen (score ≥ 7 pawns below the best), never misses a
    ///    mate in one, and never walks into a forced mate when the best move avoids it.
    /// Scores come from a noise-free search, so the "error" is a choice, not a broken evaluation.
    func humanPick(_ pos: Position, scored: [(Move, Int)], best: Move?, level: Level) -> Move? {
        guard !scored.isEmpty else { return best }
        let top = scored[0].1
        if top > Engine.MATE_THRESHOLD { return scored[0].0 }            // both bots take a mate they see
        let worst = top <= -Engine.MATE_THRESHOLD
        func noMate(_ s: Int) -> Bool { worst || s > -Engine.MATE_THRESHOLD }   // don't walk into mate if avoidable
        let roll = Double.random(in: 0..<1)
        var pool: [(Move, Int)]
        var temp: Double
        switch level {
        case .easy:
            if roll < 0.06 {                                              // a loose move: anything not losing > a rook
                pool = scored.filter { $0.1 >= top - 550 && noMate($0.1) }
                if let m = pool.randomElement()?.0 { return m }
            }
            if roll < 0.22 {                                              // the "natural" move a beginner sees first
                pool = scored.filter { s in
                    let m = s.0
                    let natural = pos.board[m.to] != nil || m.flag == .promotion || (pos.board[m.from]?.kind == .pawn && Double.random(in: 0..<1) < 0.4)
                    return natural && s.1 >= top - 350 && noMate(s.1)
                }
                if let m = pool.randomElement()?.0 { return m }
            }
            pool = scored.filter { $0.1 >= top - 120 && noMate($0.1) }
            temp = 70
        default:
            if roll < 0.10 {                                              // an inaccuracy, never a big blunder
                pool = scored.filter { $0.1 < top - 50 && $0.1 >= top - 150 && noMate($0.1) }
                if let m = pool.randomElement()?.0 { return m }
            }
            pool = scored.filter { $0.1 >= top - 40 && noMate($0.1) }
            temp = 22
        }
        pool = pool.filter { $0.1 > top - 700 }                           // the hard floor: never throw a queen away
        if pool.isEmpty { return scored[0].0 }
        // Softmax over the pool: better moves are much likelier, but not certain.
        let weights = pool.map { exp(Double($0.1 - top) / temp) }
        var r = Double.random(in: 0..<weights.reduce(0, +))
        for (i, w) in weights.enumerated() { r -= w; if r <= 0 { return pool[i].0 } }
        return pool[0].0
    }

    // MARK: - Analysis (coach, hints, threats, review): fixed depth, hard caps, cached by position

    /// Search effort levels. The coach grades both sides of a move at the same fixed depth, so a grade never
    /// depends on how fast the phone happened to be. Low Power Mode / a hot phone use shallower searches.
    enum Depth {
        static var coach: Int { Power.saving ? 9 : 12 }
        static var hint: Int { Power.saving ? 9 : 12 }
        static var threat: Int { Power.saving ? 8 : 10 }
        static var quick: Int { Power.saving ? 8 : 10 }
        static var deep: Int { Power.saving ? 11 : 15 }
    }

    private struct Cached { var a: Analysis; var effort: Int }
    private var cache: [String: Cached] = [:]

    /// Position identity for the cache: placement, side, castling, en passant and the fifty-move counter.
    static func cacheKey(_ p: Position) -> String {
        let f = p.fen().split(separator: " ")
        return f.prefix(5).joined(separator: " ")
    }

    /// An honest, full-strength look at a position (no noise, no book) for the coach, hints and reviews.
    /// Searches to `depth` with a hard node and time cap; the answer is cached for the position.
    func analyse(_ position: Position, depth: Int) -> Analysis {
        let pos = position.copy()
        let key = Engine.cacheKey(pos)
        if let c = cache[key], c.effort >= depth { return c.a }
        let legal = pos.legalMoves()
        var a: Analysis
        if legal.isEmpty {
            a = Analysis(move: nil, score: pos.isCheck ? -Engine.MATE : 0, depth: 99)
        } else {
            let saving = Power.saving
            let timeCap = saving ? 700 : 1600
            if Stockfish.available,
               let r = Stockfish.search(fen: pos.fen(), limits: .init(depth: depth, nodes: saving ? 300_000 : 900_000, movetime: timeCap), chess960: pos.chess960) {
                a = Analysis(move: pos.move(uci: r.best) ?? legal[0], score: r.score, depth: r.depth)
            } else {
                a = root(pos, legal: legal, maxDepth: max(2, min(7, depth / 2)), timeMs: min(timeCap, 900), noise: 0, nodeLimit: 400_000)
            }
        }
        if cache.count > 4000 { cache.removeAll(keepingCapacity: true) }
        cache[key] = Cached(a: a, effort: depth)
        return a
    }

    /// A cached answer only (no search) — for the UI to check without waiting.
    func cached(_ position: Position, depth: Int) -> Analysis? {
        guard let c = cache[Engine.cacheKey(position)], c.effort >= depth else { return nil }
        return c.a
    }

    /// `margin`: when set, every root move scoring within `margin` of the best gets an exact score (not just
    /// "worse than the best"), which the human-like bots need to choose among near-best moves.
    private func root(_ pos: Position, legal: [Move], maxDepth: Int, timeMs: Int, noise: Int, nodeLimit: Int = 600_000, margin: Int? = nil) -> Analysis {
        if tt.isEmpty { tt = Array(repeating: TTEntry(), count: 1 << ttBits) }
        self.nodeLimit = nodeLimit
        noiseAmp = noise
        salt = UInt64.random(in: UInt64.min...UInt64.max)
        deadline = DispatchTime.now() + .milliseconds(timeMs)
        aborted = false
        nodes = 0
        for i in 0..<killers.count { killers[i] = [0, 0] }
        lastRootScores = []

        var best = legal[0], bestScore = 0, reached = 0
        var ordered = legal
        iterate: for depth in 1...max(1, maxDepth) {
            var alpha = -Engine.INF
            let beta = Engine.INF
            var localBest: Move? = nil
            var localBestScore = -Engine.INF
            var results: [(Move, Int)] = []
            for m in ordered {
                let u = pos.make(m)
                let score = -search(pos, depth: depth - 1, alpha: -beta, beta: -alpha, ply: 1)
                pos.unmake(u)
                if aborted { break iterate }
                results.append((m, score))
                if score > localBestScore { localBestScore = score; localBest = m }
                if let mg = margin { alpha = max(alpha, localBestScore - mg) } else if score > alpha { alpha = score }
            }
            results.sort { $0.1 > $1.1 }
            ordered = results.map { $0.0 }
            lastRootScores = results
            if let lb = localBest { best = lb; bestScore = localBestScore; reached = depth }
            if abs(localBestScore) > Engine.MATE_THRESHOLD { break }       // found a forced mate
            if DispatchTime.now() >= deadline { break }
        }
        return Analysis(move: best, score: bestScore, depth: reached)
    }

    // MARK: - Search

    private func search(_ pos: Position, depth: Int, alpha a: Int, beta: Int, ply: Int) -> Int {
        if aborted { return 0 }
        nodes += 1
        if nodes & 2047 == 0 && (nodes >= nodeLimit || DispatchTime.now() >= deadline) { aborted = true; return 0 }
        if ply >= Engine.maxPly { return evalNoisy(pos) }
        if pos.isDrawForSearch() { return 0 }

        var alpha = a
        let key = pos.zobrist
        let idx = Int(key & ttMask)
        var ttMove: UInt16 = 0
        let e = tt[idx]
        if e.flag != 0 && e.key == key {
            ttMove = e.move
            if Int(e.depth) >= depth {
                let s = fromTT(Int(e.score), ply)
                switch e.flag {
                case 1: return s
                case 2: if s >= beta { return s }
                case 3: if s <= alpha { return s }
                default: break
                }
            }
        }

        if depth <= 0 { return quiesce(pos, alpha: alpha, beta: beta, ply: ply) }

        let me = pos.side
        let inChk = pos.inCheck(me)
        let ext = inChk ? 1 : 0

        var moves = pos.generate()
        orderMoves(&moves, pos: pos, ttMove: ttMove, ply: ply)

        var best = -Engine.INF
        var bestMove: UInt16 = 0
        var flag: UInt8 = 3                 // upper bound until alpha is raised
        var anyLegal = false
        for m in moves {
            let u = pos.make(m)
            if pos.inCheck(me) { pos.unmake(u); continue }   // illegal: left own king in check
            anyLegal = true
            let score = -search(pos, depth: depth - 1 + ext, alpha: -beta, beta: -alpha, ply: ply + 1)
            pos.unmake(u)
            if aborted { return 0 }
            if score > best {
                best = score; bestMove = pack(m)
                if score > alpha {
                    alpha = score; flag = 1
                    if alpha >= beta {
                        flag = 2
                        if pos.board[m.to] == nil && m.flag != .enPassant { recordKiller(m, ply) }
                        break
                    }
                }
            }
        }
        if !anyLegal { return inChk ? -(Engine.MATE - ply) : 0 }     // checkmate or stalemate
        store(key: key, move: bestMove, depth: depth, score: best, flag: flag, ply: ply)
        return best
    }

    private func quiesce(_ pos: Position, alpha a: Int, beta: Int, ply: Int) -> Int {
        nodes += 1
        if nodes & 2047 == 0 && (nodes >= nodeLimit || DispatchTime.now() >= deadline) { aborted = true; return 0 }
        if ply >= Engine.maxPly { return evalNoisy(pos) }

        var alpha = a
        let standPat = evalNoisy(pos)
        if standPat >= beta { return beta }
        if standPat > alpha { alpha = standPat }

        let me = pos.side
        var caps = pos.generate(capturesOnly: true)
        orderCaptures(&caps, pos: pos)
        for m in caps {
            let u = pos.make(m)
            if pos.inCheck(me) { pos.unmake(u); continue }
            let score = -quiesce(pos, alpha: -beta, beta: -alpha, ply: ply + 1)
            pos.unmake(u)
            if aborted { return alpha }
            if score >= beta { return beta }
            if score > alpha { alpha = score }
        }
        return alpha
    }

    // MARK: - Evaluation with difficulty noise

    private func evalNoisy(_ pos: Position) -> Int {
        let base = Eval.evaluate(pos)
        if noiseAmp == 0 { return base }
        // Deterministic per-position noise (stable within a search, varies between searches via `salt`).
        var h = pos.zobrist ^ salt
        h ^= h >> 33; h = h &* 0xff51afd7ed558ccd; h ^= h >> 33
        let span = UInt64(2 * noiseAmp + 1)
        let r = Int(h % span) - noiseAmp
        return base + r
    }

    // MARK: - Move ordering

    private func orderMoves(_ moves: inout [Move], pos: Position, ttMove: UInt16, ply: Int) {
        let k0 = killers[ply][0], k1 = killers[ply][1]
        let scored = moves.map { m -> (Move, Int) in (m, orderScore(m, pos: pos, ttMove: ttMove, k0: k0, k1: k1)) }
        moves = scored.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    private func orderScore(_ m: Move, pos: Position, ttMove: UInt16, k0: UInt16, k1: UInt16) -> Int {
        let p = pack(m)
        if p == ttMove { return 1_000_000 }
        if let victim = pos.board[m.to] {
            let attacker = pos.board[m.from]?.kind.rawValue ?? 0
            return 100_000 + Eval.material[victim.kind.rawValue] * 16 - attacker
        }
        if m.flag == .enPassant { return 100_000 + Eval.material[0] * 16 }
        if let promo = m.promo { return 90_000 + Eval.material[promo.rawValue] }
        if p == k0 { return 80_000 }
        if p == k1 { return 79_000 }
        return 0
    }

    private func orderCaptures(_ caps: inout [Move], pos: Position) {
        let scored = caps.map { m -> (Move, Int) in
            if let victim = pos.board[m.to] {
                let attacker = pos.board[m.from]?.kind.rawValue ?? 0
                return (m, Eval.material[victim.kind.rawValue] * 16 - attacker)
            }
            if m.flag == .enPassant { return (m, Eval.material[0] * 16) }
            if let promo = m.promo { return (m, Eval.material[promo.rawValue]) }
            return (m, 0)
        }
        caps = scored.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    private func recordKiller(_ m: Move, _ ply: Int) {
        let p = pack(m)
        if killers[ply][0] != p { killers[ply][1] = killers[ply][0]; killers[ply][0] = p }
    }

    // MARK: - Transposition table helpers

    private func store(key: UInt64, move: UInt16, depth: Int, score: Int, flag: UInt8, ply: Int) {
        let idx = Int(key & ttMask)
        let e = tt[idx]
        if e.flag == 0 || e.key == key || Int(e.depth) <= depth {
            tt[idx] = TTEntry(key: key, move: move, depth: Int16(clamping: depth), score: toTT(score, ply), flag: flag)
        }
    }

    private func toTT(_ score: Int, _ ply: Int) -> Int16 {
        var s = score
        if s > Engine.MATE_THRESHOLD { s += ply } else if s < -Engine.MATE_THRESHOLD { s -= ply }
        return Int16(clamping: s)
    }
    private func fromTT(_ score: Int, _ ply: Int) -> Int {
        var s = score
        if s > Engine.MATE_THRESHOLD { s -= ply } else if s < -Engine.MATE_THRESHOLD { s += ply }
        return s
    }

    private func pack(_ m: Move) -> UInt16 {
        UInt16(m.from) | (UInt16(m.to) << 6) | (UInt16((m.promo?.rawValue ?? -1) + 1) << 12)
    }
}

// MARK: - Draw detection used inside the search

extension Position {
    /// Inside the search we treat a single repetition, the fifty-move rule, and bare material as a draw.
    func isDrawForSearch() -> Bool {
        if halfmove >= 100 { return true }
        if isInsufficientMaterial { return true }
        if let last = repetition.last, repetition.reduce(0, { $0 + ($1 == last ? 1 : 0) }) >= 2 { return true }
        return false
    }
}

// MARK: - A tiny opening book, so stronger levels don't play the same opening every game

enum Book {
    static let lines: [String: [String]] = [
        Position.startFEN: ["e2e4", "d2d4", "c2c4", "g1f3"],
        "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1": ["c7c5", "e7e5", "e7e6", "c7c6", "g8f6"],
        "rnbqkbnr/pppppppp/8/8/3P4/8/PPP1PPPP/RNBQKBNR b KQkq d3 0 1": ["g8f6", "d7d5", "e7e6", "g7g6"],
        "rnbqkbnr/pppppppp/8/8/2P5/8/PP1PPPPP/RNBQKBNR b KQkq c3 0 1": ["e7e5", "g8f6", "c7c5", "e7e6"],
    ]
    static func move(for pos: Position, among legal: [Move]) -> Move? {
        guard let ucis = lines[pos.fen()] else { return nil }
        let candidates = legal.filter { ucis.contains($0.uci) }
        return candidates.randomElement()
    }
}

/// Low Power Mode or a hot phone: shorter searches, no background pre-analysis, no celebration effects.
enum Power {
    static var saving: Bool {
        #if os(iOS)
        let p = ProcessInfo.processInfo
        return p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical
        #else
        return false        // the Linux test harness
        #endif
    }
}
