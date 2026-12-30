// Diver. Everything it says to YouTube: find a song by name, and get the one link its sound lies behind.
//
// No page is loaded and none of YouTube's own program is run. A song's link is one small question, asked the way Apple's headset asks it,
// because the answer to that one is ready to use.
import Foundation

struct Song: Codable, Equatable {
    var id: String, name: String, artist = "", album = "", secs = 0, art = ""
    /// The cover in any size; YouTube cuts it on demand.
    func cover(_ side: Int) -> URL? {
        if let r = art.range(of: "=w\\d+-h\\d+.*$", options: .regularExpression) { return URL(string: art.replacingCharacters(in: r, with: "=w\(side)-h\(side)-l90-rj")) }
        return URL(string: art)
    }
    var file: String {
        let s = (artist.isEmpty ? name : "\(artist) - \(name)").components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|\n\r\t")).joined(separator: " ")
        let c = String(s.prefix(110)).trimmingCharacters(in: CharacterSet(charactersIn: " .")); return c.isEmpty ? id : c
    }
}
struct Link: Codable { let url: String, size: Int, rate: Int, till: Double, agent: String; var good: Bool { till > Date().timeIntervalSince1970 + 60 } }

enum Tube {
    enum Trouble: LocalizedError {
        case refused(String), nothing, web(Int)
        var errorDescription: String? { switch self { case .refused(let s): return s; case .nothing: return "YouTube gave no sound for this one"; case .web(let n): return "YouTube answered \(n)" } }
    }
    private static let mac = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"
    private struct Face { let version: String, agent: String, more: [String: String] }
    private static let faces = [
        Face(version: "1.02", agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15", more: ["osName": "visionOS", "osVersion": "26.5.23O471", "deviceMake": "Apple", "deviceModel": "RealityDevice17,1"]),
        Face(version: "0.1", agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", more: ["osName": "VISION_OS", "osVersion": "1.3", "deviceMake": "Apple", "deviceModel": "RealityDevice14,1", "platform": "MOBILE"]),
    ]
    /// Search and covers: one line to YouTube that stays open, so the second question goes faster than the first.
    static let line: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 15; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never; return URLSession(configuration: c) }()

    // MARK: asking

    private static func ask(_ s: URLSession, _ url: String, _ head: [String: String], _ body: [String: Any]) async throws -> Any {
        var r = URLRequest(url: URL(string: url)!); r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: body)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type"); for (k, v) in head { r.setValue(v, forHTTPHeaderField: k) }
        let (d, a) = try await s.data(for: r)
        if let h = a as? HTTPURLResponse, h.statusCode != 200 { throw Trouble.web(h.statusCode) }
        return try JSONSerialization.jsonObject(with: d)
    }
    /// The number YouTube knows a visitor by. Asked for once and kept; without it, it takes everyone for a robot.
    private static var guest = UserDefaults.standard.string(forKey: "guest") ?? ""
    static func visitor(fresh: Bool = false) async throws -> String {
        if !fresh, guest.count > 20 { return guest }
        var r = URLRequest(url: URL(string: "https://www.youtube.com/sw.js_data")!); r.setValue(mac, forHTTPHeaderField: "User-Agent"); r.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let (d, _) = try await line.data(for: r), t = String(decoding: d, as: UTF8.self)
        guard let i = t.firstIndex(of: "["), let j = try? JSONSerialization.jsonObject(with: Data(t[i...].utf8)), let v = at(j, 0, 2, 0, 0, 13) as? String, v.count > 20 else { throw Trouble.refused("YouTube gave no visitor number") }
        guest = v; UserDefaults.standard.set(v, forKey: "guest"); return v
    }

    // MARK: finding

    static func search(_ q: String) async throws -> [Song] {
        let v = try? await visitor()
        var head = ["User-Agent": mac, "Origin": "https://music.youtube.com", "Accept-Language": "en-US,en;q=0.9"]; if let v { head["X-Goog-Visitor-Id"] = v }
        let day = DateFormatter(); day.locale = Locale(identifier: "en_US_POSIX"); day.dateFormat = "yyyyMMdd"
        let j = try await ask(line, "https://music.youtube.com/youtubei/v1/search?prettyPrint=false", head, ["context": ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.\(day.string(from: Date().addingTimeInterval(-3 * 86400))).01.00", "hl": "en", "gl": "US"]], "query": q, "params": "EgWKAQIIAWoMEA4QChADEAQQCRAF"])
        var a: [Song] = []; walk(j) { if let s = song($0), !a.contains(where: { $0.id == s.id }) { a.append(s) } }
        return a
    }
    /// Every row of the answer, wherever YouTube has put it this month.
    private static func walk(_ o: Any, _ f: (Any) -> Void) {
        if let d = o as? [String: Any] { if let r = d["musicResponsiveListItemRenderer"] { f(r) } else { for k in d.keys.sorted() { walk(d[k]!, f) } } } else if let l = o as? [Any] { for x in l { walk(x, f) } }
    }
    private static func song(_ r: Any) -> Song? {
        func words(_ n: Int) -> [String] { (at(r, "flexColumns", n, "musicResponsiveListItemFlexColumnRenderer", "text", "runs") as? [Any] ?? []).compactMap { at($0, "text") as? String } }
        guard let id = (at(r, "playlistItemData", "videoId") ?? at(r, "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs", 0, "navigationEndpoint", "watchEndpoint", "videoId")) as? String, id.count == 11, !words(0).isEmpty else { return nil }
        var s = Song(id: id, name: words(0).joined())
        // "The Weeknd • Blinding Lights • 3:22"
        var p = words(1).joined().components(separatedBy: " • ").filter { !$0.isEmpty }
        if let l = p.last, l.range(of: "^\\d+(:\\d\\d)+$", options: .regularExpression) != nil { s.secs = l.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }; p.removeLast() }
        if p.first == "Song" { p.removeFirst() }
        s.artist = p.first ?? ""; if p.count > 1 { s.album = p[1] }
        s.art = (at(r, "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails") as? [Any])?.last.flatMap { at($0, "url") as? String } ?? ""
        return s
    }
    /// A pasted link: the song it leads to.
    static func number(_ text: String) -> String? {
        guard text.contains("youtu"), let r = text.range(of: "(?<=v=|youtu\\.be/|shorts/|embed/|live/)[A-Za-z0-9_-]{11}", options: .regularExpression) else { return nil }
        return String(text[r])
    }

    // MARK: the link

    private static var kept: [String: Link] = [:], lock = NSLock()
    private static func keep(_ id: String, _ l: Link?) { lock.lock(); kept[id] = l; lock.unlock() }
    private static func have(_ id: String) -> Link? { lock.lock(); defer { lock.unlock() }; return kept[id].flatMap { $0.good ? $0 : nil } }
    static func forget(_ id: String) { keep(id, nil) }

    /// The sound of a song at its best: AAC, which the iPhone plays as it is.
    static func link(_ id: String) async throws -> (Link, Song) {
        var said: Error = Trouble.nothing
        for round in 0 ..< 2 {
            let v = try await visitor(fresh: round > 0)
            for f in faces {
                do { return try await one(id, f, v) } catch let e as Trouble { said = e }
            }
        }
        throw said
    }
    static func ready(_ id: String) -> Link? { have(id) }
    private static func one(_ id: String, _ f: Face, _ v: String) async throws -> (Link, Song) {
        // YouTube turns this question away on a line that was used before, so each one gets a new line
        let s = URLSession(configuration: { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 12; c.httpShouldSetCookies = false; return c }()); defer { s.finishTasksAndInvalidate() }
        var c: [String: Any] = ["clientName": "VISIONOS", "clientVersion": f.version, "hl": "en", "gl": "US", "visitorData": v]; for (k, x) in f.more { c[k] = x }
        let j = try await ask(s, "https://www.youtube.com/youtubei/v1/player?prettyPrint=false", ["User-Agent": f.agent, "X-YouTube-Client-Name": "101", "X-YouTube-Client-Version": f.version, "X-Goog-Visitor-Id": v, "Origin": "https://www.youtube.com", "Accept-Language": "en-US,en;q=0.9"],
                                ["context": ["client": c], "videoId": id, "contentCheckOk": true, "racyCheckOk": true, "playbackContext": ["contentPlaybackContext": [String: String]()]])
        guard at(j, "playabilityStatus", "status") as? String == "OK" else { throw Trouble.refused(at(j, "playabilityStatus", "reason") as? String ?? "YouTube said no") }
        guard at(j, "videoDetails", "videoId") as? String == id else { throw Trouble.refused("YouTube sent another song") }
        let all = (at(j, "streamingData", "adaptiveFormats") as? [Any] ?? []).filter { (at($0, "mimeType") as? String ?? "").hasPrefix("audio/mp4") && at($0, "url") is String && at($0, "isDrc") as? Bool != true && (at($0, "audioTrack") == nil || at($0, "audioTrack", "audioIsDefault") as? Bool == true) }
        guard let b = all.max(by: { rate($0) < rate($1) }), let u = at(b, "url") as? String, let n = Int(at(b, "contentLength") as? String ?? "") else { throw Trouble.nothing }
        let till = URLComponents(string: u)?.queryItems?.first { $0.name == "expire" }?.value.flatMap(Double.init) ?? Date().timeIntervalSince1970 + 3600
        let l = Link(url: u, size: n, rate: rate(b), till: till, agent: f.agent); keep(id, l)
        return (l, plain(j, id))
    }
    private static func rate(_ f: Any) -> Int { at(f, "averageBitrate") as? Int ?? at(f, "bitrate") as? Int ?? 0 }
    /// What YouTube itself knows about a video, for a pasted link: "Artist - Song (Official Video)" by "ArtistVEVO".
    private static func plain(_ j: Any, _ id: String) -> Song {
        var s = Song(id: id, name: at(j, "videoDetails", "title") as? String ?? id, artist: at(j, "videoDetails", "author") as? String ?? "", secs: Int(at(j, "videoDetails", "lengthSeconds") as? String ?? "") ?? 0)
        s.artist = s.artist.replacingOccurrences(of: " - Topic", with: "").replacingOccurrences(of: "VEVO", with: "")
        s.name = s.name.replacingOccurrences(of: "\\s*[\\(\\[][^\\)\\]]*(official|video|audio|lyric|visuali|remaster|4k|hd)[^\\)\\]]*[\\)\\]]", with: "", options: [.regularExpression, .caseInsensitive])
        if let r = s.name.range(of: " - ") { s.artist = String(s.name[..<r.lowerBound]); s.name = String(s.name[r.upperBound...]) }
        s.art = (at(j, "videoDetails", "thumbnail", "thumbnails") as? [Any])?.last.flatMap { at($0, "url") as? String } ?? ""
        return s
    }

    /// Down into an answer, by name or by number; nothing if the way isn't there.
    static func at(_ o: Any?, _ way: Any...) -> Any? {
        var o = o
        for w in way { if let k = w as? String { o = (o as? [String: Any])?[k] } else if let n = w as? Int { let l = o as? [Any]; o = l.flatMap { $0.indices.contains(n) ? $0[n] : nil } } }
        return o
    }
}
