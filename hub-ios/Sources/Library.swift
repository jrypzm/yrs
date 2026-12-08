// What the app remembers between launches, with no account: the repos and people you favorite, the
// searches you've run, and the repos and people you've opened. All of it lives in UserDefaults — small,
// private, on the device only. (Watching repos for releases lives in Watch.swift; favorites here are
// just quick-access bookmarks, for people too, and don't spend any API budget.)

import UIKit

/// What a search looks through. GitHub serves all four of these to signed-out requests.
enum SearchScope: Int, CaseIterable {
    case repos, users, issues, commits
    var title: String {
        switch self {
        case .repos: return "Repos"
        case .users: return "Users"
        case .issues: return "Issues"
        case .commits: return "Commits"
        }
    }
    static var titles: [String] { allCases.map { $0.title } }
}

/// A saved reference to a repository ("owner/name") or a person ("login"). Used for both favorites and
/// the recently-viewed list, stored as "repo:owner/name" / "user:login".
struct Ref: Equatable {
    enum Kind: String { case repo, user }
    let kind: Kind
    let id: String

    var stored: String { "\(kind.rawValue):\(id)" }

    init(kind: Kind, id: String) { self.kind = kind; self.id = id }

    init?(stored s: String) {
        guard let c = s.firstIndex(of: ":") else { return nil }
        guard let k = Kind(rawValue: String(s[..<c])) else { return nil }
        let id = String(s[s.index(after: c)...])
        guard !id.isEmpty else { return nil }
        self.kind = k; self.id = id
    }

    /// The screen this reference opens.
    func open() -> UIViewController { kind == .repo ? RepoVC(id) : UserVC(id) }

    /// A one-word note shown under the name in a list.
    var note: String { kind == .user ? "person" : "" }
}

/// Repos and people you've bookmarked for quick access. Toggled from the ••• menu on their screens.
enum Favorites {
    private static let key = "fav.items"
    private static var d: UserDefaults { .standard }

    /// Newest first.
    static var all: [Ref] { (d.stringArray(forKey: key) ?? []).compactMap(Ref.init(stored:)) }

    private static func save(_ refs: [Ref]) { d.set(refs.map { $0.stored }, forKey: key) }

    static func contains(_ kind: Ref.Kind, _ id: String) -> Bool { all.contains(Ref(kind: kind, id: id)) }

    static func toggle(_ kind: Ref.Kind, _ id: String) {
        let ref = Ref(kind: kind, id: id)
        var items = all
        if let i = items.firstIndex(of: ref) { items.remove(at: i) } else { items.insert(ref, at: 0) }
        save(items)
    }

    static func remove(_ ref: Ref) { save(all.filter { $0 != ref }) }
}

/// The searches you've run and the repos and people you've opened — so the home screen can offer them
/// again. Each list is capped and de-duplicated, newest first.
enum History {
    private static let searchKey = "hist.searches"
    private static let viewKey = "hist.viewed"
    private static let cap = 12
    private static var d: UserDefaults { .standard }

    // recent searches (the text you typed)

    static var searches: [String] { d.stringArray(forKey: searchKey) ?? [] }

    static func addSearch(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var a = searches.filter { $0.caseInsensitiveCompare(t) != .orderedSame }
        a.insert(t, at: 0)
        d.set(Array(a.prefix(cap)), forKey: searchKey)
    }

    static func removeSearch(_ q: String) { d.set(searches.filter { $0 != q }, forKey: searchKey) }

    static func clearSearches() { d.removeObject(forKey: searchKey) }

    // recently opened repos and people

    static var viewed: [Ref] { (d.stringArray(forKey: viewKey) ?? []).compactMap(Ref.init(stored:)) }

    static func addRepo(_ full: String) { add(Ref(kind: .repo, id: full)) }
    static func addUser(_ login: String) { add(Ref(kind: .user, id: login)) }

    private static func add(_ ref: Ref) {
        guard !ref.id.isEmpty else { return }
        var v = viewed.filter { $0 != ref }
        v.insert(ref, at: 0)
        d.set(Array(v.prefix(cap)).map { $0.stored }, forKey: viewKey)
    }

    static func removeViewed(_ ref: Ref) { d.set(viewed.filter { $0 != ref }.map { $0.stored }, forKey: viewKey) }

    static func clearViewed() { d.removeObject(forKey: viewKey) }
}
