// Diver. One request after another over one line of its own, and it can be told which of the two internets to take.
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

    private let line: NWConnection, q = DispatchQueue(label: "wire"), host: String
    private var ask = Data(), into: FileHandle?, part: ((Int) -> Void)?, open = false, dead = false, asked = 0
    private var got = Data(), head: [String: String] = [:], code = 0, want = -1, chunked = false, headed = false, body = Data(), count = 0, over = true, beat = DispatchTime.now()
    private var end: ((Result<Answer, Error>) -> Void)?

    init(_ host: String, _ road: Road) {
        let tls = NWProtocolTLS.Options(); sec_protocol_options_add_tls_application_protocol(tls.securityProtocolOptions, "http/1.1")
        let tcp = NWProtocolTCP.Options(); tcp.connectionTimeout = 5; tcp.noDelay = true
        let p = NWParameters(tls: tls, tcp: tcp); (p.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = road.ip
        self.host = host; line = NWConnection(host: NWEndpoint.Host(host), port: 443, using: p)
    }
    deinit { line.cancel() }
    func hang() { q.async { self.dead = true; self.line.cancel() } }

    /// One question on a line of its own. `into` a file for a song, or into memory for an answer. `part` hears how many bytes have come.
    static func send(_ u: URL, _ road: Road, method: String = "GET", head: [String: String] = [:], body: Data? = nil, into: FileHandle? = nil, part: ((Int) -> Void)? = nil) async throws -> Answer {
        let w = Wire(u.host ?? "", road); defer { w.hang() }
        return try await w.send(u, method: method, head: head, body: body, into: into, last: true, part: part)
    }
    /// The next question on this line; unless it is the last, the line stays for another.
    func send(_ u: URL, method: String = "GET", head h: [String: String] = [:], body d: Data? = nil, into f: FileHandle? = nil, last: Bool = false, part g: ((Int) -> Void)? = nil) async throws -> Answer {
        var path = "/"; if let c = URLComponents(url: u, resolvingAgainstBaseURL: false) { if !c.percentEncodedPath.isEmpty { path = c.percentEncodedPath }; if let q = c.percentEncodedQuery { path += "?" + q } }
        var t = "\(method) \(path) HTTP/1.1\r\nHost: \(host)\r\nConnection: \(last ? "close" : "keep-alive")\r\nAccept: */*\r\nAccept-Encoding: identity\r\n"; for (k, v) in h { t += "\(k): \(v)\r\n" }
        if let d { t += "Content-Length: \(d.count)\r\n" }
        let all = Data((t + "\r\n").utf8) + (d ?? Data())
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in q.async { self.go(all, f, g) { c.resume(with: $0) } } }
        } onCancel: { q.async { self.stop(.failure(CancellationError())) } }
    }
    private func go(_ a: Data, _ f: FileHandle?, _ g: ((Int) -> Void)?, _ e: @escaping (Result<Answer, Error>) -> Void) {
        if dead { e(.failure(Cut.broke("the line broke"))); return }
        ask = a; into = f; part = g; end = e; got = Data(); head = [:]; code = 0; want = -1; chunked = false; headed = false; body = Data(); count = 0; over = false; beat = .now(); asked += 1; watch(asked)
        if open { say(); return }
        line.stateUpdateHandler = { [weak self] s in
            guard let self else { return }
            switch s {
            case .ready: self.open = true; self.say()
            case .waiting(let e): if case .posix(let c) = e, [.ENETDOWN, .ENETUNREACH, .EHOSTUNREACH, .EADDRNOTAVAIL].contains(c) { self.stop(.failure(Cut.noRoad)) } else if case .dns = e { self.stop(.failure(Cut.noRoad)) } else { self.stop(.failure(Cut.broke("\(e)"))) }
            case .failed(let e): self.stop(.failure(Cut.broke("\(e)")))
            default: break
            }
        }
        line.start(queue: q)
    }
    private func say() { beat = .now(); line.send(content: ask, completion: .contentProcessed { [weak self] e in if let e { self?.stop(.failure(Cut.broke("\(e)"))) } }); read() }
    /// A line that says nothing for a while is dead, whatever it claims; a new one is quicker than waiting for it.
    private func watch(_ n: Int) { q.asyncAfter(deadline: .now() + 0.5) { [weak self] in guard let self, !self.over, self.asked == n else { return }; if self.beat + (self.headed ? 6 : 4) < .now() { self.stop(.failure(Cut.slow)) } else { self.watch(n) } } }
    private func stop(_ r: Result<Answer, Error>) {
        if case .failure = r { dead = true; line.stateUpdateHandler = nil; line.cancel() }
        guard !over else { return }; over = true; let e = end; end = nil; into = nil; part = nil; e?(r)
    }
    private func read() {
        line.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] d, _, done, e in
            guard let self, !self.over else { return }
            self.beat = .now()
            if let d, !d.isEmpty { do { try self.take(d) } catch { self.stop(.failure(error)); return } }
            if done { self.dead = true }
            if self.over { return }
            if done || e != nil {
                if self.headed, self.want < 0, !self.chunked { self.finish() } else { self.stop(.failure(e.map { Cut.broke("\($0)") } ?? Cut.broke("the line broke"))) }
                return
            }
            self.read()
        }
    }
    private func finish() { if head["connection"]?.lowercased() == "close" { dead = true }; stop(.success(Answer(code: code, head: head, body: body))) }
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
