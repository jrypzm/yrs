// The coach's fact engine: turns a position (plus what the engine said) into concrete, checkable facts —
// hanging pieces, the opponent's threat, forks, pins, skewers, discovered attacks, mate threats, material,
// king safety, what the best move wins and what the played move allowed.
//
// Pure Swift, no UIKit. Every coach comment is built from these facts, never from vague filler. The facts
// are deterministic board geometry (attack rays, simple exchange rules, mate-in-one search), so the
// `-demo coachtest` self-test can gate the build like perft does.

import Foundation

struct Fact: CustomStringConvertible {
    enum Tag: String {
        case hanging, threat, mateThreat, mateInOne, fork, pin, skewer, discovered, material, kingSafety
        case bestWins, allowed, capture, check, castled, promotion
    }
    var tag: Tag
    var color: Color                 // whose fact: the side that owns the piece / makes the threat / benefits
    var piece: Kind? = nil           // the main piece (forking piece, pinned piece, hanging piece…)
    var square: Int? = nil
    var targets: [Kind] = []         // pieces attacked / won
    var by: Kind? = nil              // the piece doing it (pinner, skewering piece, capturer)
    var move: String? = nil          // SAN
    var value: Int = 0               // material balance, mate distance, shield pawns missing…

    static let names = ["pawn", "knight", "bishop", "rook", "queen", "king"]
    static let values = [1, 3, 3, 5, 9, 100]

    var description: String {
        var parts = [tag.rawValue, color == .white ? "white" : "black"]
        if let p = piece { parts.append(Fact.names[p.rawValue]) }
        if let s = square { parts.append(squareName(s)) }
        if !targets.isEmpty { parts.append("->" + targets.map { Fact.names[$0.rawValue] }.joined(separator: ",")) }
        if let b = by { parts.append("by " + Fact.names[b.rawValue]) }
        if let m = move { parts.append(m) }
        if tag == .material || tag == .kingSafety || tag == .mateThreat { parts.append("\(value)") }
        return parts.joined(separator: " ")
    }

    /// Slot values for the coach's line templates ({piece}, {square}, {target}, {move}, {gain}…).
    var slots: [String: String] {
        var s: [String: String] = [:]
        if let p = piece { s["piece"] = Fact.names[p.rawValue] }
        if let q = square { s["square"] = squareName(q) }
        if let t = targets.first { s["target"] = Fact.names[t.rawValue]; s["gain"] = (t == .queen ? "the " : "a ") + Fact.names[t.rawValue] }
        if let m = move { s["move"] = m }
        if tag == .mateThreat || tag == .mateInOne { s["mate_in"] = "\(max(1, value))" }
        return s
    }
}

enum FactEngine {

    // MARK: Geometry

    private static let knightSteps = [(-1,-2),(1,-2),(-2,-1),(2,-1),(-2,1),(2,1),(-1,2),(1,2)]
    private static let kingSteps = [(-1,-1),(0,-1),(1,-1),(-1,0),(1,0),(-1,1),(0,1),(1,1)]
    private static let diag = [(-1,-1),(1,-1),(-1,1),(1,1)]
    private static let ortho = [(0,-1),(0,1),(-1,0),(1,0)]

    static func dirs(_ k: Kind) -> [(Int, Int)] {
        switch k { case .bishop: return diag; case .rook: return ortho; case .queen: return diag + ortho; default: return [] }
    }

    /// Squares the piece on `sq` attacks (sliders stop at the first piece, whatever its colour).
    static func attacks(from sq: Int, in p: Position) -> [Int] {
        guard let pc = p.board[sq] else { return [] }
        let f = fileOf(sq), r = rankOf(sq)
        var out: [Int] = []
        switch pc.kind {
        case .pawn:
            for df in [-1, 1] where onBoard(file: f + df, rank: r + pc.color.forward) { out.append(squareOf(file: f + df, rank: r + pc.color.forward)) }
        case .knight:
            for (df, dr) in knightSteps where onBoard(file: f + df, rank: r + dr) { out.append(squareOf(file: f + df, rank: r + dr)) }
        case .king:
            for (df, dr) in kingSteps where onBoard(file: f + df, rank: r + dr) { out.append(squareOf(file: f + df, rank: r + dr)) }
        default:
            for (df, dr) in dirs(pc.kind) {
                var nf = f + df, nr = r + dr
                while onBoard(file: nf, rank: nr) {
                    let s = squareOf(file: nf, rank: nr)
                    out.append(s)
                    if p.board[s] != nil { break }
                    nf += df; nr += dr
                }
            }
        }
        return out
    }

    /// Squares of `color`'s pieces that attack (or defend) `sq`.
    static func attackers(of sq: Int, by color: Color, in p: Position) -> [Int] {
        var out: [Int] = []
        for s in 0..<64 where s != sq {
            guard let pc = p.board[s], pc.color == color else { continue }
            if attacks(from: s, in: p).contains(sq) { out.append(s) }
        }
        return out
    }

    static func value(_ k: Kind) -> Int { Fact.values[k.rawValue] }

    /// Can the piece on `sq` be won: attacked and undefended, or attacked by something cheaper?
    static func isHanging(_ sq: Int, in p: Position) -> Bool {
        guard let pc = p.board[sq], pc.kind != .king else { return false }
        let att = attackers(of: sq, by: pc.color.other, in: p)
        guard !att.isEmpty else { return false }
        let cheapest = att.compactMap { p.board[$0]?.kind }.map(value).min() ?? 100
        if cheapest < value(pc.kind) { return true }
        return attackers(of: sq, by: pc.color, in: p).isEmpty
    }

    // MARK: Static facts about a position

    static func staticFacts(_ p: Position) -> [Fact] {
        var out: [Fact] = []
        out.append(Fact(tag: .material, color: .white, value: material(p)))
        for c in [Color.white, .black] {
            for sq in 0..<64 {
                guard let pc = p.board[sq], pc.color == c, pc.kind != .king else { continue }
                if isHanging(sq, in: p) && (pc.kind != .pawn || attackers(of: sq, by: c, in: p).isEmpty) {
                    out.append(Fact(tag: .hanging, color: c, piece: pc.kind, square: sq))
                }
            }
            out += forks(by: c, in: p)
            out += pinsAndSkewers(by: c, in: p)
            if let k = kingSafety(c, in: p) { out.append(k) }
        }
        if let m = mateInOne(for: p.side, in: p) { out.append(m) }
        if let t = threat(against: p.side, in: p) { out.append(t) }
        return out
    }

    static func material(_ p: Position) -> Int {
        var m = 0
        for pc in p.board.compactMap({ $0 }) where pc.kind != .king { m += (pc.color == .white ? 1 : -1) * value(pc.kind) }
        return m
    }

    /// A piece of `c` attacking two or more targets worth hitting (the king, something more valuable, or a
    /// loose piece).
    static func forks(by c: Color, in p: Position, only: Int? = nil) -> [Fact] {
        var out: [Fact] = []
        for sq in 0..<64 {
            if let o = only, o != sq { continue }
            guard let pc = p.board[sq], pc.color == c, pc.kind != .king else { continue }
            var targets: [Kind] = []
            for t in attacks(from: sq, in: p) {
                guard let v = p.board[t], v.color != c else { continue }
                if v.kind == .king || value(v.kind) > value(pc.kind) ||
                    (value(v.kind) >= 3 && attackers(of: t, by: v.color, in: p).isEmpty) { targets.append(v.kind) }
            }
            if targets.count >= 2 {
                out.append(Fact(tag: .fork, color: c, piece: pc.kind, square: sq, targets: targets.sorted { value($0) > value($1) }))
            }
        }
        return out
    }

    /// Pins (a piece that can't move without exposing something bigger behind it) and skewers (the bigger
    /// piece in front, something behind it) made by `c`'s bishops, rooks and queens.
    static func pinsAndSkewers(by c: Color, in p: Position, only: Int? = nil) -> [Fact] {
        var out: [Fact] = []
        for sq in 0..<64 {
            if let o = only, o != sq { continue }
            guard let pc = p.board[sq], pc.color == c, [.bishop, .rook, .queen].contains(pc.kind) else { continue }
            let f = fileOf(sq), r = rankOf(sq)
            for (df, dr) in dirs(pc.kind) {
                var nf = f + df, nr = r + dr
                var first: (Int, Piece)? = nil
                while onBoard(file: nf, rank: nr) {
                    let s = squareOf(file: nf, rank: nr)
                    if let v = p.board[s] {
                        if v.color == c { break }
                        if let (fs, fp) = first {
                            let frontV = value(fp.kind), backV = value(v.kind)
                            if (v.kind == .king || backV > frontV) && fp.kind != .pawn {
                                out.append(Fact(tag: .pin, color: c, piece: fp.kind, square: fs, targets: [v.kind], by: pc.kind))
                            } else if frontV > backV && backV >= 3 && (fp.kind == .king || frontV > value(pc.kind) ||
                                                                         attackers(of: fs, by: fp.color, in: p).isEmpty) {
                                out.append(Fact(tag: .skewer, color: c, piece: fp.kind, square: fs, targets: [v.kind], by: pc.kind))
                            }
                            break
                        }
                        first = (s, v)
                    }
                    nf += df; nr += dr
                }
            }
        }
        return out
    }

    /// Open files and missing shield pawns around `c`'s king, when the other side still has heavy pieces.
    static func kingSafety(_ c: Color, in p: Position) -> Fact? {
        let k = p.kingSquare[c.rawValue]
        let kf = fileOf(k), kr = rankOf(k)
        let heavy = p.board.contains { $0 != nil && $0!.color != c && ($0!.kind == .queen || $0!.kind == .rook) }
        guard heavy else { return nil }
        // Only for a king at home (first two ranks of its side) — a centralised endgame king is fine.
        let home = c == .white ? kr <= 1 : kr >= 6
        guard home else { return nil }
        var missing = 0, open = 0
        for df in -1...1 {
            let ff = kf + df
            guard ff >= 0 && ff < 8 else { continue }
            var shield = false, any = false
            for rr in 0..<8 {
                if let pc = p.board[squareOf(file: ff, rank: rr)], pc.kind == .pawn, pc.color == c {
                    any = true
                    let ahead = (rr - kr) * c.forward
                    if ahead == 1 || ahead == 2 { shield = true }
                }
            }
            if !shield { missing += 1 }
            if !any { open += 1 }
        }
        guard missing >= 2 || open >= 1 else { return nil }
        return Fact(tag: .kingSafety, color: c, piece: .king, square: k, value: missing * 10 + open)
    }

    /// A mate in one for `c`, if there is one.
    static func mateInOne(for c: Color, in p: Position) -> Fact? {
        guard let q = Coach.sidePosition(p, toMove: c) else { return nil }
        for m in q.legalMoves() {
            let u = q.make(m)
            let mate = q.isCheckmate
            q.unmake(u)
            if mate { return Fact(tag: c == p.side ? .mateInOne : .mateThreat, color: c, piece: q.board[m.from]?.kind, square: m.to, move: q.san(m), value: 1) }
        }
        return nil
    }

    /// What the opponent of `side` threatens if `side` passes: mate in one, or winning a loose piece.
    static func threat(against side: Color, in p: Position) -> Fact? {
        let them = side.other
        if let m = mateInOne(for: them, in: p) { return m }
        guard let q = Coach.sidePosition(p, toMove: them) else { return nil }
        var best: (Move, Kind)? = nil
        for m in q.legalMoves() {
            guard let v = q.board[m.to], v.color == side, v.kind != .king, isHanging(m.to, in: q) else { continue }
            if best == nil || value(v.kind) > value(best!.1) { best = (m, v.kind) }
        }
        guard let (m, k) = best else { return nil }
        return Fact(tag: .threat, color: them, piece: q.board[m.from]?.kind, square: m.to, targets: [k], move: q.san(m))
    }

    // MARK: What a move does

    /// Facts created by playing `m` in `before`: capture, check, castling, promotion, and any fork, pin,
    /// skewer or discovered attack it makes.
    static func moveFacts(before: Position, move m: Move) -> [Fact] {
        guard let mover = before.board[m.from] else { return [] }
        let c = mover.color
        let san = before.san(m)
        var out: [Fact] = []
        if let v = before.board[m.to] { out.append(Fact(tag: .capture, color: c, piece: mover.kind, square: m.to, targets: [v.kind], move: san)) }
        if m.flag == .enPassant { out.append(Fact(tag: .capture, color: c, piece: .pawn, square: m.to, targets: [.pawn], move: san)) }
        if m.flag == .castle { out.append(Fact(tag: .castled, color: c, piece: .king, square: m.to, move: san)) }
        if let pr = m.promo { out.append(Fact(tag: .promotion, color: c, piece: pr, square: m.to, move: san)) }
        let after = before.copy()
        _ = after.make(m)
        if after.isCheck { out.append(Fact(tag: .check, color: c, piece: after.board[m.to]?.kind, square: m.to, move: san)) }
        for var f in forks(by: c, in: after, only: m.to) { f.move = san; out.append(f) }
        for var f in pinsAndSkewers(by: c, in: after, only: m.to) { f.move = san; out.append(f) }
        // Discovered attacks: a slider of ours whose line ran through the square we just left.
        for s in 0..<64 where s != m.to {
            guard let sl = after.board[s], sl.color == c, [.bishop, .rook, .queen].contains(sl.kind) else { continue }
            let beforeHits = Set(attacks(from: s, in: before))
            guard beforeHits.contains(m.from) else { continue }
            for t in attacks(from: s, in: after) where !beforeHits.contains(t) {
                guard let v = after.board[t], v.color != c else { continue }
                if v.kind == .king || value(v.kind) > value(sl.kind) || attackers(of: t, by: v.color, in: after).isEmpty {
                    out.append(Fact(tag: .discovered, color: c, piece: v.kind, square: t, targets: [v.kind], by: sl.kind, move: san))
                }
            }
        }
        return out
    }

    /// What the best move achieves: mate, or the piece it wins (directly, or through a fork / pin it makes).
    static func bestWins(before: Position, best m: Move, score: Int? = nil) -> Fact? {
        let c = before.side
        let san = before.san(m)
        if let s = score, let n = Coach.mateIn(s), n > 0 { return Fact(tag: .bestWins, color: c, move: san, value: n) }
        let after = before.copy(); _ = after.make(m)
        if after.isCheckmate { return Fact(tag: .bestWins, color: c, move: san, value: 1) }
        if let v = before.board[m.to], v.kind != .pawn, isHanging(m.to, in: before) || value(v.kind) > value(before.board[m.from]?.kind ?? .queen) {
            return Fact(tag: .bestWins, color: c, piece: before.board[m.from]?.kind, square: m.to, targets: [v.kind], move: san)
        }
        for f in moveFacts(before: before, move: m) where [.fork, .skewer, .discovered].contains(f.tag) {
            var w = Fact(tag: .bestWins, color: c, piece: before.board[m.from]?.kind, square: m.to, move: san)
            w.targets = f.targets.filter { $0 != .king }.prefix(1).map { $0 }
            return w
        }
        return nil
    }

    /// What playing `m` allowed: the opponent's reply wins a piece or mates.
    static func allowed(before: Position, played m: Move, reply: Move?, replyScore: Int? = nil) -> Fact? {
        let after = before.copy(); _ = after.make(m)
        let them = after.side
        guard let r = reply else { return threat(against: before.side, in: after) }
        let san = after.san(r)
        if let s = replyScore, let n = Coach.mateIn(s), n > 0 { return Fact(tag: .allowed, color: them, move: san, value: n) }
        let probe = after.copy(); _ = probe.make(r)
        if probe.isCheckmate { return Fact(tag: .allowed, color: them, move: san, value: 1) }
        if let v = after.board[r.to], v.kind != .pawn || isHanging(r.to, in: after) {
            if isHanging(r.to, in: after) || value(v.kind) > value(after.board[r.from]?.kind ?? .queen) {
                return Fact(tag: .allowed, color: them, piece: after.board[r.from]?.kind, square: r.to, targets: [v.kind], move: san)
            }
        }
        for f in moveFacts(before: after, move: r) where [.fork, .pin, .skewer, .discovered].contains(f.tag) {
            var a = Fact(tag: .allowed, color: them, piece: after.board[r.from]?.kind, square: r.to, move: san)
            a.targets = f.targets
            return a
        }
        return nil
    }

    // MARK: Self-test (-demo coachtest; gated in CI like perft)

    static func selfTest() -> (ok: Bool, report: String) {
        struct T { let name: String; let fen: String; let move: String?; let kind: Int; let expect: [String]; let forbid: [String] }
        // kind: 0 static facts, 1 move facts, 2 bestWins, 3 allowed (move = played, then reply = first legal capture to `expect`)
        let tests: [T] = [
            T(name: "loose knight", fen: "4k3/8/8/3n4/8/8/8/3QK3 w - - 0 1", move: nil, kind: 0, expect: ["hanging black knight d5"], forbid: []),
            T(name: "defended knight", fen: "4k3/8/4p3/3n4/8/8/8/3QK3 w - - 0 1", move: nil, kind: 0, expect: [], forbid: ["hanging black knight d5"]),
            T(name: "knight vs pawn attacker", fen: "4k3/8/4p3/3n4/2P5/8/8/4K3 w - - 0 1", move: nil, kind: 0, expect: ["hanging black knight d5"], forbid: []),
            T(name: "royal fork", fen: "r3k3/2N5/8/8/8/8/8/4K3 b - - 0 1", move: nil, kind: 0, expect: ["fork white knight c7 ->king,rook"], forbid: []),
            T(name: "pawn fork", fen: "4k3/8/2n1b3/3P4/8/8/8/4K3 b - - 0 1", move: nil, kind: 0, expect: ["fork white pawn d5 ->"], forbid: []),
            T(name: "absolute pin", fen: "4k3/8/2n5/1B6/8/8/8/4K3 w - - 0 1", move: nil, kind: 0, expect: ["pin white knight c6 ->king by bishop"], forbid: []),
            T(name: "relative pin", fen: "4q1k1/8/8/4n3/8/8/8/K3R3 w - - 0 1", move: nil, kind: 0, expect: ["pin white knight e5 ->queen by rook"], forbid: []),
            T(name: "skewer", fen: "4q3/8/8/4k3/8/8/8/K3R3 b - - 0 1", move: nil, kind: 0, expect: ["skewer white king e5 ->queen by rook"], forbid: []),
            T(name: "discovered attack", fen: "3qk3/8/8/8/3N4/8/8/3RK3 w - - 0 1", move: "d4f5", kind: 1, expect: ["discovered white queen d8 ->queen by rook"], forbid: []),
            T(name: "discovered check", fen: "4k3/8/8/8/4N3/8/8/4R1K1 w - - 0 1", move: "e4c5", kind: 1, expect: ["discovered white king e8", "check white"], forbid: []),
            T(name: "back-rank threat", fen: "r5k1/5ppp/8/8/8/8/5PPP/6K1 w - - 0 1", move: nil, kind: 0, expect: ["mateThreat black rook a1 Ra1#"], forbid: []),
            T(name: "material even", fen: Position.startFEN, move: nil, kind: 0, expect: ["material white 0"], forbid: ["hanging", "fork", "pin", "kingSafety"]),
            T(name: "open king", fen: "r2q2k1/5ppp/8/8/8/8/PPP5/6K1 w - - 0 1", move: nil, kind: 0, expect: ["kingSafety white king g1"], forbid: ["kingSafety black"]),
            T(name: "best wins the knight", fen: "4k3/8/8/3n4/8/8/8/3QK3 w - - 0 1", move: "d1d5", kind: 2, expect: ["bestWins white queen d5 ->knight"], forbid: []),
            T(name: "allowed a knight loss", fen: "4k3/8/8/3p4/8/6N1/8/4K3 w - - 0 1", move: "g3e4", kind: 3, expect: ["allowed black pawn e4 ->knight dxe4"], forbid: []),
            T(name: "castled", fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", move: "e1g1", kind: 1, expect: ["castled white king g1 O-O"], forbid: []),
            T(name: "promotion", fen: "8/4P3/8/8/8/8/k7/4K3 w - - 0 1", move: "e7e8q", kind: 1, expect: ["promotion white queen e8"], forbid: []),
            T(name: "threat on bishop", fen: "4k3/8/8/3p4/2B5/8/8/4K3 w - - 0 1", move: nil, kind: 0, expect: ["threat black pawn c4 ->bishop dxc4", "hanging white bishop c4"], forbid: []),
            T(name: "no fork on pawns", fen: "4k3/8/2p1p3/8/3N4/8/8/4K3 w - - 0 1", move: nil, kind: 0, expect: [], forbid: ["fork"]),
            T(name: "mate in one", fen: "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", move: nil, kind: 0, expect: ["mateInOne white rook a8 Ra8#"], forbid: []),
        ]
        var lines: [String] = []
        var allOK = true
        for t in tests {
            let p = Position(fen: t.fen)
            var facts: [Fact] = []
            switch t.kind {
            case 0: facts = staticFacts(p)
            case 1: if let m = p.move(uci: t.move ?? "") { facts = moveFacts(before: p, move: m) }
            case 2: if let m = p.move(uci: t.move ?? ""), let f = bestWins(before: p, best: m) { facts = [f] }
            default:
                if let m = p.move(uci: t.move ?? "") {
                    let a = p.copy(); _ = a.make(m)
                    let reply = a.legalMoves().first { $0.to == m.to }
                    if let f = allowed(before: p, played: m, reply: reply) { facts = [f] }
                }
            }
            let text = facts.map { $0.description }
            let missing = t.expect.filter { e in !text.contains { $0.hasPrefix(e) } }
            let wrong = t.forbid.filter { e in text.contains { $0.hasPrefix(e) } }
            let ok = missing.isEmpty && wrong.isEmpty
            if !ok { allOK = false }
            lines.append("\(ok ? "ok  " : "FAIL") \(t.name): \(text.joined(separator: " | "))" +
                         (missing.isEmpty ? "" : "  MISSING \(missing)") + (wrong.isEmpty ? "" : "  UNEXPECTED \(wrong)"))
        }
        lines.append(allOK ? "COACHTEST: ALL PASS" : "COACHTEST: FAIL")
        return (allOK, lines.joined(separator: "\n"))
    }
}
