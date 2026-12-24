// Opens already full: the first page of your home feed is kept on the phone, so the next launch shows it
// straight away while the fresh page loads, and the first network request starts before any screen is built.

import Foundation

@MainActor
enum Warm {
    private static var file: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("home-v2.json")
    }

    private static var homeTask: Task<Page<Pin>, Error>?

    /// Called first thing at launch: starts fetching home page 1 and opens the picture connection.
    static func start() {
        Pictures.shared.warm()
        guard Account.isSignedIn, homeTask == nil else { return }
        homeTask = Task { try await API.home(nil) }
    }

    /// The fresh first page (the one already on its way, if launch started it).
    static func freshHome() async throws -> Page<Pin> {
        let t = homeTask ?? Task { try await API.home(nil) }
        homeTask = nil
        let page = try await t.value
        save(page.items)
        return page
    }

    /// Last launch's first page, if any (read and decoded off the main thread).
    static func cachedHome() async -> [Pin] {
        let f = file
        return await Task.detached(priority: .userInitiated) {
            guard let d = try? Data(contentsOf: f) else { return [] }
            return (try? JSONDecoder().decode([Pin].self, from: d)) ?? []
        }.value
    }

    private static func save(_ pins: [Pin]) {
        guard !pins.isEmpty else { return }
        let f = file
        Task.detached(priority: .utility) {
            if let d = try? JSONEncoder().encode(pins) { try? d.write(to: f, options: .atomic) }
        }
    }

    static func forget() {
        homeTask?.cancel()
        homeTask = nil
        try? FileManager.default.removeItem(at: file)
    }
}
