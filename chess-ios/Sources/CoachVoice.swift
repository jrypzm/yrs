// What the coach says, in the voice of the coach you picked (Hype, Sage or Grandpa — original characters).
//
// Lines live in Data/coach_lines.json: ~49 situations × 8 lines × 3 coaches, plus ~15 lines per bot.
// A line is only ever chosen for a situation the fact engine (Facts.swift) actually found on the board, and
// its {slots} are filled from those facts — a line whose slots can't all be filled is skipped. The same line
// is never used twice in a row for a situation.
//
// Foundation only (no UIKit), so it is unit-testable off-device. The JSON (~95 KB) is parsed lazily the first
// time a line is needed and kept (well under 1 MB in memory).

import Foundation

enum CoachVoice {

    struct Character { let id: String; let name: String; let tagline: String }

    static let ids = ["hype", "sage", "grandpa"]

    /// The chosen coach (Settings → Coach). Sage by default: calm and clear.
    static var current: String {
        get { let v = UserDefaults.standard.string(forKey: "coachChar") ?? "sage"; return ids.contains(v) ? v : "sage" }
        set { UserDefaults.standard.set(newValue, forKey: "coachChar") }
    }

    private static var data: [String: Any]?
    private static var lastPick: [String: Int] = [:]
    private static let lock = NSLock()
    /// Where to read the line bank from (tests point this at Data/coach_lines.json).
    static var sourceURL: URL? = Bundle.main.url(forResource: "coach_lines", withExtension: "json")

    private static func bank() -> [String: Any]? {
        if let d = data { return d }
        guard let url = sourceURL, let raw = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return nil }
        data = obj
        return obj
    }

    static func character(_ id: String) -> Character {
        lock.lock(); defer { lock.unlock() }
        let c = (bank()?["coaches"] as? [String: Any])?[id] as? [String: Any]
        return Character(id: id, name: c?["name"] as? String ?? id.capitalized, tagline: c?["tagline"] as? String ?? "")
    }

    /// A line for `situation` in the current coach's voice with every {slot} filled, or nil.
    static func line(_ situation: String, _ slots: [String: String], coach: String? = nil) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let sits = bank()?["situations"] as? [String: Any],
              let sit = sits[situation] as? [String: Any],
              let lines = sit[coach ?? current] as? [String] else { return nil }
        return pick(lines, key: "\(coach ?? current).\(situation)", slots: slots)
    }

    /// One of a bot's own lines (keys: greeting, your_good_move, own_blunder, winning, losing, after_win,
    /// after_loss, after_draw).
    static func botLine(_ bot: String, _ key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let bots = bank()?["bots"] as? [String: Any], let b = bots[bot] as? [String: Any],
              let lines = b[key] as? [String] else { return nil }
        return pick(lines, key: "bot.\(bot).\(key)", slots: [:])
    }

    private static func pick(_ lines: [String], key: String, slots: [String: String]) -> String? {
        var usable: [(Int, String)] = []
        for (i, l) in lines.enumerated() {
            if let filled = fill(l, slots) { usable.append((i, filled)) }
        }
        guard !usable.isEmpty else { return nil }
        let last = lastPick[key]
        let fresh = usable.count > 1 ? usable.filter { $0.0 != last } : usable
        guard let choice = fresh.randomElement() else { return nil }
        lastPick[key] = choice.0
        // A line that starts with a slot ("{gain} up after…") still starts with a capital.
        guard let first = choice.1.first, first.isLowercase else { return choice.1 }
        return first.uppercased() + choice.1.dropFirst()
    }

    /// Replace every {slot}; nil if the line names a slot we don't have a value for.
    static func fill(_ template: String, _ slots: [String: String]) -> String? {
        var out = ""
        var i = template.startIndex
        while i < template.endIndex {
            let ch = template[i]
            if ch == "{", let close = template[i...].firstIndex(of: "}") {
                let name = String(template[template.index(after: i)..<close])
                guard let v = slots[name], !v.isEmpty else { return nil }
                out += v
                i = template.index(after: close)
            } else {
                out.append(ch)
                i = template.index(after: i)
            }
        }
        return out
    }

    // MARK: - Choosing the situation from facts

    /// What to talk about after the player's move. `grade` is the grade's key ("blunder", "best", "miss"…).
    /// Returns the situation and its slot values; specific, fact-backed situations win over the generic
    /// grade line when the facts support them.
    static func situation(grade: String, before: Position, move: Move, best: Move?, preScore: Int,
                          reply: Move?, replyScore: Int, opening: String?) -> (String, [String: String]) {
        let san = before.san(move)
        var slots: [String: String] = ["move": san, "square": squareName(move.to)]
        if let k = move.promo ?? before.board[move.from]?.kind { slots["piece"] = Fact.names[k.rawValue] }
        if let b = best { slots["best"] = before.san(b) }
        if let o = opening { slots["opening"] = o }
        let bad = ["inaccuracy", "mistake", "blunder", "miss"].contains(grade)

        if bad {
            // A forced mate was there and you didn't play it.
            if let n = Coach.mateIn(preScore), n > 0, best != nil, best != move {
                slots["mate_in"] = "\(n)"
                return ("missed_mate", slots)
            }
            if grade == "miss" { return ("miss", slots) }
            if grade != "inaccuracy", let a = FactEngine.allowed(before: before, played: move, reply: reply, replyScore: replyScore) {
                if a.targets.isEmpty, a.value == 1, let m = a.move {                // allows mate in one
                    slots["threat"] = m
                    return ("mate_threat", slots)
                }
                let after = before.copy(); _ = after.make(move)
                if let t = a.targets.first, let sq = a.square, FactEngine.isHanging(sq, in: after) {
                    slots["square"] = squareName(sq)
                    if t == .queen { return ("hung_queen", slots) }
                    if t != .pawn { slots["piece"] = Fact.names[t.rawValue]; return ("hung_piece", slots) }
                }
                // The threat was already there before your move and you let it happen.
                if let th = FactEngine.threat(against: before.side, in: before), let m = a.move, th.move == m {
                    slots["threat"] = m
                    return ("threat_ignored", slots)
                }
            }
            return (grade, slots)
        }

        if grade == "brilliant" || grade == "great" { return (grade, slots) }
        if grade == "book" { return (opening != nil ? "opening_named" : "book", slots) }

        let facts = FactEngine.moveFacts(before: before, move: move)
        if let f = facts.first(where: { $0.tag == .fork }), let t = f.targets.first(where: { $0 != .king }), let p = f.piece {
            slots["piece"] = Fact.names[p.rawValue]; slots["target"] = Fact.names[t.rawValue]
            return ("fork_found", slots)
        }
        if let f = facts.first(where: { $0.tag == .pin }), let p = f.piece, let t = f.targets.first {
            slots["piece"] = Fact.names[p.rawValue]; slots["target"] = Fact.names[t.rawValue]
            return ("pin_found", slots)
        }
        if let f = facts.first(where: { $0.tag == .skewer }), let p = f.piece, let t = f.targets.first {
            slots["piece"] = Fact.names[p.rawValue]; slots["target"] = Fact.names[t.rawValue]
            return ("skewer_found", slots)
        }
        if let f = facts.first(where: { $0.tag == .discovered }), let t = f.targets.first {
            slots["target"] = Fact.names[t.rawValue]
            return ("discovered_attack", slots)
        }
        if let w = FactEngine.bestWins(before: before, best: move, score: preScore), let t = w.targets.first {
            slots["gain"] = (t == .queen ? "the " : "a ") + Fact.names[t.rawValue]
            slots["target"] = Fact.names[t.rawValue]
            return ("won_material", slots)
        }
        if facts.contains(where: { $0.tag == .promotion }) { return ("promotion", slots) }
        if move.flag == .enPassant { return ("en_passant", slots) }
        if facts.contains(where: { $0.tag == .castled }) { return ("castled", slots) }
        if facts.contains(where: { $0.tag == .check }), Double.random(in: 0..<1) < 0.5 { return ("check_given", slots) }
        return (grade, slots)
    }
}
