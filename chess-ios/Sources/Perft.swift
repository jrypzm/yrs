// Perft: the move generator's exam. It walks every legal move sequence to a given depth and counts
// the leaves. Each test position below has a node count that is mathematically known to the last digit
// (from chessprogramming.org). If any count is off, move generation has a bug — the CI build fails.
// A Zobrist self-check confirms the incremental hash always equals a from-scratch recompute, which
// the search's transposition table and threefold-repetition detection both depend on.

import Foundation

extension Position {

    /// Number of leaf nodes at `depth` from this position.
    func perft(_ depth: Int) -> Int {
        if depth == 0 { return 1 }
        let me = side
        var nodes = 0
        for m in generate() {
            let u = make(m)
            if !inCheck(me) { nodes += (depth == 1 ? 1 : perft(depth - 1)) }
            unmake(u)
        }
        return nodes
    }

    /// Walk to `depth`, asserting the incrementally-maintained zobrist equals a fresh recompute at every node.
    func zobristConsistent(_ depth: Int) -> Bool {
        if zobrist != computeZobrist() { return false }
        if depth == 0 { return true }
        let me = side
        for m in generate() {
            let u = make(m)
            var ok = true
            if !inCheck(me) { ok = zobristConsistent(depth - 1) }
            unmake(u)
            if !ok { return false }
            if zobrist != u.zobrist { return false }   // unmake restored the hash exactly
        }
        return true
    }
}

enum Perft {

    struct Case { let name: String; let fen: String; let checks: [(depth: Int, nodes: Int)]; var chess960 = false }

    // Canonical positions and counts (chessprogramming.org "Perft Results").
    static let suite: [Case] = [
        Case(name: "startpos", fen: Position.startFEN,
             checks: [(1, 20), (2, 400), (3, 8902), (4, 197281)]),
        Case(name: "kiwipete", fen: "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
             checks: [(1, 48), (2, 2039), (3, 97862)]),
        Case(name: "position3", fen: "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
             checks: [(1, 14), (2, 191), (3, 2812), (4, 43238)]),
        Case(name: "position4", fen: "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
             checks: [(1, 6), (2, 264), (3, 9467)]),
        Case(name: "position5", fen: "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
             checks: [(1, 44), (2, 1486), (3, 62379)]),
        Case(name: "position6", fen: "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10",
             checks: [(1, 46), (2, 2079), (3, 89890)]),
        // Chess960 (Fischer Random) positions, Shredder-FEN castling; counts from chessprogramming.org's
        // Chess960 perft list, cross-checked with python-chess.
        Case(name: "960-1", fen: "bqnb1rkr/pp3ppp/3ppn2/2p5/5P2/P2P4/NPP1P1PP/BQ1BNRKR w HFhf - 2 9",
             checks: [(1, 21), (2, 528), (3, 12189), (4, 326672)], chess960: true),
        Case(name: "960-2", fen: "2nnrbkr/p1qppppp/8/1ppb4/6PP/3PP3/PPP2P2/BQNNRBKR w HEhe - 1 9",
             checks: [(1, 21), (2, 807), (3, 18002)], chess960: true),
        Case(name: "960-3", fen: "b1q1rrkb/pppppppp/3nn3/8/P7/1PPP4/4PPPP/BQNNRKRB w GE - 1 9",
             checks: [(1, 20), (2, 479), (3, 10471)], chess960: true),
        Case(name: "960-4", fen: "qbbnnrkr/2pp2pp/p7/1p2pp2/8/P3PP2/1PPP1KPP/QBBNNR1R w hf - 0 9",
             checks: [(1, 22), (2, 593), (3, 13440)], chess960: true),
        Case(name: "960-5", fen: "1nbbnrkr/p1p1ppp1/3p4/1p3P1p/3Pq2P/8/PPP1P1P1/QNBBNRKR w HFhf - 0 9",
             checks: [(1, 28), (2, 1120), (3, 31058)], chess960: true),
        Case(name: "960-start", fen: "bnrbkrqn/pppppppp/8/8/8/8/PPPPPPPP/BNRBKRQN w FCfc - 0 1",
             checks: [(1, 19), (2, 361), (3, 7693)], chess960: true),
        Case(name: "960-xfen", fen: "rk2r3/pppbnppp/3p2n1/P2Pp3/4P2q/R5NP/1PP2PP1/1KNQ1BR1 w kq - 0 1",
             checks: [(1, 39), (2, 1631), (3, 61957)], chess960: true),
    ]

    /// Run the whole suite. Returns a human-readable report and whether everything passed.
    static func run() -> (ok: Bool, report: String) {
        var lines: [String] = []
        var allOK = true

        for c in suite {
            // Zobrist consistency on a shallow walk of each position.
            let zob = Position(fen: c.fen, chess960: c.chess960).zobristConsistent(min(3, c.checks.last?.depth ?? 2))
            if !zob { allOK = false; lines.append("\(c.name) zobrist: FAIL") }

            for chk in c.checks {
                let got = Position(fen: c.fen, chess960: c.chess960).perft(chk.depth)
                if got == chk.nodes {
                    lines.append("\(c.name) d\(chk.depth): \(got) ok")
                } else {
                    allOK = false
                    lines.append("\(c.name) d\(chk.depth): got \(got) expected \(chk.nodes) FAIL")
                }
            }
        }

        lines.append(allOK ? "PERFT: ALL PASS" : "PERFT: FAIL")
        return (allOK, lines.joined(separator: "\n"))
    }
}
