// One game of chess: the live position plus the move history (for undo, the move list, and saving).
// Pure logic, no UIKit — the game screen drives it.

import Foundation

final class Game {
    enum Mode: Equatable {
        case passPlay
        case bot(level: Engine.Level, humanWhite: Bool)
    }

    let position: Position
    let startFEN: String
    let chess960: Bool
    var mode: Mode
    var timeControl: TimeControl = .untimed
    /// Set once the finished game has been counted (stats + recent games). Undo after the end never
    /// counts it again — the first result stands, as on the big chess sites.
    var recorded = false
    private(set) var history: [Undo] = []
    private(set) var sans: [String] = []
    private(set) var ucis: [String] = []

    init(mode: Mode, fen: String = Position.startFEN, chess960: Bool = false) {
        self.position = Position(fen: fen, chess960: chess960)
        self.startFEN = fen
        self.chess960 = chess960
        self.mode = mode
    }

    var sideToMove: Color { position.side }
    var moveCount: Int { history.count }

    func legalMoves() -> [Move] { position.legalMoves() }
    func targets(from sq: Int) -> [Int] { position.legalMoves().filter { $0.from == sq }.map { $0.to } }

    /// Is a move from→to a pawn promotion (so the UI must ask which piece)?
    func isPromotion(from: Int, to: Int) -> Bool {
        guard let p = position.board[from], p.kind == .pawn else { return false }
        return rankOf(to) == 7 || rankOf(to) == 0
    }

    /// Play from→to (with a promotion piece if needed). Returns the move actually made, or nil if illegal.
    @discardableResult
    func play(from: Int, to: Int, promo: Kind? = nil) -> Move? {
        guard let move = position.legalMoves().first(where: { $0.from == from && $0.to == to && $0.promo == promo }) else { return nil }
        return play(move)
    }

    @discardableResult
    func play(_ move: Move) -> Move? {
        let san = position.san(move)
        let u = position.make(move)
        history.append(u)
        sans.append(san)
        ucis.append(move.uci)
        return move
    }

    /// Undo one ply. Returns false if there's nothing to undo.
    @discardableResult
    func undo() -> Bool {
        guard let u = history.popLast() else { return false }
        position.unmake(u)
        if !sans.isEmpty { sans.removeLast() }
        if !ucis.isEmpty { ucis.removeLast() }
        return true
    }

    func result() -> Position.Result { position.result() }

    /// A fresh copy of the position after the first `ply` moves (0 = the start).
    func position(atPly ply: Int) -> Position {
        let p = Position(fen: startFEN, chess960: chess960)
        for u in history.prefix(max(0, min(ply, history.count))) { _ = p.make(u.move) }
        return p
    }

    /// The move that led to the position at `ply` (nil at the start).
    func move(atPly ply: Int) -> Move? { ply > 0 && ply <= history.count ? history[ply - 1].move : nil }

    var moves: [Move] { history.map { $0.move } }

    var humanToMove: Bool {
        switch mode {
        case .passPlay: return true
        case .bot(_, let humanWhite): return position.side == (humanWhite ? .white : .black)
        }
    }

    var botLevel: Engine.Level? { if case .bot(let l, _) = mode { return l }; return nil }

    /// Captured material for the move list / strips: how many of each kind each side has lost.
    func captured() -> (whiteLost: [Kind: Int], blackLost: [Kind: Int], materialForWhite: Int) {
        let full: [Kind: Int] = [.pawn: 8, .knight: 2, .bishop: 2, .rook: 2, .queen: 1, .king: 1]
        var whiteCount: [Kind: Int] = [:], blackCount: [Kind: Int] = [:]
        for sq in 0..<64 {
            guard let p = position.board[sq] else { continue }
            if p.color == .white { whiteCount[p.kind, default: 0] += 1 } else { blackCount[p.kind, default: 0] += 1 }
        }
        var whiteLost: [Kind: Int] = [:], blackLost: [Kind: Int] = [:]
        var material = 0
        for k in Kind.allCases where k != .king {
            let wl = (full[k] ?? 0) - (whiteCount[k] ?? 0)
            let bl = (full[k] ?? 0) - (blackCount[k] ?? 0)
            if wl > 0 { whiteLost[k] = wl }
            if bl > 0 { blackLost[k] = bl }
            material += (( (whiteCount[k] ?? 0) - (blackCount[k] ?? 0) ) * Eval.material[k.rawValue])
        }
        return (whiteLost, blackLost, material / 100)
    }

    // MARK: Save / restore

    func saved(whiteBottom: Bool) -> SavedGame {
        var s: SavedGame
        switch mode {
        case .passPlay:
            s = SavedGame(mode: "pass", level: nil, humanWhite: true, whiteBottom: whiteBottom, moves: ucis)
        case .bot(let level, let humanWhite):
            s = SavedGame(mode: "bot", level: level.rawValue, humanWhite: humanWhite, whiteBottom: whiteBottom, moves: ucis)
        }
        s.tc = timeControl.isTimed ? timeControl : nil
        s.recorded = recorded ? true : nil
        if startFEN != Position.startFEN { s.fen = startFEN }
        if chess960 { s.chess960 = true }
        return s
    }

    /// A new game with the same settings (mode, colours, time control).
    /// Chess960: a rematch replays the same start position with colours swapped; a new game deals a new one.
    func fresh(swapColours: Bool = false) -> Game {
        var m = mode
        if swapColours, case .bot(let l, let hw) = mode { m = .bot(level: l, humanWhite: !hw) }
        let fen = chess960 && !swapColours ? Chess960.randomFEN() : startFEN
        let g = Game(mode: m, fen: fen, chess960: chess960)
        g.timeControl = timeControl
        return g
    }

    static func restore(_ s: SavedGame) -> (game: Game, whiteBottom: Bool) {
        let mode: Mode = s.mode == "bot"
            ? .bot(level: Engine.Level(rawValue: s.level ?? "medium") ?? .medium, humanWhite: s.humanWhite)
            : .passPlay
        let g = Game(mode: mode, fen: s.fen ?? Position.startFEN, chess960: s.chess960 ?? false)
        g.timeControl = s.tc ?? .untimed
        g.recorded = s.recorded ?? false
        for uci in s.moves {
            guard let m = g.position.legalMoves().first(where: { $0.uci == uci }) else { break }
            _ = g.play(m)
        }
        return (g, s.whiteBottom)
    }
}

/// Chess960 (Fischer Random): one of the 960 legal back ranks — bishops on opposite colours, the king
/// somewhere between the rooks — mirrored for Black. Castling rights in Shredder-FEN (rook files).
enum Chess960 {
    static func backRank(_ n: Int) -> [Character] {
        var r = [Character](repeating: " ", count: 8)
        var x = n
        r[(x % 4) * 2 + 1] = "B"; x /= 4                      // light-squared bishop (b, d, f, h)
        r[(x % 4) * 2] = "B"; x /= 4                          // dark-squared bishop (a, c, e, g)
        func place(_ c: Character, _ k: Int) { var i = -1, seen = -1; while seen < k { i += 1; if r[i] == " " { seen += 1 } }; r[i] = c }
        place("Q", x % 6); x /= 6
        let knights = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)][x]
        place("N", knights.1); place("N", knights.0)          // higher index first, so the lower one stays valid
        place("R", 0); place("K", 0); place("R", 0)           // R, K, R fill the last three empty squares in order
        return r
    }

    static func fen(_ n: Int) -> String {
        let r = backRank(n)
        let white = String(r), black = white.lowercased()
        let files = r.enumerated().filter { $0.element == "R" }.map { "ABCDEFGH"[String.Index(utf16Offset: $0.offset, in: "ABCDEFGH")] }
        let castle = String(files.reversed()) + String(files.reversed()).lowercased()
        return "\(black)/pppppppp/8/8/8/8/PPPPPPPP/\(white) w \(castle) - 0 1"
    }

    static func randomFEN() -> String { fen(Int.random(in: 0..<960)) }
}
