// Stockfish inside the app (GPLv3 — see Stockfish/Copying.txt). It powers the Hard and Extreme bots,
// the coach, hints, threats and Game Review. Easy and Medium keep the app's own small engine, because it
// can play believably weak, human-looking chess.
//
// We talk UCI to it through the C bridge (Stockfish/bridge.cpp). Every call here is blocking and runs on
// EngineService's serial queue, never on the main thread. One search thread and a 16 MB hash: the A9 has
// two cores, so one stays free for the UI.
//
// Every search has three hard limits at once — a depth, a node cap and a time cap — and Stockfish stops at
// whichever comes first. If Stockfish ever fails to answer, a watchdog stops it, resets it (ucinewgame +
// isready handshake) and retries the search once. Only if that reset fails too does the app fall back to its
// own engine for the rest of the session. (A true process restart isn't possible: Stockfish lives inside
// the app's process and keeps global state, so a reset handshake is the deepest restart there is.)

import Foundation

enum Stockfish {
    private static var started = false
    private static var healthy = true
    private static var currentElo: Int? = -1        // -1 = not set yet; nil = full strength
    private static var currentMultiPV = 1
    private(set) static var resets = 0               // watchdog resets this session (for diagnostics)

    struct Line { var move: String; var score: Int; var depth: Int }   // score: side to move, MATE-based
    struct Result { var best: String; var score: Int; var depth: Int; var lines: [Line] }

    struct Limits {
        var depth: Int? = nil
        var nodes: Int? = nil
        var movetime: Int                    // hard time cap, ms
    }

    static var available: Bool { healthy }

    /// Boot the engine (a few hundred ms, once). Safe to call repeatedly.
    static func start() {
        guard !started else { return }
        started = true
        sf_start()
        send("uci")
        guard waitFor("uciok", timeoutMs: 10_000) else { healthy = false; return }
        configure()
        send("isready")
        if !waitFor("readyok", timeoutMs: 10_000) { healthy = false }
    }

    private static func configure() {
        send("setoption name Hash value 16")
        send("setoption name Threads value 1")
        send("setoption name Contempt value 0")
        send("setoption name Move Overhead value 0")
        send("setoption name Minimum Thinking Time value 0")
        currentElo = -1
        currentMultiPV = 1
        currentChess960 = false
    }
    private static var currentChess960 = false

    /// Search `fen` within `limits`. `elo` limits strength (1350…2850), nil = full strength.
    /// Nil only if Stockfish couldn't answer even after a watchdog reset.
    static func search(fen: String, limits: Limits, elo: Int? = nil, multiPV: Int = 1, chess960: Bool = false) -> Result? {
        start()
        guard healthy else { return nil }
        if let r = attempt(fen: fen, limits: limits, elo: elo, multiPV: multiPV, chess960: chess960) { return r.best == "(none)" ? nil : r }
        // Watchdog: Stockfish didn't answer in time. Reset it and try once more.
        guard reset() else { healthy = false; return nil }
        if let r = attempt(fen: fen, limits: limits, elo: elo, multiPV: multiPV, chess960: chess960) { return r.best == "(none)" ? nil : r }
        healthy = false
        return nil
    }

    /// Old signature kept for callers that only care about time.
    static func search(fen: String, movetime: Int, elo: Int? = nil, multiPV: Int = 1) -> Result? {
        search(fen: fen, limits: Limits(movetime: movetime), elo: elo, multiPV: multiPV)
    }

    private static func attempt(fen: String, limits: Limits, elo: Int?, multiPV: Int, chess960: Bool) -> Result? {
        drain()
        // Chess960: Shredder-FEN castling in, king-takes-rook castling moves out.
        if chess960 != currentChess960 { send("setoption name UCI_Chess960 value \(chess960)"); currentChess960 = chess960 }
        if elo != currentElo {
            if let e = elo {
                send("setoption name UCI_LimitStrength value true")
                send("setoption name UCI_Elo value \(max(1350, min(2850, e)))")
            } else {
                send("setoption name UCI_LimitStrength value false")
            }
            currentElo = elo
        }
        if multiPV != currentMultiPV { send("setoption name MultiPV value \(multiPV)"); currentMultiPV = multiPV }
        send("position fen \(fen)")
        var go = "go movetime \(max(30, limits.movetime))"
        if let d = limits.depth { go += " depth \(max(1, d))" }
        if let n = limits.nodes { go += " nodes \(max(1000, n))" }
        send(go)

        var lines: [Int: Line] = [:]
        var best: String?
        // The engine itself stops at the time cap; the extra 2.5 s is only the watchdog's patience.
        let deadline = Date().addingTimeInterval(Double(limits.movetime) / 1000 + 2.5)
        var buf = [CChar](repeating: 0, count: 8192)
        while Date() < deadline {
            guard sf_read(&buf, Int32(buf.count), 200) == 1 else { continue }
            let line = String(cString: buf)
            if line.hasPrefix("bestmove") {
                let parts = line.split(separator: " ")
                if parts.count >= 2 { best = String(parts[1]) }
                break
            }
            if line.hasPrefix("info"), let parsed = parseInfo(line) { lines[parsed.0] = parsed.1 }
        }
        guard let b = best else { return nil }
        let top = (1...max(1, multiPV)).compactMap { lines[$0] }
        let mine = lines.values.first(where: { $0.move == b }) ?? top.first
        return Result(best: b, score: mine?.score ?? 0, depth: mine?.depth ?? 0, lines: top)
    }

    /// Stop whatever it's doing and bring it back to a clean, answering state.
    private static func reset() -> Bool {
        resets += 1
        send("stop")
        _ = waitFor("bestmove", timeoutMs: 1500)
        drain()
        send("ucinewgame")
        configure()
        send("setoption name UCI_LimitStrength value false")
        send("setoption name MultiPV value 1")
        send("isready")
        return waitFor("readyok", timeoutMs: 4000)
    }

    /// "info depth 14 seldepth 20 multipv 1 score cp 31 nodes … pv e2e4 e7e5 …" → (multipv, line)
    private static func parseInfo(_ s: String) -> (Int, Line)? {
        let t = s.split(separator: " ")
        guard let si = t.firstIndex(of: "score"), si + 2 < t.count, let pvi = t.firstIndex(of: "pv"), pvi + 1 < t.count else { return nil }
        if t.contains("lowerbound") || t.contains("upperbound") { return nil }
        var multi = 1
        if let mi = t.firstIndex(of: "multipv"), mi + 1 < t.count, let m = Int(t[mi + 1]) { multi = m }
        var depth = 0
        if let di = t.firstIndex(of: "depth"), di + 1 < t.count, let d = Int(t[di + 1]) { depth = d }
        guard let v = Int(t[si + 2]) else { return nil }
        let score: Int
        if t[si + 1] == "mate" {
            score = v > 0 ? Engine.MATE - (2 * v - 1) : -(Engine.MATE - 2 * abs(v))
        } else {
            score = max(-20_000, min(20_000, v))
        }
        return (multi, Line(move: String(t[pvi + 1]), score: score, depth: depth))
    }

    private static func send(_ s: String) { sf_send(s) }

    private static func drain() {
        var buf = [CChar](repeating: 0, count: 8192)
        while sf_read(&buf, Int32(buf.count), 0) == 1 {}
    }

    @discardableResult
    private static func waitFor(_ prefix: String, timeoutMs: Int) -> Bool {
        var buf = [CChar](repeating: 0, count: 8192)
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000)
        while Date() < deadline {
            if sf_read(&buf, Int32(buf.count), 200) == 1, String(cString: buf).hasPrefix(prefix) { return true }
        }
        return false
    }
}
