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
        return URL(string: side > 600 && art.contains("ytimg.com") ? "https://i.ytimg.com/vi/\(id)/maxresdefault.jpg" : art.hasPrefix("//") ? "https:" + art : art)
    }
    var file: String {
        let s = (artist.isEmpty ? name : "\(artist) - \(name)").components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|\n\r\t")).joined(separator: " ")
        let c = String(s.prefix(110)).trimmingCharacters(in: CharacterSet(charactersIn: " .")); return c.isEmpty ? id : c
    }
}
struct Link { let url: String, size: Int, rate: Int, till: Double, agent: String, road: Road, from: Double, face: Int; var good: Bool { till > Date().timeIntervalSince1970 + 60 } }

enum Tube {
    enum Trouble: LocalizedError {
        case refused(String), nothing, web(Int), shut(String)
        var errorDescription: String? { switch self { case .refused(let s): return s.contains("bot") ? "YouTube said no for now" : s.contains("unavailable") || s.contains("not available") ? "Not on YouTube" : s; case .nothing: return "YouTube has no sound for it"; case .web(let n): return "YouTube answered \(n)"; case .shut(let s): return "YouTube refused it (\(s))" } }
    }
    private static let mac = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"
    private struct Face { var name = "VISIONOS", number = "101"; let version: String, agent: String, more: [String: String] }
    private static let faces = [
        Face(version: "1.02", agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15", more: ["osName": "visionOS", "osVersion": "26.5.23O471", "deviceMake": "Apple", "deviceModel": "RealityDevice17,1"]),
        Face(version: "0.1", agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", more: ["osName": "VISION_OS", "osVersion": "1.3", "deviceMake": "Apple", "deviceModel": "RealityDevice14,1", "platform": "MOBILE"]),
        Face(name: "IOS_PRODUCER", number: "92", version: "0.147.945", agent: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)", more: ["osName": "iPhone", "osVersion": "18.3.2.22D82", "deviceMake": "Apple", "deviceModel": "iPhone16,2"]),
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
    static func visitor(fresh: Bool = false, _ way: Road = .any) async throws -> String {
        if !fresh, guest.count > 20 { return guest }
        let a = try await Wire.send(URL(string: "https://www.youtube.com/sw.js_data")!, way, head: ["User-Agent": mac, "Accept-Language": "en-US,en;q=0.9"]), t = String(decoding: a.body, as: UTF8.self)
        guard let i = t.firstIndex(of: "["), let j = try? JSONSerialization.jsonObject(with: Data(t[i...].utf8)), let v = at(j, 0, 2, 0, 0, 13) as? String, v.count > 20 else { throw Trouble.refused("YouTube gave no visitor number") }
        guest = v; UserDefaults.standard.set(v, forKey: "guest"); return v
    }

    // MARK: finding

    /// Everything YouTube has for these words: songs, mixes, podcasts, talks. Songs come first only when they are what was asked for.
    static func search(_ q: String) async throws -> [Song] {
        async let a = songs(q), b = videos(q)
        var all: Error?, m: [Song] = [], v: [Song] = []
        do { m = try await a } catch { all = error }; do { v = try await b } catch { if m.isEmpty { throw all ?? error } }
        let words = plainly(q).split(separator: " ")
        // every word of the search is in its name, artist or album
        let hits = m.filter { let t = plainly("\($0.name) \($0.artist) \($0.album)"); return words.allSatisfy { t.contains($0) } }
        var out: [Song] = []; for s in hits.prefix(6) + v + m where !out.contains(where: { $0.id == s.id }) { out.append(s) }
        return out
    }
    private static func plainly(_ s: String) -> String { String(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).map { $0.isLetter || $0.isNumber ? $0 : " " }) }

    private static func videos(_ q: String) async throws -> [Song] {
        let v = try? await visitor(), head = ["User-Agent": mac, "Origin": "https://www.youtube.com", "Accept-Language": "en-US,en;q=0.9"].merging(v.map { ["X-Goog-Visitor-Id": $0] } ?? [:]) { a, _ in a }
        // only videos: no channels, no playlists
        let body: [String: Any] = ["context": ["client": ["clientName": "WEB", "clientVersion": "2.20260708.00.00", "hl": "en", "gl": "US"]], "query": q, "params": "EgIQAQ=="]
        let j = try await sure { try await ask(line, "https://www.youtube.com/youtubei/v1/search?prettyPrint=false", head, body) }
        var a: [Song] = []; walk(at(j, "contents") ?? j, ["videoRenderer", "lockupViewModel"]) { if let s = video($0), !a.contains(where: { $0.id == s.id }) { a.append(s) } }
        return a
    }
    /// Something live has no length and no end, so it can't be downloaded and isn't shown.
    private static func video(_ r: Any) -> Song? {
        func words(_ k: String) -> String { (at(r, k, "simpleText") as? String) ?? (at(r, k, "runs") as? [Any] ?? []).compactMap { at($0, "text") as? String }.joined() }
        if let id = at(r, "videoId") as? String, id.count == 11 {
            let n = seconds(words("lengthText")); guard n > 0 else { return nil }
            let by = words("ownerText"), pic = (at(r, "thumbnail", "thumbnails") as? [Any])?.last.flatMap { at($0, "url") as? String } ?? ""
            return Song(id: id, name: words("title"), artist: by.isEmpty ? words("longBylineText") : by, secs: n, art: pic)
        }
        // the newer shape YouTube is moving to
        guard let id = at(r, "contentId") as? String, id.count == 11, let name = at(r, "metadata", "lockupMetadataViewModel", "title", "content") as? String else { return nil }
        var n = 0; look(at(r, "contentImage") ?? 0) { if n == 0 { n = seconds($0) } }; guard n > 0 else { return nil }
        let by = at(r, "metadata", "lockupMetadataViewModel", "metadata", "contentMetadataViewModel", "metadataRows", 0, "metadataParts", 0, "text", "content") as? String ?? ""
        return Song(id: id, name: name, artist: by, secs: n, art: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
    }
    private static func look(_ o: Any, _ f: (String) -> Void) { if let s = o as? String { f(s) } else if let d = o as? [String: Any] { d.values.forEach { look($0, f) } } else if let l = o as? [Any] { l.forEach { look($0, f) } } }
    /// "3:22" or "1:02:33"; anything else is no length.
    private static func seconds(_ s: String) -> Int { s.range(of: "^\\d+(:\\d\\d)+$", options: .regularExpression) == nil ? 0 : s.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) } }

    private static func songs(_ q: String) async throws -> [Song] {
        let v = try? await visitor()
        let head = ["User-Agent": mac, "Origin": "https://music.youtube.com", "Accept-Language": "en-US,en;q=0.9"].merging(v.map { ["X-Goog-Visitor-Id": $0] } ?? [:]) { a, _ in a }
        let day = DateFormatter(); day.locale = Locale(identifier: "en_US_POSIX"); day.dateFormat = "yyyyMMdd"
        let j = try await sure { try await ask(line, "https://music.youtube.com/youtubei/v1/search?prettyPrint=false", head, ["context": ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.\(day.string(from: Date().addingTimeInterval(-3 * 86400))).01.00", "hl": "en", "gl": "US"]], "query": q, "params": "EgWKAQIIAWoMEA4QChADEAQQCRAF"]) }
        var a: [Song] = []; walk(j, ["musicResponsiveListItemRenderer"]) { if let s = song($0), !a.contains(where: { $0.id == s.id }) { a.append(s) } }
        return a
    }
    /// A pasted link's song, with its album and square cover if YouTube Music has the very same one.
    static func known(_ id: String) async throws -> Song {
        await better(try await link(id).1)
    }
    /// The same song as YouTube Music knows it, if it does.
    static func better(_ s: Song) async -> Song { (try? await songs("\(s.artist) \(s.name)"))?.first { $0.id == s.id } ?? s }
    /// Every row of the answer, wherever YouTube has put it this month.
    private static func walk(_ o: Any, _ names: [String], _ f: (Any) -> Void) {
        if let d = o as? [String: Any] { if let n = names.first(where: { d[$0] != nil }) { f(d[n]!) } else { for k in d.keys.sorted() { walk(d[k]!, names, f) } } } else if let l = o as? [Any] { for x in l { walk(x, names, f) } }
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

    // MARK: the song itself

    /// The way that brought the last song; the next one takes it first.
    private static var liked: Road? { get { UserDefaults.standard.string(forKey: "road").flatMap(Road.init) } set { UserDefaults.standard.set(newValue?.rawValue, forKey: "road") } }
    /// The old kind of address first: YouTube is far kinder to it.
    private static var roads: [Road] { let a: [Road] = [.four, .six]; return liked.map { l in [l] + a.filter { $0 != l } } ?? a }
    private static var kept: [String: Link] = [:], lock = NSLock()
    private static func keep(_ id: String, _ l: Link?) { lock.lock(); kept[id] = l; lock.unlock() }
    static func ready(_ id: String) -> Link? { lock.lock(); defer { lock.unlock() }; return kept[id].flatMap { $0.good ? $0 : nil } }
    static func forget(_ id: String) { keep(id, nil) }
    #if DEMO
    static var trouble: [String] = [], largest: Link?, force: Int?
    /// The same link under another number: many songs for the tests, though YouTube gives test machines only one.
    static func pretend(_ id: String, _ l: Link) { keep(id, l) }
    #endif

    /// What YouTube knows about a song, and its link, by whichever way answers.
    static func link(_ id: String, quick: Bool = false) async throws -> (Link, Song) {
        var said: Error = Trouble.nothing
        for (n, _) in faces.enumerated() {
            for w in roads {
                do { return try await again { try await one(id, n, w, fresh: false) } } catch is CancellationError { throw CancellationError() } catch let e as Trouble { said = e; if case .refused(let r) = e, !r.contains("bot") { break } } catch { if !(said is Trouble) || (said as? Trouble).map({ if case .nothing = $0 { return true }; return false }) == true { said = error } }
            }
            if quick { break }
        }
        throw said
    }
    struct Got { var size = 0, link = 0.0, load = 0.0, road = Road.any }

    /// The whole song into a file. Link and song always go the same way; if YouTube still says no, the other way, then another face.
    static func fetch(_ id: String, to file: URL, size: @escaping (Int) -> Void = { _ in }, part: @escaping (Double) -> Void) async throws -> Got {
        var got = Got(), notes: [String] = [], tried = Set<String>(), last: Error = Trouble.nothing; let t0 = Date()
        func take(_ l: Link) async throws -> Bool {
            tried.insert("\(l.face)\(l.road)"); got.link = Date().timeIntervalSince(t0)
            // a song with an advert before it is given out only when the advert could be over
            let wait = l.from - Date().timeIntervalSince1970; if wait > 0 { try await Task.sleep(nanoseconds: UInt64(min(wait, 40) * 1e9)) }
            size(l.size); let t = Date(), code = try await load(l, file, part)
            if code == 200 || code == 206 { got.load = Date().timeIntervalSince(t); got.size = l.size; got.road = l.road; liked = l.road; return true }
            notes.append("\(l.road == .four ? "4" : l.road == .six ? "6" : "-")\("ABC".map(String.init)[l.face]) \(code)"); keep(id, nil); return false
        }
        if let l = ready(id) { do { if try await take(l) { return got } } catch is CancellationError { throw CancellationError() } catch { last = error } }
        for round in 0 ..< 2 {
            for n in faces.indices {
                for w in roads where round > 0 || !tried.contains("\(n)\(w)") {
                    do { let l = try await again({ try await one(id, n, w, fresh: round > 0 && n == 0) }).0; if try await take(l) { return got } }
                    catch is CancellationError { throw CancellationError() }
                    catch let e as Trouble { last = e; if case .refused(let s) = e { notes.append("\(w == .four ? "4" : "6")\("ABC".map(String.init)[n]) \(s.contains("bot") ? "bot" : "no")"); if !s.contains("bot") { break } } }
                    catch { last = error; notes.append("\(w == .four ? "4" : "6")\("ABC".map(String.init)[n]) \((error as? Wire.Cut).map { if case .noRoad = $0 { return "-" }; return "cut" } ?? "?")") }
                }
            }
            if round == 0 { try await Task.sleep(nanoseconds: 1_500_000_000) }
        }
        #if DEMO
        trouble.append("\(id): " + notes.joined(separator: ", "))
        #endif
        if notes.contains(where: { $0.last?.isNumber == true }) { throw Trouble.shut(notes.prefix(6).joined(separator: ", ")) }
        throw last
    }
    /// The song in pieces, several at a time. Asked for more than some eleven megabytes at once, YouTube slows down to a trickle, so no piece
    /// is larger than four. What has come is written down: broken off, or closed, a long one goes on where it was.
    private static func load(_ l: Link, _ file: URL, _ part: @escaping (Double) -> Void) async throws -> Int {
        let fm = FileManager.default, map = file.appendingPathExtension("map"), others = busy
        // alone, a song comes over many lines at once; among others over one, for opening lines takes longer than they save
        var lanes = l.size > 12 << 20 ? (others == 0 ? 6 : 3) : others == 0 ? 4 : others == 1 ? 2 : 1
        #if DEMO
        if let f = force { lanes = f }
        #endif
        let old = (try? JSONDecoder().decode(Map.self, from: Data(contentsOf: map))).flatMap { $0.size == l.size && fm.fileExists(atPath: file.path) ? $0 : nil }
        let piece = old?.piece ?? min(max((l.size + lanes - 1) / lanes, 384 << 10), 4 << 20), n = (l.size + piece - 1) / piece
        if old == nil { fm.createFile(atPath: file.path, contents: nil); try? fm.removeItem(at: map) }
        if let free = (try? file.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage, free > 0, free < Int64(l.size) + 60 << 20 { throw Trouble.refused("Not enough room on the phone") }
        let sheet = Sheet(Map(size: l.size, piece: piece, done: old?.done ?? []), n, l.size > 12 << 20 ? map : nil, part)
        shift(1); defer { shift(-1) }
        try await withThrowingTaskGroup(of: Void.self) { g in
            for _ in 0 ..< min(lanes, n) {
                g.addTask {
                    let h = try FileHandle(forWritingTo: file); defer { try? h.close() }
                    var u = URL(string: l.url)!, w = Wire(u.host ?? "", l.road), used = 0, breaks = 0; defer { w.hang() }
                    while let k = sheet.next() {
                        var have = 0; let from = k * piece, size = min(piece, l.size - from)
                        while have < size {
                            try Task.checkCancellation(); let was = have
                            do {
                                try h.seek(toOffset: UInt64(from + have)); used += 1
                                let a = try await w.send(u, head: ["User-Agent": l.agent, "Range": "bytes=\(from + have)-\(from + size - 1)"], into: h) { sheet.came(k, was + $0) }
                                if [301, 302, 303, 307, 308].contains(a.code), let t = a.head["location"], let v = URL(string: t, relativeTo: u)?.absoluteURL, v.scheme == "https", breaks < 6 { breaks += 1; u = v; w.hang(); w = Wire(u.host ?? "", l.road); continue }
                                if a.code != 206 && a.code != 200 { sheet.no(a.code); return }
                                have = Int(try h.offset()) - from; if have < size { throw Wire.Cut.broke("the line broke") }
                            } catch is CancellationError { throw CancellationError() } catch {
                                // go on where it broke, on a new line
                                #if DEMO
                                Tube.trouble.append("piece \(k) of \(n), at \(have) of \(size): \(error.localizedDescription)")
                                #endif
                                have = max(was, min(Int((try? h.offset()) ?? 0) - from, size)); if have > was { breaks = 0 }; breaks += 1; if breaks > 5 { throw error }
                                w.hang(); w = Wire(u.host ?? "", l.road); try await Task.sleep(nanoseconds: UInt64(breaks) * 300_000_000)
                            }
                        }
                        breaks = 0; sheet.finished(k)
                    }
                }
            }
            try await g.waitForAll()
        }
        if sheet.code == 0 { try? fm.removeItem(at: map); return 206 }
        return sheet.code
    }
    private static let few = NSLock(); private static var loads = 0
    private static var busy: Int { few.lock(); defer { few.unlock() }; return loads }
    private static func shift(_ n: Int) { few.lock(); loads += n; few.unlock() }
    private struct Map: Codable { let size: Int, piece: Int; var done: Set<Int> }
    /// Which pieces are there, which is next, and how much that is in all.
    private final class Sheet {
        private let lock = NSLock(), all: Int, file: URL?, part: (Double) -> Void; private var map: Map, given = 0, on: [Int: Int] = [:], said = 0.0; private(set) var code = 0
        init(_ m: Map, _ n: Int, _ f: URL?, _ p: @escaping (Double) -> Void) { map = m; all = n; file = f; part = p }
        private func size(_ k: Int) -> Int { min(map.piece, map.size - k * map.piece) }
        func next() -> Int? { lock.lock(); defer { lock.unlock() }; if code != 0 { return nil }; while given < all, map.done.contains(given) { given += 1 }; if given >= all { return nil }; given += 1; return given - 1 }
        func no(_ c: Int) { lock.lock(); code = c; lock.unlock() }
        func came(_ k: Int, _ n: Int) {
            lock.lock(); on[k] = n; let p = Double(map.done.reduce(0) { $0 + size($1) } + on.values.reduce(0, +)) / Double(map.size), tell = p - said > 0.004 || p >= 1; if tell { said = p }; lock.unlock(); if tell { part(p) }
        }
        func finished(_ k: Int) { lock.lock(); on[k] = nil; map.done.insert(k); if let file { try? JSONEncoder().encode(map).write(to: file) }; lock.unlock() }
    }
    private static func one(_ id: String, _ n: Int, _ w: Road, fresh: Bool) async throws -> (Link, Song) {
        let f = faces[n], v = try await visitor(fresh: fresh, w)
        var c: [String: Any] = ["clientName": f.name, "clientVersion": f.version, "hl": "en", "gl": "US", "visitorData": v]; for (k, x) in f.more { c[k] = x }
        let b = try JSONSerialization.data(withJSONObject: ["context": ["client": c], "videoId": id, "contentCheckOk": true, "racyCheckOk": true, "playbackContext": ["contentPlaybackContext": [String: String]()]] as [String: Any])
        let a = try await Wire.send(URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!, w, method: "POST", head: ["Content-Type": "application/json", "User-Agent": f.agent, "X-YouTube-Client-Name": f.number, "X-YouTube-Client-Version": f.version, "X-Goog-Visitor-Id": v, "Origin": "https://www.youtube.com", "Accept-Language": "en-US,en;q=0.9"], body: b)
        guard a.code == 200 else { throw Trouble.web(a.code) }
        let j = try JSONSerialization.jsonObject(with: a.body)
        guard at(j, "playabilityStatus", "status") as? String == "OK" else { throw Trouble.refused(at(j, "playabilityStatus", "reason") as? String ?? "YouTube said no") }
        guard at(j, "videoDetails", "videoId") as? String == id else { throw Trouble.web(0) }
        let all = (at(j, "streamingData", "adaptiveFormats") as? [Any] ?? []).filter { (at($0, "mimeType") as? String ?? "").hasPrefix("audio/mp4") && at($0, "url") is String && at($0, "isDrc") as? Bool != true && (at($0, "audioTrack") == nil || at($0, "audioTrack", "audioIsDefault") as? Bool == true) }
        guard let b = all.max(by: { rate($0) < rate($1) }), let u = at(b, "url") as? String, let size = Int(at(b, "contentLength") as? String ?? "") else { throw Trouble.nothing }
        let q = URLComponents(string: u)?.queryItems, now = Date().timeIntervalSince1970, till = q?.first { $0.name == "expire" }?.value.flatMap(Double.init) ?? now + 3600
        #if DEMO
        // the pictures of the only video test machines get are large enough to stand in for an hour of sound
        if let v = (at(j, "streamingData", "adaptiveFormats") as? [Any] ?? []).filter({ (at($0, "mimeType") as? String ?? "").hasPrefix("video/mp4") && (Int(at($0, "contentLength") as? String ?? "") ?? 0) > 26 << 20 }).min(by: { Int(at($0, "contentLength") as! String)! < Int(at($1, "contentLength") as! String)! }), let vu = at(v, "url") as? String { largest = Link(url: vu, size: Int(at(v, "contentLength") as! String)!, rate: 0, till: now + 3600, agent: f.agent, road: w, from: now, face: n) }
        #endif
        // the link itself says which address it was made for
        let ip = q?.first { $0.name == "ip" }?.value ?? "", road: Road = ip.contains(":") ? .six : ip.contains(".") ? .four : w
        let l = Link(url: u, size: size, rate: rate(b), till: till, agent: f.agent, road: road, from: now + adverts(j), face: n); keep(id, l)
        return (l, plain(j, id))
    }
    /// How long the adverts before a song last, or until they could be skipped.
    private static func adverts(_ j: Any) -> Double {
        func long(_ r: Any?) -> Double {
            guard let r = r else { return 0 }
            if let s = at(r, "skipOffsetMilliseconds") { return (s as? Double ?? Double("\(s)") ?? 0) / 1000 }
            return (at(r, "playerVars") as? String).flatMap { URLComponents(string: "?" + $0)?.queryItems?.first { $0.name == "length_seconds" }?.value }.flatMap(Double.init) ?? 0
        }
        var t = 0.0
        for a in at(j, "adPlacements") as? [Any] ?? [] where at(a, "adPlacementRenderer", "config", "adPlacementConfig", "kind") as? String == "AD_PLACEMENT_KIND_START" { t += long(at(a, "adPlacementRenderer", "renderer", "instreamVideoAdRenderer")) }
        for a in at(j, "adSlots") as? [Any] ?? [] where at(a, "adSlotRenderer", "adSlotMetadata", "triggerEvent") as? String == "SLOT_TRIGGER_EVENT_BEFORE_CONTENT" {
            let c = at(a, "adSlotRenderer", "fulfillmentContent", "fulfilledLayout", "playerBytesAdLayoutRenderer", "renderingContent"); t += long(at(c, "instreamVideoAdRenderer"))
            for x in at(c, "playerBytesSequentialLayoutRenderer", "sequentialLayouts") as? [Any] ?? [] { t += long(at(x, "playerBytesAdLayoutRenderer", "renderingContent", "instreamVideoAdRenderer")) }
        }
        return t
    }
    private static func again<T>(_ f: () async throws -> T) async throws -> T {
        do { return try await f() } catch let e as Wire.Cut {
            #if DEMO
            trouble.append("asked again: \(e.localizedDescription)")
            #endif
            if case .noRoad = e { throw e }; return try await f()
        }
    }
    /// A line that breaks is no answer: twice more, a little later. Without internet there is nothing to try.
    static func sure<T>(_ f: () async throws -> T) async throws -> T {
        for wait in [0.25, 0.8] {
            do { return try await f() } catch let e as URLError { if [.notConnectedToInternet, .cancelled, .dataNotAllowed].contains(e.code) { throw e } }
            try await Task.sleep(nanoseconds: UInt64(wait * 1e9))
        }
        return try await f()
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
