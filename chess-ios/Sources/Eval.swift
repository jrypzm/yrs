// Position evaluation, in centipawns, from the side-to-move's point of view (positive = good for them).
// Material + piece-square tables (the classic "Simplified Evaluation Function" tables), with the king's
// table blended from middlegame to endgame by how much material is left. A little bishop-pair bonus on top.
// Values here only affect how well/strongly the bot plays — never the legality of a move — so a tweak is
// safe. Tables are written rank-8-first (as a board reads); white reads them flipped, black as-is.

import Foundation

enum Eval {

    // Piece values (centipawns): pawn, knight, bishop, rook, queen, king.
    static let material = [100, 320, 330, 500, 900, 0]

    static let pawn: [Int] = [
         0,  0,  0,  0,  0,  0,  0,  0,
        50, 50, 50, 50, 50, 50, 50, 50,
        10, 10, 20, 30, 30, 20, 10, 10,
         5,  5, 10, 25, 25, 10,  5,  5,
         0,  0,  0, 20, 20,  0,  0,  0,
         5, -5,-10,  0,  0,-10, -5,  5,
         5, 10, 10,-20,-20, 10, 10,  5,
         0,  0,  0,  0,  0,  0,  0,  0,
    ]
    static let knight: [Int] = [
        -50,-40,-30,-30,-30,-30,-40,-50,
        -40,-20,  0,  0,  0,  0,-20,-40,
        -30,  0, 10, 15, 15, 10,  0,-30,
        -30,  5, 15, 20, 20, 15,  5,-30,
        -30,  0, 15, 20, 20, 15,  0,-30,
        -30,  5, 10, 15, 15, 10,  5,-30,
        -40,-20,  0,  5,  5,  0,-20,-40,
        -50,-40,-30,-30,-30,-30,-40,-50,
    ]
    static let bishop: [Int] = [
        -20,-10,-10,-10,-10,-10,-10,-20,
        -10,  0,  0,  0,  0,  0,  0,-10,
        -10,  0,  5, 10, 10,  5,  0,-10,
        -10,  5,  5, 10, 10,  5,  5,-10,
        -10,  0, 10, 10, 10, 10,  0,-10,
        -10, 10, 10, 10, 10, 10, 10,-10,
        -10,  5,  0,  0,  0,  0,  5,-10,
        -20,-10,-10,-10,-10,-10,-10,-20,
    ]
    static let rook: [Int] = [
         0,  0,  0,  0,  0,  0,  0,  0,
         5, 10, 10, 10, 10, 10, 10,  5,
        -5,  0,  0,  0,  0,  0,  0, -5,
        -5,  0,  0,  0,  0,  0,  0, -5,
        -5,  0,  0,  0,  0,  0,  0, -5,
        -5,  0,  0,  0,  0,  0,  0, -5,
        -5,  0,  0,  0,  0,  0,  0, -5,
         0,  0,  0,  5,  5,  0,  0,  0,
    ]
    static let queen: [Int] = [
        -20,-10,-10, -5, -5,-10,-10,-20,
        -10,  0,  0,  0,  0,  0,  0,-10,
        -10,  0,  5,  5,  5,  5,  0,-10,
         -5,  0,  5,  5,  5,  5,  0, -5,
          0,  0,  5,  5,  5,  5,  0, -5,
        -10,  5,  5,  5,  5,  5,  0,-10,
        -10,  0,  5,  0,  0,  0,  0,-10,
        -20,-10,-10, -5, -5,-10,-10,-20,
    ]
    static let kingMid: [Int] = [
        -30,-40,-40,-50,-50,-40,-40,-30,
        -30,-40,-40,-50,-50,-40,-40,-30,
        -30,-40,-40,-50,-50,-40,-40,-30,
        -30,-40,-40,-50,-50,-40,-40,-30,
        -20,-30,-30,-40,-40,-30,-30,-20,
        -10,-20,-20,-20,-20,-20,-20,-10,
         20, 20,  0,  0,  0,  0, 20, 20,
         20, 30, 10,  0,  0, 10, 30, 20,
    ]
    static let kingEnd: [Int] = [
        -50,-40,-30,-20,-20,-30,-40,-50,
        -30,-20,-10,  0,  0,-10,-20,-30,
        -30,-10, 20, 30, 30, 20,-10,-30,
        -30,-10, 30, 40, 40, 30,-10,-30,
        -30,-10, 30, 40, 40, 30,-10,-30,
        -30,-10, 20, 30, 30, 20,-10,-30,
        -30,-30,  0,  0,  0,  0,-30,-30,
        -50,-30,-30,-30,-30,-30,-30,-50,
    ]
    static let tables = [pawn, knight, bishop, rook, queen, kingMid]

    @inline(__always) static func tableIndex(_ sq: Int, _ color: Color) -> Int {
        color == .white ? (7 - rankOf(sq)) * 8 + fileOf(sq) : rankOf(sq) * 8 + fileOf(sq)
    }

    // Phase: 24 in the opening, 0 in a bare endgame. Knights/bishops = 1, rooks = 2, queens = 4.
    static let phaseWeight = [0, 1, 1, 2, 4, 0]

    /// Static evaluation of `pos` in centipawns, relative to the side to move.
    static func evaluate(_ pos: Position) -> Int {
        var phase = 0
        for sq in 0..<64 { if let p = pos.board[sq] { phase += phaseWeight[p.kind.rawValue] } }
        phase = min(phase, 24)

        var white = 0
        var whiteBishops = 0, blackBishops = 0
        for sq in 0..<64 {
            guard let p = pos.board[sq] else { continue }
            let idx = tableIndex(sq, p.color)
            var s = material[p.kind.rawValue]
            if p.kind == .king {
                s += (kingMid[idx] * phase + kingEnd[idx] * (24 - phase)) / 24
            } else {
                s += tables[p.kind.rawValue][idx]
            }
            if p.kind == .bishop { if p.color == .white { whiteBishops += 1 } else { blackBishops += 1 } }
            white += (p.color == .white) ? s : -s
        }
        if whiteBishops >= 2 { white += 30 }
        if blackBishops >= 2 { white -= 30 }

        return pos.side == .white ? white : -white
    }
}
