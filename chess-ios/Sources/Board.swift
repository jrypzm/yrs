// yrs. chess — the rules engine. Pure Swift, no UIKit, so it also compiles and runs off-device
// (the perft suite in Perft.swift proves the move generator is exactly correct).
//
// Board layout: squares 0...63, a1 = 0, b1 = 1, … h1 = 7, a2 = 8, … h8 = 63.
//   file = square & 7   (0 = a … 7 = h)        rank = square >> 3   (0 = rank 1 … 7 = rank 8)
// White's pieces start on ranks 0–1, Black's on ranks 6–7. White pawns move toward higher ranks.

import Foundation

enum Color: Int {
    case white = 0, black = 1
    var other: Color { self == .white ? .black : .white }
    var forward: Int { self == .white ? 1 : -1 }   // rank direction a pawn advances
}

enum Kind: Int, CaseIterable {
    case pawn = 0, knight, bishop, rook, queen, king
}

struct Piece: Equatable {
    let color: Color
    let kind: Kind
    var zIndex: Int { color.rawValue * 6 + kind.rawValue }   // 0…11, for Zobrist and tables
}

// MARK: - Square helpers

@inline(__always) func fileOf(_ sq: Int) -> Int { sq & 7 }
@inline(__always) func rankOf(_ sq: Int) -> Int { sq >> 3 }
@inline(__always) func squareOf(file: Int, rank: Int) -> Int { rank * 8 + file }
@inline(__always) func onBoard(file: Int, rank: Int) -> Bool { file >= 0 && file < 8 && rank >= 0 && rank < 8 }

/// "e4" style name of a square.
func squareName(_ sq: Int) -> String {
    let files = "abcdefgh", ranks = "12345678"
    let f = files[files.index(files.startIndex, offsetBy: fileOf(sq))]
    let r = ranks[ranks.index(ranks.startIndex, offsetBy: rankOf(sq))]
    return "\(f)\(r)"
}

// MARK: - Move

enum MoveFlag: UInt8 { case normal, doublePush, enPassant, castle, promotion }

struct Move: Equatable, Hashable {
    let from: Int
    let to: Int
    let promo: Kind?        // set only for promotions
    let flag: MoveFlag

    init(_ from: Int, _ to: Int, flag: MoveFlag = .normal, promo: Kind? = nil) {
        self.from = from; self.to = to; self.flag = flag; self.promo = promo
    }

    /// Long-algebraic form, e.g. "e2e4" or "e7e8q". Handy for the opening book and debugging.
    var uci: String {
        var s = squareName(from) + squareName(to)
        if let p = promo { s += ["p", "n", "b", "r", "q", "k"][p.rawValue] }
        return s
    }
}

// MARK: - Castling rights

struct Castling: OptionSet {
    let rawValue: Int
    static let whiteKing  = Castling(rawValue: 1)
    static let whiteQueen = Castling(rawValue: 2)
    static let blackKing  = Castling(rawValue: 4)
    static let blackQueen = Castling(rawValue: 8)
    static let all: Castling = [.whiteKing, .whiteQueen, .blackKing, .blackQueen]
}

// MARK: - Zobrist keys (deterministic, seeded)

enum Zobrist {
    static let piece: [[UInt64]] = {
        var rng = SplitMix64(seed: 0x9E3779B97F4A7C15)
        return (0..<12).map { _ in (0..<64).map { _ in rng.next() } }
    }()
    static let castling: [UInt64] = { var r = SplitMix64(seed: 0xD1B54A32D192ED03); return (0..<16).map { _ in r.next() } }()
    static let epFile: [UInt64]   = { var r = SplitMix64(seed: 0xA0761D6478BD642F); return (0..<8).map { _ in r.next() } }()
    static let side: UInt64       = { var r = SplitMix64(seed: 0xE7037ED1A0B428DB); return r.next() }()
}

struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Undo record

struct Undo {
    let move: Move
    let captured: Piece?
    let capturedSquare: Int
    let castling: Castling
    let ep: Int?
    let halfmove: Int
    let zobrist: UInt64
}

// MARK: - Position

/// A full chess position, with make/unmake. Everything the rules need lives here.
final class Position {
    var board: [Piece?]
    var side: Color
    var castling: Castling
    var ep: Int?                 // en-passant target square (behind a pawn that just double-pushed)
    var halfmove: Int            // plies since the last capture or pawn move (50-move rule → 100)
    var fullmove: Int
    var zobrist: UInt64
    var kingSquare: [Int]        // [white king square, black king square]
    var repetition: [UInt64]     // zobrist keys since the last irreversible move, for threefold
    /// Chess960: castling moves are written king-takes-own-rook (Move(kingSq, rookSq)), as UCI_Chess960 does.
    var chess960 = false
    /// Home square of the rook for each castling right: [white O-O, white O-O-O, black O-O, black O-O-O].
    var castleRook: [Int] = [7, 0, 63, 56]

    static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    init(fen: String = Position.startFEN, chess960: Bool = false) {
        board = Array(repeating: nil, count: 64)
        side = .white; castling = []; ep = nil; halfmove = 0; fullmove = 1
        zobrist = 0; kingSquare = [4, 60]; repetition = []
        self.chess960 = chess960
        load(fen: fen)
    }

    func copy() -> Position {
        let p = Position(fen: Position.startFEN)
        p.board = board; p.side = side; p.castling = castling; p.ep = ep
        p.halfmove = halfmove; p.fullmove = fullmove; p.zobrist = zobrist
        p.kingSquare = kingSquare; p.repetition = repetition
        p.chess960 = chess960; p.castleRook = castleRook
        return p
    }

    // MARK: FEN

    func load(fen: String) {
        board = Array(repeating: nil, count: 64)
        let parts = fen.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        let rows = parts.isEmpty ? [] : parts[0].split(separator: "/").map(String.init)
        // FEN lists rank 8 first; our rank index 7 is rank 8.
        for (i, row) in rows.enumerated() {
            let rank = 7 - i
            var file = 0
            for ch in row {
                if ch.isNumber, let d = ch.wholeNumberValue { file += d; continue }
                let color: Color = ch.isUppercase ? .white : .black
                let kind: Kind
                switch ch.lowercased() {
                case "p": kind = .pawn; case "n": kind = .knight; case "b": kind = .bishop
                case "r": kind = .rook; case "q": kind = .queen; case "k": kind = .king
                default: continue
                }
                if onBoard(file: file, rank: rank) { board[squareOf(file: file, rank: rank)] = Piece(color: color, kind: kind) }
                file += 1
            }
        }
        side = (parts.count > 1 && parts[1] == "b") ? .black : .white
        castling = []
        castleRook = [7, 0, 63, 56]
        for sq in 0..<64 { if let p = board[sq], p.kind == .king { kingSquare[p.color.rawValue] = sq } }
        if parts.count > 2 {
            if chess960 {
                // X-FEN (KQkq = outermost rook on that side) and Shredder-FEN (rook file letters).
                for ch in parts[2] where ch != "-" {
                    let color: Color = ch.isUppercase ? .white : .black
                    let rank = color == .white ? 0 : 7
                    let k = kingSquare[color.rawValue]
                    guard rankOf(k) == rank else { continue }
                    var rookFile: Int? = nil
                    let up = Character(ch.uppercased())
                    if up == "K" {
                        rookFile = stride(from: 7, to: fileOf(k), by: -1).first { board[squareOf(file: $0, rank: rank)] == Piece(color: color, kind: .rook) }
                    } else if up == "Q" {
                        rookFile = stride(from: 0, to: fileOf(k), by: 1).first { board[squareOf(file: $0, rank: rank)] == Piece(color: color, kind: .rook) }
                    } else if let a = up.asciiValue, a >= 65, a <= 72 {
                        rookFile = Int(a) - 65
                    }
                    guard let f = rookFile, board[squareOf(file: f, rank: rank)] == Piece(color: color, kind: .rook) else { continue }
                    let kingside = f > fileOf(k)
                    let idx = (color == .white ? 0 : 2) + (kingside ? 0 : 1)
                    castleRook[idx] = squareOf(file: f, rank: rank)
                    castling.insert(Castling(rawValue: 1 << idx))
                }
            } else {
                if parts[2].contains("K") { castling.insert(.whiteKing) }
                if parts[2].contains("Q") { castling.insert(.whiteQueen) }
                if parts[2].contains("k") { castling.insert(.blackKing) }
                if parts[2].contains("q") { castling.insert(.blackQueen) }
            }
        }
        ep = nil
        if parts.count > 3, parts[3] != "-", parts[3].count == 2 {
            let f = Int(parts[3].unicodeScalars.first!.value) - 97
            let r = Int(String(parts[3].dropFirst())) ?? 1
            if f >= 0 && f < 8 { ep = squareOf(file: f, rank: r - 1) }
        }
        halfmove = parts.count > 4 ? (Int(parts[4]) ?? 0) : 0
        fullmove = parts.count > 5 ? (Int(parts[5]) ?? 1) : 1
        for sq in 0..<64 { if let p = board[sq], p.kind == .king { kingSquare[p.color.rawValue] = sq } }
        zobrist = computeZobrist()
        repetition = [zobrist]
    }

    func fen() -> String {
        var rows: [String] = []
        for i in 0..<8 {
            let rank = 7 - i
            var row = "", empties = 0
            for file in 0..<8 {
                if let p = board[squareOf(file: file, rank: rank)] {
                    if empties > 0 { row += String(empties); empties = 0 }
                    let letters = ["p", "n", "b", "r", "q", "k"]
                    let ch = letters[p.kind.rawValue]
                    row += p.color == .white ? ch.uppercased() : ch
                } else { empties += 1 }
            }
            if empties > 0 { row += String(empties) }
            rows.append(row)
        }
        var c = ""
        if chess960 {
            // Shredder-FEN: the castling rook's file (upper case for White).
            for idx in 0..<4 where castling.contains(Castling(rawValue: 1 << idx)) {
                let letter = String("ABCDEFGH"[String.Index(utf16Offset: fileOf(castleRook[idx]), in: "ABCDEFGH")])
                c += idx < 2 ? letter : letter.lowercased()
            }
        } else {
            if castling.contains(.whiteKing) { c += "K" }; if castling.contains(.whiteQueen) { c += "Q" }
            if castling.contains(.blackKing) { c += "k" }; if castling.contains(.blackQueen) { c += "q" }
        }
        if c.isEmpty { c = "-" }
        let epStr = ep.map { squareName($0) } ?? "-"
        return "\(rows.joined(separator: "/")) \(side == .white ? "w" : "b") \(c) \(epStr) \(halfmove) \(fullmove)"
    }

    func computeZobrist() -> UInt64 {
        var z: UInt64 = 0
        for sq in 0..<64 { if let p = board[sq] { z ^= Zobrist.piece[p.zIndex][sq] } }
        z ^= Zobrist.castling[castling.rawValue]
        if let e = ep { z ^= Zobrist.epFile[fileOf(e)] }
        if side == .black { z ^= Zobrist.side }
        return z
    }

    // MARK: Make / unmake

    /// Where king and rook start and end for a castling move (standard: m.to is the king's square;
    /// Chess960: m.to is the castling rook's square).
    func castleSquares(_ m: Move) -> (kingTo: Int, rookFrom: Int, rookTo: Int) {
        let rank = rankOf(m.from)
        let kingside: Bool
        let rookFrom: Int
        if chess960 {
            rookFrom = m.to
            kingside = fileOf(m.to) > fileOf(m.from)
        } else {
            kingside = fileOf(m.to) == 6
            rookFrom = castleRook[(rank == 0 ? 0 : 2) + (kingside ? 0 : 1)]
        }
        return (squareOf(file: kingside ? 6 : 2, rank: rank), rookFrom, squareOf(file: kingside ? 5 : 3, rank: rank))
    }

    @discardableResult
    func make(_ m: Move) -> Undo {
        let mover = board[m.from]!
        let undo = Undo(move: m, captured: nil, capturedSquare: m.to,
                        castling: castling, ep: ep, halfmove: halfmove, zobrist: zobrist)
        var capturedPiece: Piece? = nil
        var capturedSquare = m.to

        // XOR out the current castling-rights and ep contributions; re-added at the end.
        zobrist ^= Zobrist.castling[castling.rawValue]
        if let e = ep { zobrist ^= Zobrist.epFile[fileOf(e)] }

        // Castling (both kinds): lift king and rook, then put them down — in Chess960 they can swap squares.
        if m.flag == .castle {
            let (kingTo, rookFrom, rookTo) = castleSquares(m)
            let rook = board[rookFrom]!
            board[m.from] = nil; board[rookFrom] = nil
            board[kingTo] = mover; board[rookTo] = rook
            zobrist ^= Zobrist.piece[mover.zIndex][m.from] ^ Zobrist.piece[mover.zIndex][kingTo]
            zobrist ^= Zobrist.piece[rook.zIndex][rookFrom] ^ Zobrist.piece[rook.zIndex][rookTo]
            kingSquare[mover.color.rawValue] = kingTo
            if mover.color == .white { castling.subtract([.whiteKing, .whiteQueen]) } else { castling.subtract([.blackKing, .blackQueen]) }
            ep = nil
            halfmove += 1
            if side == .black { fullmove += 1 }
            zobrist ^= Zobrist.castling[castling.rawValue]
            zobrist ^= Zobrist.side
            side = side.other
            repetition.append(zobrist)
            return Undo(move: m, captured: nil, capturedSquare: m.to, castling: undo.castling, ep: undo.ep, halfmove: undo.halfmove, zobrist: undo.zobrist)
        }

        // Captured piece (en passant captures on a different square than `to`).
        if m.flag == .enPassant {
            capturedSquare = squareOf(file: fileOf(m.to), rank: rankOf(m.from))
            capturedPiece = board[capturedSquare]
            board[capturedSquare] = nil
        } else if let target = board[m.to] {
            capturedPiece = target
            capturedSquare = m.to
        }
        if let cap = capturedPiece { zobrist ^= Zobrist.piece[cap.zIndex][capturedSquare] }

        // Move the piece (handling promotion).
        board[m.from] = nil
        zobrist ^= Zobrist.piece[mover.zIndex][m.from]
        let placed: Piece = (m.flag == .promotion) ? Piece(color: mover.color, kind: m.promo ?? .queen) : mover
        board[m.to] = placed
        zobrist ^= Zobrist.piece[placed.zIndex][m.to]
        if mover.kind == .king { kingSquare[mover.color.rawValue] = m.to }

        // Update castling rights: king move, rook move, or rook captured on its home square.
        if mover.kind == .king {
            if mover.color == .white { castling.subtract([.whiteKing, .whiteQueen]) }
            else { castling.subtract([.blackKing, .blackQueen]) }
        }
        if !castling.isEmpty {
            for idx in 0..<4 where m.from == castleRook[idx] || capturedSquare == castleRook[idx] { castling.remove(Castling(rawValue: 1 << idx)) }
        }

        // En-passant target: only after a double pawn push.
        ep = nil
        if m.flag == .doublePush { ep = squareOf(file: fileOf(m.from), rank: (rankOf(m.from) + rankOf(m.to)) / 2) }

        // Halfmove clock (reset on pawn move or capture).
        if mover.kind == .pawn || capturedPiece != nil { halfmove = 0 } else { halfmove += 1 }
        if side == .black { fullmove += 1 }

        // Re-add castling + ep, flip side.
        zobrist ^= Zobrist.castling[castling.rawValue]
        if let e = ep { zobrist ^= Zobrist.epFile[fileOf(e)] }
        zobrist ^= Zobrist.side
        side = side.other

        // Repetition history: reset on irreversible moves, else append.
        if halfmove == 0 { repetition = [zobrist] } else { repetition.append(zobrist) }

        return Undo(move: m, captured: capturedPiece, capturedSquare: capturedSquare,
                    castling: undo.castling, ep: undo.ep, halfmove: undo.halfmove, zobrist: undo.zobrist)
    }

    func unmake(_ u: Undo) {
        side = side.other
        if side == .black { fullmove -= 1 }
        let m = u.move
        if m.flag == .castle {
            let (kingTo, rookFrom, rookTo) = castleSquares(m)
            let king = board[kingTo]!, rook = board[rookTo]!
            board[kingTo] = nil; board[rookTo] = nil
            board[m.from] = king; board[rookFrom] = rook
            kingSquare[king.color.rawValue] = m.from
            castling = u.castling; ep = u.ep; halfmove = u.halfmove; zobrist = u.zobrist
            if !repetition.isEmpty { repetition.removeLast() }
            if repetition.isEmpty { repetition = [zobrist] }
            return
        }
        let placed = board[m.to]!
        let mover: Piece = (m.flag == .promotion) ? Piece(color: placed.color, kind: .pawn) : placed
        board[m.from] = mover
        board[m.to] = nil
        if mover.kind == .king { kingSquare[mover.color.rawValue] = m.from }

        if let cap = u.captured { board[u.capturedSquare] = cap }

        castling = u.castling
        ep = u.ep
        halfmove = u.halfmove
        zobrist = u.zobrist
        if !repetition.isEmpty { repetition.removeLast() }
        if repetition.isEmpty { repetition = [zobrist] }
    }

    // MARK: Attacks & check

    /// Is `sq` attacked by any piece of `color`?
    func isAttacked(_ sq: Int, by color: Color) -> Bool {
        let f = fileOf(sq), r = rankOf(sq)

        // Pawns: a pawn of `color` sits one rank "behind" the target (from the target's view).
        let pr = r - color.forward
        for df in [-1, 1] {
            let pf = f + df
            if onBoard(file: pf, rank: pr), let p = board[squareOf(file: pf, rank: pr)], p.color == color, p.kind == .pawn { return true }
        }
        // Knights
        for (df, dr) in [(-1,-2),(1,-2),(-2,-1),(2,-1),(-2,1),(2,1),(-1,2),(1,2)] {
            let nf = f + df, nr = r + dr
            if onBoard(file: nf, rank: nr), let p = board[squareOf(file: nf, rank: nr)], p.color == color, p.kind == .knight { return true }
        }
        // King (adjacent)
        for df in -1...1 { for dr in -1...1 where !(df == 0 && dr == 0) {
            let kf = f + df, kr = r + dr
            if onBoard(file: kf, rank: kr), let p = board[squareOf(file: kf, rank: kr)], p.color == color, p.kind == .king { return true }
        }}
        // Sliding — diagonals (bishop/queen)
        for (df, dr) in [(-1,-1),(1,-1),(-1,1),(1,1)] {
            var nf = f + df, nr = r + dr
            while onBoard(file: nf, rank: nr) {
                if let p = board[squareOf(file: nf, rank: nr)] {
                    if p.color == color && (p.kind == .bishop || p.kind == .queen) { return true }
                    break
                }
                nf += df; nr += dr
            }
        }
        // Sliding — orthogonals (rook/queen)
        for (df, dr) in [(0,-1),(0,1),(-1,0),(1,0)] {
            var nf = f + df, nr = r + dr
            while onBoard(file: nf, rank: nr) {
                if let p = board[squareOf(file: nf, rank: nr)] {
                    if p.color == color && (p.kind == .rook || p.kind == .queen) { return true }
                    break
                }
                nf += df; nr += dr
            }
        }
        return false
    }

    func inCheck(_ color: Color) -> Bool { isAttacked(kingSquare[color.rawValue], by: color.other) }
}
