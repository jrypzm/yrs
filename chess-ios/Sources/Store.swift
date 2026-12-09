// Saving the game in progress (so you can quit and come back to it) and keeping simple win/loss/draw
// stats. Everything is tiny JSON in UserDefaults — no files, no accounts, nothing leaves the phone.

import Foundation

struct SavedGame: Codable {
    var mode: String          // "pass" or "bot"
    var level: String?        // Engine.Level.rawValue, for bot games
    var humanWhite: Bool      // which colour you play in a bot game
    var whiteBottom: Bool     // board orientation
    var moves: [String]       // every move so far, in UCI ("e2e4", "e7e8q")
}

struct Stats: Codable {
    var bot: [String: [Int]] = [:]   // level → [wins, losses, draws] from your point of view
    var passPlay: Int = 0
}

enum Store {
    private static let d = UserDefaults.standard
    private static let gameKey = "savedGame"
    private static let statsKey = "stats"

    // MARK: Saved game

    static func save(_ game: SavedGame?) {
        guard let game = game else { d.removeObject(forKey: gameKey); return }
        if let data = try? JSONEncoder().encode(game) { d.set(data, forKey: gameKey) }
    }

    static func load() -> SavedGame? {
        guard let data = d.data(forKey: gameKey) else { return nil }
        return try? JSONDecoder().decode(SavedGame.self, from: data)
    }

    static var hasSavedGame: Bool { d.data(forKey: gameKey) != nil }

    // MARK: Stats

    static func stats() -> Stats {
        guard let data = d.data(forKey: statsKey), let s = try? JSONDecoder().decode(Stats.self, from: data) else { return Stats() }
        return s
    }

    private static func saveStats(_ s: Stats) {
        if let data = try? JSONEncoder().encode(s) { d.set(data, forKey: statsKey) }
    }

    /// Record a finished bot game from your point of view: 0 = win, 1 = loss, 2 = draw.
    static func recordBot(level: String, outcome: Int) {
        var s = stats()
        var row = s.bot[level] ?? [0, 0, 0]
        if outcome >= 0 && outcome < 3 { row[outcome] += 1 }
        s.bot[level] = row
        saveStats(s)
    }

    static func recordPassPlay() {
        var s = stats()
        s.passPlay += 1
        saveStats(s)
    }
}
