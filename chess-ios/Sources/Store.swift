// Everything the app remembers, as tiny JSON in UserDefaults — no files, no accounts, nothing leaves the
// phone: the game in progress, finished games (for Game Review), stats, lesson progress, and puzzle
// rating / streaks / the spaced-repetition queue of positions you got wrong.

import Foundation

struct SavedGame: Codable {
    var mode: String          // "pass" or "bot"
    var level: String?        // Engine.Level.rawValue, for bot games
    var humanWhite: Bool      // which colour you play in a bot game
    var whiteBottom: Bool     // board orientation
    var moves: [String]       // every move so far, in UCI ("e2e4", "e7e8q")
    var coach: Bool? = nil
    var tc: TimeControl? = nil        // time control (nil = untimed, for games saved by older versions)
    var clock: [Double]? = nil        // seconds left [white, black]
    var recorded: Bool? = nil         // already counted in stats / recent games (undo after the end)
    var fen: String? = nil            // start position when it isn't the standard one (Chess960)
    var chess960: Bool? = nil
}

struct GameRecord: Codable {
    var date: Date
    var mode: String          // "pass" or "bot"
    var level: String?
    var humanWhite: Bool
    var moves: [String]
    var result: String        // "1-0", "0-1", "1/2-1/2"
    var summary: String       // "Checkmate — White wins"
    var fen: String? = nil    // non-standard start (Chess960)
    var chess960: Bool? = nil
}

struct Stats: Codable {
    var bot: [String: [Int]] = [:]   // level → [wins, losses, draws] from your point of view
    var passPlay: Int = 0
}

/// A position to practise again later (a puzzle you missed, or a mistake from one of your games).
struct ReviewCard: Codable {
    var id: String            // puzzle id, or "g-<hash>" for a game mistake
    var fen: String
    var moves: [String]       // for game mistakes: [best move]; for puzzles: the full Lichess line
    var title: String
    var due: Date
    var interval: Double      // days
    var isPuzzle: Bool
}

struct PuzzleState: Codable {
    var rating: Double = 1200
    var solved: [String] = []
    var failed: [String] = []
    var bestStreak: Int = 0
    var dayStreak: Int = 0
    var lastDay: String = ""
    var cards: [ReviewCard] = []
    var dailySolved: String = ""
}

enum Store {
    private static let d = UserDefaults.standard
    private static let io = DispatchQueue(label: "yrs.chess.store", qos: .utility)

    private static func put<T: Encodable>(_ v: T?, _ key: String) {
        guard let v = v else { d.removeObject(forKey: key); return }
        if let data = try? JSONEncoder().encode(v) { d.set(data, forKey: key) }
    }
    private static func get<T: Decodable>(_ t: T.Type, _ key: String) -> T? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(t, from: data)
    }

    // MARK: Game in progress (saved off the main thread, so a move never waits on it)

    static func save(_ game: SavedGame?) {
        io.async { put(game, "savedGame") }
    }
    static func load() -> SavedGame? { io.sync { get(SavedGame.self, "savedGame") } }
    static var hasSavedGame: Bool { io.sync { d.data(forKey: "savedGame") != nil } }

    // MARK: Finished games (the last 30, newest first)

    static func recordGame(_ g: GameRecord) {
        var all = games()
        all.insert(g, at: 0)
        if all.count > 30 { all.removeLast(all.count - 30) }
        put(all, "games")
    }
    static func games() -> [GameRecord] { get([GameRecord].self, "games") ?? [] }

    // MARK: Stats

    static func stats() -> Stats { get(Stats.self, "stats") ?? Stats() }

    /// Record a finished bot game from your point of view: 0 = win, 1 = loss, 2 = draw.
    static func recordBot(level: String, outcome: Int) {
        var s = stats()
        var row = s.bot[level] ?? [0, 0, 0]
        if outcome >= 0 && outcome < 3 { row[outcome] += 1 }
        s.bot[level] = row
        put(s, "stats")
    }

    static func recordPassPlay() {
        var s = stats()
        s.passPlay += 1
        put(s, "stats")
    }

    // MARK: Lessons

    static func lessonsDone() -> Set<String> { Set(d.stringArray(forKey: "lessonsDone") ?? []) }
    static func markLesson(_ id: String) {
        var s = lessonsDone(); s.insert(id)
        d.set(Array(s), forKey: "lessonsDone")
    }

    // MARK: Puzzles

    static func puzzles() -> PuzzleState { get(PuzzleState.self, "puzzles") ?? PuzzleState() }
    static func savePuzzles(_ p: PuzzleState) { put(p, "puzzles") }

    static func today() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date())
    }

    /// Count today towards the daily streak (call when a puzzle or lesson is completed).
    static func touchStreak(_ p: inout PuzzleState) {
        let t = today()
        if p.lastDay == t { return }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        if let last = f.date(from: p.lastDay), let now = f.date(from: t),
           Calendar.current.dateComponents([.day], from: last, to: now).day == 1 {
            p.dayStreak += 1
        } else {
            p.dayStreak = 1
        }
        p.lastDay = t
    }

    /// Add a position to the "practise again" queue (or reset it if it's already there).
    static func addCard(_ c: ReviewCard) {
        var p = puzzles()
        p.cards.removeAll { $0.id == c.id }
        p.cards.append(c)
        if p.cards.count > 200 { p.cards.removeFirst(p.cards.count - 200) }
        savePuzzles(p)
    }

    /// Spaced repetition: right → the gap grows ×2.5 (1 → 2.5 → 6 → 15 days …); wrong → back to tomorrow.
    static func gradeCard(_ id: String, correct: Bool) {
        var p = puzzles()
        guard let i = p.cards.firstIndex(where: { $0.id == id }) else { return }
        var c = p.cards[i]
        c.interval = correct ? max(1, c.interval * 2.5) : 1
        c.due = Date().addingTimeInterval(c.interval * 86_400)
        if correct && c.interval > 40 { p.cards.remove(at: i) } else { p.cards[i] = c }
        savePuzzles(p)
    }

    static func dueCards() -> [ReviewCard] { puzzles().cards.filter { $0.due <= Date() } }
}
