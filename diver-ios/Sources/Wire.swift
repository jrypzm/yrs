// Diver. One request over one line of its own, and it can be told which of the two internets to take.
//
// YouTube ties the link of a song to the address that asked for it. At home a phone has two addresses, an old kind (4) and a new kind (6),
// and iOS picks one anew for every line. Asked with one and fetched with the other, YouTube answers 403. So here both go the same way.
import Foundation
import Network

enum Road: String, Codable, CaseIterable { case four, six, any
    var ip: NWProtocolIP.Options.Version { switch self { case .four: return .v4; case .six: return .v6; case .any: return .any } }
}

final class Wire {
    enum Cut: LocalizedError { case noRoad, broke(String), slow
        var errorDescription: String? { switch self { case .noRoad: return "no way there"; case .broke(let s): return s; case .slow: return "no answer" } }
    }
    struct Answer { let code: Int, head: [String: String], body: Data }

    private let line: NWConnection, q = DispatchQueue(label: "wire"), ask: Data, into: FileHandle?, part: ((Int) -> Void)?
    private var got = Data(), head: [String: String] = [:], code = 0, want = -1, chunked = false, headed = false, body = Data(), count = 0, over = false, beat = DispatchTime.now()
    private var end: ((Result<Answer, Error>) -> Void)?

    private init(_ u: URL, _ road: Road, _ method: String, _ h: [String: String], _ d: Data?, _ into: FileHandle?, _ part: ((Int) -> Void)?) {
        let tls = NWProtocolTLS.Options(); sec_protocol_options_add_tls_application_protocol(tls.securityProtocolOptions, "http/1.1")
        let tcp = NWProtocolTCP.Options(); tcp.connectionTimeout = 8; tcp.noDelay = true
        let p = NWParameters(tls: tls, tcp: tcp); (p.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = road.ip
        line = NWConnection(host: NWEndpoint.Host(u.host ?? ""), port: 443, using: p); self.into = into; self.part = part
        var path = u.path.isEmpty ? "/" : u.path; if let c = URLComponents(url: u, resolvingAgainstBaseURL: false) { path = c.percentEncodedPath.isEmpty ? "/" : c.percentEncodedPath; if let q = c.percentEncodedQuery { path += "?" + q } }
        var t = "\(method) \(path) HTTP/1.1\r\nHost: \(u.host ?? "")\r\nConnection: close\r\nAccept: */*\r\nAccept-Encoding: identity\r\n"; for (k, v) in h { t += "\(k): \(v)\r\n" }
        if let d { t += "Content-Length: \(d.count)\r\n" }
        ask = Data((t + "\r\n").utf8) + (d ?? Data())
    }
    /// `into` a file for a song, or into memory for an answer. `part` hears how many bytes have come.
    static func send(_ u: URL, _ road: Road, method: String = "GET", head: [String: String] = [:], body: Data? = nil, into: FileHandle? = nil, part: ((Int) -> Void)? = nil) async throws -> Answer {
        var u = u
        for _ in 0 ..< 4 {
            let w = Wire(u, road, method, head, body, into, part)
            let a: Answer = try await withTaskCancellationHandler { try await withCheckedThrowingContinuation { c in w.go { c.resume(with: $0) } } } onCancel: { w.q.async { w.stop(.failure(CancellationError())) } }
            if [301, 302, 303, 307, 308].contains(a.code), let l = a.head["location"], let n = URL(string: l, relativeTo: u)?.absoluteURL, n.scheme == "https" { u = n; continue }
            return a
        }
        throw Cut.broke("sent in circles")
    }
    private func go(_ f: @escaping (Result<Answer, Error>) -> Void) {
        q.async { [self] in
            if over { f(.failure(CancellationError())); return }
            end = f
            line.stateUpdateHandler = { [self] s in
                switch s {
                case .ready: beat = .now(); line.send(content: ask, completion: .contentProcessed { [self] e in if let e { stop(.failure(Cut.broke("\(e)"))) } }); read()
                case .waiting(let e): if case .posix(let c) = e, [.ENETDOWN, .ENETUNREACH, .EHOSTUNREACH, .EADDRNOTAVAIL].contains(c) { stop(.failure(Cut.noRoad)) } else if case .dns = e { stop(.failure(Cut.noRoad)) } else { stop(.failure(Cut.broke("\(e)"))) }
                case .failed(let e): stop(.failure(Cut.broke("\(e)")))
                default: break
                }
            }
            line.start(queue: q); watch()
        }
    }
    private func watch() { q.asyncAfter(deadline: .now() + 2) { [weak self] in guard let self, !self.over else { return }; if self.beat + 14 < .now() { self.stop(.failure(Cut.slow)) } else { self.watch() } } }
    private func stop(_ r: Result<Answer, Error>) { guard !over else { return }; over = true; line.stateUpdateHandler = nil; line.cancel(); let e = end; end = nil; e?(r) }
    private func read() {
        line.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [self] d, _, done, e in
            if over { return }
            beat = .now()
            if let d, !d.isEmpty { do { try take(d) } catch { stop(.failure(error)); return } }
            if over { return }
            if done || e != nil {
                if headed, want < 0, !chunked { finish() } else { stop(.failure(e.map { Cut.broke("\($0)") } ?? Cut.broke("the line broke"))) }
                return
            }
            read()
        }
    }
    private func finish() { stop(.success(Answer(code: code, head: head, body: body))) }
    private func take(_ d: Data) throws {
        if headed { try more(d); return }
        got.append(d)
        guard let r = got.range(of: Data("\r\n\r\n".utf8)) else { if got.count > 65536 { throw Cut.broke("a strange answer") }; return }
        let l = String(decoding: got[got.startIndex ..< r.lowerBound], as: UTF8.self).components(separatedBy: "\r\n"), rest = Data(got[r.upperBound...]); got = Data()
        code = Int(l[0].split(separator: " ").dropFirst().first ?? "") ?? 0
        for x in l.dropFirst() { if let c = x.firstIndex(of: ":") { head[x[..<c].lowercased()] = x[x.index(after: c)...].trimmingCharacters(in: .whitespaces) } }
        if (100 ..< 200).contains(code) { head = [:]; try take(rest); return }
        headed = true; chunked = head["transfer-encoding"]?.lowercased().contains("chunked") == true; if !chunked { want = Int(head["content-length"] ?? "") ?? -1 }
        if code == 204 || want == 0 { finish(); return }
        if !rest.isEmpty { try more(rest) }
    }
    private func more(_ d: Data) throws {
        if !chunked { try keep(d); if want >= 0, count >= want { finish() }; return }
        got.append(d)
        while true {
            guard let r = got.range(of: Data("\r\n".utf8)) else { return }
            guard let n = Int(String(decoding: got[got.startIndex ..< r.lowerBound], as: UTF8.self).split(separator: ";").first ?? "", radix: 16) else { throw Cut.broke("a strange answer") }
            if n == 0 { finish(); return }
            guard got.endIndex - r.upperBound >= n + 2 else { return }
            try keep(Data(got[r.upperBound ..< r.upperBound + n])); got = Data(got[(r.upperBound + n + 2)...])
        }
    }
    private func keep(_ d: Data) throws {
        count += d.count
        // only a real answer goes into the file, never the page that says no
        if let into, code == 200 || code == 206 { try into.write(contentsOf: d); part?(count) } else if body.count < 24 << 20 { body.append(d) }
    }
}
