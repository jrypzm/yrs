// Stockfish 11 inside the app (GPLv3 — see Stockfish/Copying.txt). It powers the Hard and Extreme bots,
// the coach, hints, threats and Game Review. Easy and Medium keep the app's own small engine, because it
// can play believably weak chess and Stockfish's weakest setting is still ~1350 Elo.
//
// We talk UCI to it through the C bridge (Stockfish/bridge.cpp). Every call here is blocking and runs on
// EngineService's serial queue, never on the main thread. One search thread and a 16 MB hash: the A9 has
// two cores, so one stays free for the UI.

import Foundation

enum Stockfish {
    private static var started = false
    private static var healthy = true
    private static var currentElo: Int? = -1        // -1 = not set yet; nil = full strength
    private static var currentMultiPV = 1

    struct Line { var move: String; var score: Int }   // score in our convention (side to move, MATE-based)

    static var available: Bool { healthy }

    /// Boot the engine (a few hundred ms, once). Safe to call repeatedly.
    static func start() {
        guard !started else { return }
        started = true
        sf_start()
        send("uci")
        guard waitFor("uciok", timeoutMs: 10_000) else { healthy = false; return }
        send("setoption name Hash value 16")
        send("setoption name Threads value 1")
        send("setoption name Contempt value 0")
        send("setoption name Move Overhead value 0")
        send("setoption name Minimum Thinking Time value 0")
        send("isready")
        if !waitFor("readyok", timeoutMs: 10_000) { healthy = false }
    }

    /// Search `fen` for `movetime` ms. `elo` limits strength (1350…2850), nil = full strength.
    /// Returns the chosen move, its score, and the top lines when MultiPV > 1. Nil if Stockfish didn't answer.
    static func search(fen: String, movetime: Int, elo: Int? = nil, multiPV: Int = 1) -> (best: String, score: Int, lines: [Line])? {
        start()
        guard healthy else { return nil }
        drain()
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
        send("go movetime \(max(30, movetime))")

        var lines: [Int: Line] = [:]
        var best: String?
        let deadline = Date().addingTimeInterval(Double(movetime) / 1000 + 4)
        var buf = [CChar](repeating: 0, count: 8192)
        while Date() < deadline {
            guard sf_read(&buf, Int32(buf.count), 250) == 1 else { continue }
            let line = String(cString: buf)
            if line.hasPrefix("bestmove") {
                let parts = line.split(separator: " ")
                if parts.count >= 2 { best = String(parts[1]) }
                break
            }
            if line.hasPrefix("info"), let parsed = parseInfo(line) { lines[parsed.0] = parsed.1 }
        }
        guard let b = best else {
            // No answer in time: stop it and fall back to the app's own engine from now on if it keeps happening.
            send("stop")
            _ = waitFor("bestmove", timeoutMs: 1500)
            healthy = false
            return nil
        }
        if b == "(none)" { return nil }
        let top = (1...max(1, multiPV)).compactMap { lines[$0] }
        let score = lines.values.first(where: { $0.move == b })?.score ?? top.first?.score ?? 0
        return (b, score, top)
    }

    /// "info depth 14 seldepth 20 multipv 1 score cp 31 nodes … pv e2e4 e7e5 …" → (multipv, line)
    private static func parseInfo(_ s: String) -> (Int, Line)? {
        let t = s.split(separator: " ")
        guard let si = t.firstIndex(of: "score"), si + 2 < t.count, let pvi = t.firstIndex(of: "pv"), pvi + 1 < t.count else { return nil }
        if t.contains("lowerbound") || t.contains("upperbound") { return nil }
        var multi = 1
        if let mi = t.firstIndex(of: "multipv"), mi + 1 < t.count, let m = Int(t[mi + 1]) { multi = m }
        guard let v = Int(t[si + 2]) else { return nil }
        let score: Int
        if t[si + 1] == "mate" {
            score = v > 0 ? Engine.MATE - (2 * v - 1) : -(Engine.MATE - 2 * abs(v))
        } else {
            score = max(-20_000, min(20_000, v))
        }
        return (multi, Line(move: String(t[pvi + 1]), score: score))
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
