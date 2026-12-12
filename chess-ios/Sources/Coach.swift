// The coach's brain: how good or bad a move was, what the opponent is threatening, what to hint, which
// opening you're in.
//
// Move grading follows chess.com's published "expected points" model — a move is judged by how much it
// lowers your chance of winning: Best (0) · Excellent (≤ 0.02) · Good (≤ 0.05) · Inaccuracy (≤ 0.10) ·
// Mistake (≤ 0.20) · Blunder (> 0.20). Winning chances and accuracy use Lichess's public formulas:
//   win% = 50 + 50 · (2 / (1 + e^(−0.00368208 · cp)) − 1)
//   move accuracy = 103.1668 · e^(−0.04354 · (win% before − win% after)) − 3.1669

import UIKit

/// One engine, one serial queue, shared by the whole app (the bot, the coach, hints, reviews), so the
/// transposition table is allocated once and two searches never run on the A9's two cores at the same time
/// as the UI.
final class EngineService {
    static let shared = EngineService()
    private lazy var engine = Engine()
    private let queue = DispatchQueue(label: "yrs.chess.engine", qos: .utility)

    func run<T>(_ work: @escaping (Engine) -> T, done: @escaping (T) -> Void) {
        queue.async {
            let r = work(self.engine)
            DispatchQueue.main.async { done(r) }
        }
    }
}

enum Grade: Int, CaseIterable {
    case brilliant, great, best, excellent, good, book, inaccuracy, miss, mistake, blunder

    var label: String {
        switch self {
        case .brilliant: return "Brilliant"
        case .great: return "Great move"
        case .best: return "Best"
        case .excellent: return "Excellent"
        case .good: return "Good"
        case .book: return "Book"
        case .inaccuracy: return "Inaccuracy"
        case .miss: return "Miss"
        case .mistake: return "Mistake"
        case .blunder: return "Blunder"
        }
    }
    var badge: String {
        switch self {
        case .brilliant: return "!!"
        case .great: return "!"
        case .best: return "★"
        case .excellent: return "✓"
        case .good: return "✓"
        case .book: return "B"
        case .inaccuracy: return "?!"
        case .miss: return "✗"
        case .mistake: return "?"
        case .blunder: return "??"
        }
    }
    var color: UIColor {
        switch self {
        case .brilliant: return Palette.rgb(0x1BACA6)
        case .great: return Palette.rgb(0x5C8BB0)
        case .best: return Palette.rgb(0x81B64C)
        case .excellent: return Palette.rgb(0x96BC4B)
        case .good: return Palette.rgb(0x77915F)
        case .book: return Palette.rgb(0xA88865)
        case .inaccuracy: return Palette.rgb(0xF7C631)
        case .miss: return Palette.rgb(0xFF7769)
        case .mistake: return Palette.rgb(0xFFA459)
        case .blunder: return Palette.rgb(0xFA412D)
        }
    }
    var isBad: Bool { self == .inaccuracy || self == .miss || self == .mistake || self == .blunder }
    /// Key used by the coach's line bank (Data/coach_lines.json).
    var key: String { self == .great ? "great" : label.lowercased() }
}

enum Coach {

    static let pieceNames = ["pawn", "knight", "bishop", "rook", "queen", "king"]
    static let pieceValue = [1, 3, 3, 5, 9, 0]

    /// Engine score (side-to-move POV) → centipawns, with forced mates pinned to ±1000.
    static func cp(_ score: Int) -> Int {
        if score > Engine.MATE_THRESHOLD { return 1000 }
        if score < -Engine.MATE_THRESHOLD { return -1000 }
        return max(-1000, min(1000, score))
    }

    static func mateIn(_ score: Int) -> Int? {
        if score > Engine.MATE_THRESHOLD { return (Engine.MATE - score + 1) / 2 }
        if score < -Engine.MATE_THRESHOLD { return -((Engine.MATE + score + 1) / 2) }
        return nil
    }

    /// Lichess winning chances, 0…100, for the side the score belongs to.
    static func winPercent(_ score: Int) -> Double {
        let c = Double(cp(score))
        return 50 + 50 * (2 / (1 + exp(-0.00368208 * c)) - 1)
    }

    static func moveAccuracy(before: Double, after: Double) -> Double {
        let a = 103.1668 * exp(-0.04354 * max(0, before - after)) - 3.1669
        return max(0, min(100, a))
    }

    /// Grade a move from the mover's winning chances before and after it (0…100) and whether it was the
    /// engine's choice.
    static func grade(before: Double, after: Double, isBest: Bool, isBook: Bool, sacrifice: Bool, onlyMove: Bool) -> Grade {
        let loss = max(0, before - after) / 100
        if isBook && loss < 0.05 { return .book }
        if loss <= 0.02 && sacrifice && after >= 50 && before < 97 { return .brilliant }
        if isBest && onlyMove && before < 97 { return .great }
        if isBest || loss <= 0.0 { return .best }
        if loss <= 0.02 { return .excellent }
        if loss <= 0.05 { return .good }
        if loss <= 0.10 { return .inaccuracy }
        if loss <= 0.20 { return .mistake }
        return .blunder
    }

    /// "Miss": an inaccuracy or mistake where the best move would have won material or mated — you didn't
    /// punish what your opponent left you. (Blunders stay blunders.)
    static func refine(_ g: Grade, before: Position, played: Move, best: Move?, bestScore: Int) -> Grade {
        guard g == .inaccuracy || g == .mistake, let b = best, b != played,
              let w = FactEngine.bestWins(before: before, best: b, score: bestScore) else { return g }
        return (w.value > 0 || !w.targets.isEmpty) ? .miss : g
    }

    /// Does `m` put a piece where it can simply be taken by something cheaper (or undefended)?
    /// Used to spot sacrifices for "Brilliant".
    static func isSacrifice(_ m: Move, in pos: Position) -> Bool {
        guard let mover = pos.board[m.from], mover.kind != .pawn, mover.kind != .king else { return false }
        let gained = pos.board[m.to].map { pieceValue[$0.kind.rawValue] } ?? 0
        let p = pos.copy()
        let u = p.make(m)
        defer { p.unmake(u) }
        let them = mover.color.other
        guard p.isAttacked(m.to, by: them) else { return false }
        let cheapest = cheapestAttacker(of: m.to, by: them, in: p)
        let defended = p.isAttacked(m.to, by: mover.color)
        let risk = pieceValue[mover.kind.rawValue]
        if !defended { return risk - gained >= 2 }
        return cheapest.map { risk - pieceValue[$0] - gained >= 2 } ?? false
    }

    static func cheapestAttacker(of sq: Int, by color: Color, in pos: Position) -> Int? {
        let caps = sidePosition(pos, toMove: color)?.legalMoves().filter { $0.to == sq } ?? []
        return caps.compactMap { pos.board[$0.from]?.kind.rawValue }.min()
    }

    /// The same position with `color` to move (a "null move") — to ask "what does this side want?".
    static func sidePosition(_ pos: Position, toMove color: Color) -> Position? {
        if pos.side == color { return pos.copy() }
        if pos.isCheck { return nil }
        var parts = pos.fen().split(separator: " ").map(String.init)
        guard parts.count >= 4 else { return nil }
        parts[1] = color == .white ? "w" : "b"
        parts[3] = "-"
        let q = Position(fen: parts.joined(separator: " "))
        if q.inCheck(color.other) { return nil }
        return q
    }

    // MARK: Words

    static func describe(_ m: Move, in pos: Position, score: Int? = nil) -> String {
        let san = pos.san(m)
        var why: [String] = []
        if let s = score, let n = mateIn(s), n > 0 { why.append(n == 1 ? "it's checkmate" : "it forces mate in \(n)") }
        else if let victim = pos.board[m.to] { why.append("it wins the \(pieceNames[victim.kind.rawValue]) on \(squareName(m.to))") }
        else if m.flag == .enPassant { why.append("it takes en passant") }
        else if let pr = m.promo { why.append("it promotes to a \(pieceNames[pr.rawValue])") }
        else if m.flag == .castle { why.append("it gets your king safe") }
        let p = pos.copy(); let u = p.make(m); let check = p.isCheck; p.unmake(u)
        if check && why.isEmpty { why.append("it's check") }
        return why.isEmpty ? san : "\(san) — \(why[0])"
    }

    /// The first rung of the hint ladder: which piece, and the kind of idea, without giving the move away.
    static func nudge(_ m: Move, in pos: Position, score: Int) -> String {
        guard let piece = pos.board[m.from] else { return "Look for a good move." }
        let name = pieceNames[piece.kind.rawValue]
        let p = pos.copy(); let u = p.make(m); let check = p.isCheck; p.unmake(u)
        if let n = mateIn(score), n > 0 { return "There's a forced mate! Start with your \(name)." }
        if pos.board[m.to] != nil || m.flag == .enPassant { return "There's a capture worth making with your \(name)." }
        if check { return "A check with your \(name) is strong here." }
        if m.flag == .castle { return "Think about king safety." }
        if piece.kind == .pawn { return "A pawn move is the key here." }
        return "Find a better square for your \(name) on \(squareName(m.from))."
    }

    /// Plain-English reason a move was bad, from the reply it allows.
    static func whyBad(after pos: Position, reply: Move?, replyScore: Int, moverWinBefore: Double, moverWinAfter: Double) -> String {
        if let n = mateIn(replyScore), n > 0, let r = reply {
            return n == 1 ? "It allows mate: \(pos.san(r))." : "It allows a forced mate in \(n), starting \(pos.san(r))."
        }
        if let r = reply, let victim = pos.board[r.to] {
            let hanging = !pos.copy().isDefended(r.to, by: victim.color, ignoring: r.from)
            if hanging && victim.kind != .pawn {
                return "It leaves your \(pieceNames[victim.kind.rawValue]) on \(squareName(r.to)) undefended — \(pos.san(r)) takes it."
            }
            return "The reply \(pos.san(r)) wins material."
        }
        let b = Int(moverWinBefore.rounded()), a = Int(moverWinAfter.rounded())
        if let r = reply { return "After \(pos.san(r)) your winning chances drop from \(b)% to \(a)%." }
        return "Your winning chances drop from \(b)% to \(a)%."
    }
}

extension Position {
    /// Is `sq` protected by `color` (counting only pieces other than the one on `ignoring`)?
    func isDefended(_ sq: Int, by color: Color, ignoring: Int) -> Bool {
        guard let original = board[sq] else { return isAttacked(sq, by: color) }
        // Temporarily put an enemy piece there so recaptures count as attacks.
        board[sq] = Piece(color: color.other, kind: original.kind)
        let saved = board[ignoring]
        if ignoring != sq { board[ignoring] = nil }
        let r = isAttacked(sq, by: color)
        board[ignoring] = saved
        board[sq] = original
        return r
    }

    /// Just the first three FEN fields — placement, side, castling — the key for the openings table.
    var openingKey: String {
        fen().split(separator: " ").prefix(3).joined(separator: " ")
    }
}

/// Named openings from lichess-org/chess-openings (CC0): 3,500+ lines, looked up by position so
/// transpositions are recognised too.
enum Openings {
    private static var table: [String: (eco: String, name: String)]?

    static func load() {
        if table != nil { return }
        var t: [String: (eco: String, name: String)] = [:]
        if let path = Bundle.main.path(forResource: "openings", ofType: "tsv"),
           let text = try? String(contentsOfFile: path, encoding: .utf8) {
            for line in text.split(separator: "\n") {
                let f = line.split(separator: "\t", omittingEmptySubsequences: false)
                if f.count >= 3 { t[String(f[0])] = (String(f[1]), String(f[2])) }
            }
        }
        table = t
    }

    static func lookup(_ pos: Position) -> (eco: String, name: String)? {
        load()
        return table?[pos.openingKey]
    }
    static var isEmpty: Bool { load(); return table?.isEmpty ?? true }
}
