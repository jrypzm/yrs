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
    var mode: Mode
    var timeControl: TimeControl = .untimed
    /// Set once the finished game has been counted (stats + recent games). Undo after the end never
    /// counts it again — the first result stands, as on the big chess sites.
    var recorded = false
    private(set) var history: [Undo] = []
    private(set) var sans: [String] = []
    private(set) var ucis: [String] = []

    init(mode: Mode, fen: String = Position.startFEN) {
        self.position = Position(fen: fen)
        self.startFEN = fen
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
        let p = Position(fen: startFEN)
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
        return s
    }

    /// A new game with the same settings (mode, colours, time control).
    func fresh(swapColours: Bool = false) -> Game {
        var m = mode
        if swapColours, case .bot(let l, let hw) = mode { m = .bot(level: l, humanWhite: !hw) }
        let g = Game(mode: m, fen: startFEN == Position.startFEN ? Position.startFEN : startFEN)
        g.timeControl = timeControl
        return g
    }

    static func restore(_ s: SavedGame) -> (game: Game, whiteBottom: Bool) {
        let mode: Mode = s.mode == "bot"
            ? .bot(level: Engine.Level(rawValue: s.level ?? "medium") ?? .medium, humanWhite: s.humanWhite)
            : .passPlay
        let g = Game(mode: mode)
        g.timeControl = s.tc ?? .untimed
        g.recorded = s.recorded ?? false
        for uci in s.moves {
            guard let m = g.position.legalMoves().first(where: { $0.uci == uci }) else { break }
            _ = g.play(m)
        }
        return (g, s.whiteBottom)
    }
}
