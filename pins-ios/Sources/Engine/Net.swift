// The phone side of the Pinterest client: URLSession for the network, the sign-in page's cookie store for
// your login, and your account state. Your login (the session cookie) lives only in this app's cookie store
// on your iPhone; it is attached to Pinterest requests and never written to a file or sent anywhere else.

import UIKit
import WebKit

/// What Safari on this iPhone calls itself (Pinterest sends a smaller reply to Safari than to unknown apps).
let safariUA: String = {
    let v = ProcessInfo.processInfo.operatingSystemVersion
    let os = v.patchVersion > 0 ? "\(v.majorVersion)_\(v.minorVersion)_\(v.patchVersion)" : "\(v.majorVersion)_\(v.minorVersion)"
    return "Mozilla/5.0 (iPhone; CPU iPhone OS \(os) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(v.majorVersion).0 Mobile/15E148 Safari/604.1"
}()

/// The user agent for Pinterest's resource API. With an iPhone user agent Pinterest answers with its mobile-web
/// reply: five pins a page instead of 25, and no carousel data, so multi-photo pins arrive as single pictures
/// (checked against the live site on 2026-12-25: the same search gave 5 pins and 0 carousels as an iPhone, 23 pins
/// and 6 carousels as Safari on a Mac). The sign-in page keeps the iPhone agent, so it looks right on the phone.
let apiUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

/// Whether this is a 2 GB phone like the iPhone 6s (it gets smaller caches and fewer parallel jobs).
let lowRAM = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824 <= 2.5

/// Every request goes out on one session: HTTP/2 to Pinterest (HTTP/3 when iOS finds it), Brotli replies,
/// no cookie handling of its own (the client attaches yours), no HTTP cache (the app keeps its own).
struct URLSessionTransport: Transport {
    static let api: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.httpMaximumConnectionsPerHost = 4
        c.timeoutIntervalForRequest = 20
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (d, r) = try await URLSessionTransport.api.data(for: request)
        guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (d, h)
    }
}

/// The sign-in page's cookies (WebKit's own store, where Pinterest's login page put them).
struct WebCookies: CookieJar {
    @MainActor private static func read() async -> (String, String) {
        let all = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let mine = all.filter { $0.domain.contains("pinterest") }
        return (mine.map { "\($0.name)=\($0.value)" }.joined(separator: "; "), mine.first { $0.name == "csrftoken" }?.value ?? "")
    }

    @MainActor private static func keep(_ fields: [String: String], _ url: URL) {
        let fresh = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
            .filter { $0.domain.contains("pinterest") && !$0.value.isEmpty }
        let store = WKWebsiteDataStore.default().httpCookieStore
        for c in fresh { store.setCookie(c) }
    }

    func header() async -> (cookie: String, csrf: String) { await WebCookies.read() }

    func absorb(_ response: HTTPURLResponse) async {
        guard let url = response.url, let fields = response.allHeaderFields as? [String: String],
              fields.keys.contains(where: { $0.lowercased() == "set-cookie" }) else { return }
        await WebCookies.keep(fields, url)
    }
}

/// The one Pinterest client the whole app shares.
let pinterest = PinterestClient(
    transport: URLSessionTransport(), cookies: WebCookies(), userAgent: apiUA,
    refreshSession: { await Account.touch() },
    log: { line in Task { @MainActor in Diag.add(line) } },
    onExpired: { Task { @MainActor in Account.markExpired() } })

/// Your Pinterest account on this phone.
@MainActor
enum Account {
    static let changed = Notification.Name("yrs.pins.account")
    static let expiryChanged = Notification.Name("yrs.pins.expired")

    static var isSignedIn: Bool { UserDefaults.standard.bool(forKey: "signedIn") }
    /// Pinterest refused a signed-in request twice: you're still "signed in", but a banner offers a fresh sign-in.
    private(set) static var expired = false

    /// Looks at the sign-in page's cookies and remembers whether you're signed in.
    @discardableResult
    static func refresh() async -> Bool {
        let all = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let auth = all.first { $0.name == "_auth" && $0.domain.contains("pinterest") }?.value ?? ""
        let yes = !auth.isEmpty && auth != "0"
        let was = isSignedIn
        UserDefaults.standard.set(yes, forKey: "signedIn")
        if yes, expired { expired = false; NotificationCenter.default.post(name: expiryChanged, object: nil) }
        if was != yes { NotificationCenter.default.post(name: changed, object: nil) }
        return yes
    }

    static func markExpired() {
        guard isSignedIn, !expired else { return }
        expired = true
        NotificationCenter.default.post(name: expiryChanged, object: nil)
    }

    static func signOut() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records.filter { $0.displayName.contains("pinterest") })
        UserDefaults.standard.set(false, forKey: "signedIn")
        UserDefaults.standard.removeObject(forKey: "username")
        expired = false
        Warm.forget()
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// Asks pinterest.com for a plain page so it re-issues the cookies it rotates (session, CSRF), and keeps them.
    /// Called only when a signed-in request is refused, never at start-up.
    nonisolated static func touch() async {
        var req = URLRequest(url: URL(string: "https://www.pinterest.com/")!)
        req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        let (cookie, _) = await WebCookies().header()
        if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
        guard let (_, resp) = try? await URLSessionTransport().send(req) else { return }
        await WebCookies().absorb(resp)
    }

    /// Your username (for your boards and pins). Pinterest has no "who am I" endpoint, so it's read once from
    /// your signed-in home page, then kept.
    static func whoami() async -> String? {
        if let u = UserDefaults.standard.string(forKey: "username"), !u.isEmpty { return u }
        guard isSignedIn else { return nil }
        let name = await fetchUsername()
        if let name { UserDefaults.standard.set(name, forKey: "username") }
        return name
    }

    nonisolated private static func fetchUsername() async -> String? {
        var req = URLRequest(url: URL(string: "https://www.pinterest.com/")!)
        req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        let (cookie, _) = await WebCookies().header()
        if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
        guard let (d, _) = try? await URLSessionTransport().send(req) else { return nil }
        return Profile.username(in: String(decoding: d, as: UTF8.self))
    }
}
