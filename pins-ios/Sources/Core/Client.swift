// Talking to Pinterest the way its own website does: `/resource/<Name>Resource/get/` for reading and
// `/create|update|delete/` for changes. One actor owns every request, so nothing here ever runs on the
// main thread, and replies are turned into typed values before they leave it.
//
// Sign-in rules (learned the hard way):
//   • Pinterest rotates the session and CSRF cookies; every signed-in reply's cookies are kept.
//   • A refused (403) signed-in request is refreshed and retried once. If it's refused again, the app is
//     told the sign-in expired (it shows a banner) — it is never silently signed out.
//   • Pages that read fine signed out are then fetched signed out, so they still work.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends one request. On the phone this is URLSession; in tests it's a fake.
protocol Transport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// The sign-in cookies. On the phone they live in the web view's cookie store, where the sign-in page put them.
protocol CookieJar: Sendable {
    /// The Cookie header and the CSRF token.
    func header() async -> (cookie: String, csrf: String)
    /// Keep the cookies Pinterest rotates back on a signed-in reply.
    func absorb(_ response: HTTPURLResponse) async
}

/// A request, built on the caller's side so only plain values cross into the actor.
struct Call: Sendable {
    let resource: String
    let action: String        // "get", "create", "update", "delete"
    let source: String
    let handler: String
    let data: String          // {"options": …, "context": {}} as text
    let auth: Bool
    let canGuest: Bool

    static func make(_ resource: String, action: String = "get", source: String = "/", handler: String = "index",
                     options: JSON, auth: Bool, canGuest: Bool = false) -> Call {
        let body: JSON = ["options": options, "context": [String: Any]()]
        let d = (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return Call(resource: resource, action: action, source: source, handler: handler, data: d, auth: auth, canGuest: canGuest)
    }

    var isWrite: Bool { action != "get" }

    func request(cookie: String, csrf: String, userAgent: String) -> URLRequest? {
        let base = "https://www.pinterest.com/resource/\(resource)/\(action)/"
        var req: URLRequest
        if isWrite {
            guard let u = URL(string: base) else { return nil }
            req = URLRequest(url: u)
            req.httpMethod = "POST"
            var form = URLComponents()
            form.queryItems = [URLQueryItem(name: "source_url", value: source), URLQueryItem(name: "data", value: data)]
            // URLComponents leaves "+" alone, which a form body would read as a space
            req.httpBody = (form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.setValue("https://www.pinterest.com/", forHTTPHeaderField: "Referer")
            req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        } else {
            guard var c = URLComponents(string: base) else { return nil }
            c.queryItems = [URLQueryItem(name: "source_url", value: source), URLQueryItem(name: "data", value: data)]
            guard let u = c.url else { return nil }
            req = URLRequest(url: u)
        }
        req.timeoutInterval = 20
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        // the one header Pinterest checks (without it: 403 "Invalid Resource Request")
        req.setValue("www/\(handler).js", forHTTPHeaderField: "X-Pinterest-PWS-Handler")
        req.setValue(source, forHTTPHeaderField: "X-Pinterest-Source-Url")
        if auth {
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            if !csrf.isEmpty { req.setValue(csrf, forHTTPHeaderField: "X-CSRFToken") }
            req.setValue("1", forHTTPHeaderField: "X-Requested-With")
        }
        return req
    }
}

/// A line for the Diagnostics screen.
struct RequestLog: Sendable {
    let name: String
    let status: Int
    let ms: Int
    let bytes: Int
    let signedIn: Bool
}

actor PinterestClient {
    private let transport: Transport
    private let cookies: CookieJar
    private let userAgent: String
    private let log: @Sendable (RequestLog) -> Void
    private let onExpired: @Sendable () -> Void
    private let refreshSession: @Sendable () async -> Void

    init(transport: Transport, cookies: CookieJar, userAgent: String,
         refreshSession: @escaping @Sendable () async -> Void = {},
         log: @escaping @Sendable (RequestLog) -> Void = { _ in },
         onExpired: @escaping @Sendable () -> Void = {}) {
        self.transport = transport; self.cookies = cookies; self.userAgent = userAgent
        self.refreshSession = refreshSession; self.log = log; self.onExpired = onExpired
    }

    /// A read. `parse` turns the reply's `data` into typed values here, off the main thread.
    func get<T: Sendable>(_ call: Call, parse: @Sendable (Any?) -> [T]) async throws -> Page<T> {
        let (data, next) = try await run(call, retried: false)
        return Page(items: parse(data), next: next)
    }

    /// A change (save, move, delete, create…). Returns the new object's id when Pinterest gives one.
    @discardableResult
    func write(_ call: Call) async throws -> String? {
        let (data, _) = try await run(call, retried: false)
        return (data as? JSON)?.s("id")
    }

    private func run(_ call: Call, retried: Bool) async throws -> (Any?, String?) {
        let (cookie, csrf) = call.auth ? await cookies.header() : ("", "")
        guard let req = call.request(cookie: cookie, csrf: csrf, userAgent: userAgent) else { throw APIError.bad }
        let start = Date()
        let body: Data, resp: HTTPURLResponse
        do {
            (body, resp) = try await transport.send(req)
        } catch is CancellationError {
            throw CancellationError()
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch let e as URLError {
            log(RequestLog(name: call.resource, status: 0, ms: Int(Date().timeIntervalSince(start) * 1000), bytes: 0, signedIn: call.auth))
            throw APIError.offline(e.code == .notConnectedToInternet ? "No internet connection." : "Couldn't reach Pinterest. Pull down to try again.")
        }
        let code = resp.statusCode
        log(RequestLog(name: call.resource, status: code, ms: Int(Date().timeIntervalSince(start) * 1000), bytes: body.count, signedIn: call.auth))
        if call.auth { await cookies.absorb(resp) }

        if call.auth, code == 401 || code == 403 {
            if !retried {
                // usually just a rotated CSRF token after a while away: refresh the cookies and try once more
                await refreshSession()
                return try await run(call, retried: true)
            }
            onExpired()
            if call.canGuest {
                let guest = Call(resource: call.resource, action: call.action, source: call.source, handler: call.handler,
                                 data: call.data, auth: false, canGuest: false)
                return try await run(guest, retried: true)
            }
            throw APIError.expired
        }
        let json = (try? JSONSerialization.jsonObject(with: body)) as? JSON
        let rr = json?.o("resource_response") ?? [:]
        guard (200 ..< 300).contains(code) else {
            let m = rr.o("error").s("message")
            throw m.isEmpty ? APIError.http(code) : APIError.refused(m)
        }
        guard let json else { throw APIError.bad }
        if call.isWrite {
            let e = rr.o("error")
            if !e.isEmpty { throw APIError.refused(e.s("message").isEmpty ? "Pinterest wouldn't do that." : e.s("message")) }
            if rr.s("status") == "error" || rr.s("status") == "failure" { throw APIError.refused("Pinterest wouldn't do that.") }
        }
        var bm = rr.s("bookmark")
        if bm.isEmpty { bm = (json.o("resource").o("options")["bookmarks"] as? [Any])?.first as? String ?? "" }
        return (rr["data"], bm.isEmpty || bm == "-end-" ? nil : bm)
    }
}
