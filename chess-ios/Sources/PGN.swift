// PGN export and import, plus FEN detection, for the review / analysis board.
//
// Export writes the standard seven-tag roster and SAN movetext wrapped at 80 columns.
// Import is forgiving: it skips tags (except [FEN] / [SetUp]), {comments}, ;line comments, (variations),
// $NAGs, move numbers, "!?"-style annotations and the result token, and matches each SAN token against the
// legal moves (also accepting e.p. suffixes, 0-0 for O-O, and a missing or extra +/#). It stops at the first
// token that isn't a legal move and reports how far it got, so a half-broken paste still loads.
//
// Foundation only (no UIKit), unit-tested off-device.

import Foundation

enum PGN {

    static func export(startFEN: String, moves: [Move], result: String = "*", white: String = "White",
                       black: String = "Black", event: String = "Casual game", date: Date = Date(), chess960: Bool = false) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy.MM.dd"
        var tags: [(String, String)] = [("Event", event), ("Site", "yrs. chess (offline)"), ("Date", df.string(from: date)),
                                        ("Round", "-"), ("White", white), ("Black", black), ("Result", result)]
        if chess960 { tags.append(("Variant", "Chess960")) }
        if startFEN != Position.startFEN || chess960 { tags += [("SetUp", "1"), ("FEN", startFEN)] }
        var out = tags.map { "[\($0.0) \"\($0.1.replacingOccurrences(of: "\"", with: "'"))\"]" }.joined(separator: "\n")
        out += "\n\n"

        let p = Position(fen: startFEN, chess960: chess960)
        var tokens: [String] = []
        for (i, m) in moves.enumerated() {
            if p.side == .white { tokens.append("\(p.fullmove).") }
            else if i == 0 { tokens.append("\(p.fullmove)...") }
            tokens.append(p.san(m))
            _ = p.make(m)
        }
        tokens.append(result)
        var line = ""
        for t in tokens {
            if line.count + t.count + 1 > 80 { out += line + "\n"; line = t }
            else { line = line.isEmpty ? t : line + " " + t }
        }
        out += line + "\n"
        return out
    }

    /// Is this text a FEN (and a legal-looking one)?
    static func looksLikeFEN(_ text: String) -> Bool {
        let f = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        guard f.count >= 4 else { return false }
        let ranks = f[0].split(separator: "/", omittingEmptySubsequences: false)
        guard ranks.count == 8, f[1] == "w" || f[1] == "b" else { return false }
        for r in ranks {
            var n = 0
            for c in r {
                if let d = c.wholeNumberValue { n += d }
                else if "prnbqkPRNBQK".contains(c) { n += 1 }
                else { return false }
            }
            if n != 8 { return false }
        }
        let board = String(f[0])
        return board.filter { $0 == "K" }.count == 1 && board.filter { $0 == "k" }.count == 1
    }

    struct Parsed { var startFEN: String; var moves: [Move]; var result: String?; var white: String?; var black: String?; var stoppedAt: String?
                    var chess960 = false }

    static func parse(_ text: String) -> Parsed? {
        // Tags may be one per line or all on one line (a paste into a text field loses its newlines).
        var tags: [String: String] = [:]
        var body = text
        if let re = try? NSRegularExpression(pattern: "\\[([A-Za-z0-9_]+)\\s+\"([^\"]*)\"\\s*\\]") {
            let ns = text as NSString
            for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                tags[ns.substring(with: m.range(at: 1))] = ns.substring(with: m.range(at: 2))
            }
            body = re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: " ")
        }
        body = body.components(separatedBy: .newlines).filter { !$0.hasPrefix("%") }.joined(separator: "\n")
        // Strip comments, variations (nested) and line comments.
        var clean = ""
        var depth = 0, inBrace = false, inLine = false
        for c in body {
            if inLine { if c == "\n" { inLine = false; clean.append(" ") }; continue }
            if inBrace { if c == "}" { inBrace = false }; continue }
            switch c {
            case "{": inBrace = true
            case ";": inLine = true
            case "(": depth += 1
            case ")": depth = max(0, depth - 1)
            default: if depth == 0 { clean.append(c) }
            }
        }
        let fen = tags["FEN"].flatMap { looksLikeFEN($0) ? $0 : nil } ?? Position.startFEN
        let is960 = (tags["Variant"] ?? "").lowercased().contains("960") || (tags["Variant"] ?? "").lowercased().contains("fischer")
        let p = Position(fen: fen, chess960: is960)
        var moves: [Move] = []
        var result: String? = tags["Result"]
        var stopped: String? = nil
        for tokSub in clean.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" }) {
            var tok = String(tokSub)
            if ["1-0", "0-1", "1/2-1/2", "½-½", "*"].contains(tok) { result = tok; break }
            if tok.hasPrefix("$") || tok == "e.p." { continue }
            // "12." / "12..." / "12.e4"
            if let dot = tok.lastIndex(of: "."), tok[..<dot].allSatisfy({ $0.isNumber || $0 == "." }) {
                tok = String(tok[tok.index(after: dot)...])
                if tok.isEmpty { continue }
            }
            guard let m = match(tok, in: p) else { stopped = tok; break }
            moves.append(m)
            _ = p.make(m)
        }
        if moves.isEmpty && tags["FEN"] == nil { return nil }
        return Parsed(startFEN: fen, moves: moves, result: result, white: tags["White"], black: tags["Black"], stoppedAt: stopped, chess960: is960)
    }

    /// The legal move written as `token` in SAN (lenient), or nil.
    static func match(_ token: String, in p: Position) -> Move? {
        func norm(_ s: String) -> String {
            var t = s.replacingOccurrences(of: "0-0-0", with: "O-O-O").replacingOccurrences(of: "0-0", with: "O-O")
            t = t.replacingOccurrences(of: "e.p.", with: "").replacingOccurrences(of: "ep", with: "")
            t = t.filter { !"+#!?".contains($0) }
            return t
        }
        let want = norm(token)
        guard !want.isEmpty else { return nil }
        let legal = p.legalMoves()
        if let m = legal.first(where: { norm(p.san($0)) == want }) { return m }
        // Promotion written without "=" (e8Q) or as UCI-ish long algebraic (e2e4, e7e8q).
        if let m = legal.first(where: { norm(p.san($0)).replacingOccurrences(of: "=", with: "") == want.replacingOccurrences(of: "=", with: "") }) { return m }
        return legal.first { $0.uci == token.lowercased() }
    }
}
