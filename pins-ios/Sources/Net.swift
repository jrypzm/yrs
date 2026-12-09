// Reading Pinterest the way its own website does, and pictures fetched at the size they're shown,
// with only a few screens' worth kept. Signed in, it also reads your own home feed; your Pinterest
// login (the session cookie) stays in this app on your iPhone and is never saved or sent anywhere else.

import AVFoundation
import ImageIO
import UIKit
import WebKit

enum APIError: Error, CustomStringConvertible {
    case http(Int)
    case offline(String)
    case bad

    var description: String {
        switch self {
        case .http(404): return "Not found."
        case .http(429): return "Pinterest says too many requests. Wait a minute and pull down to try again."
        case .http(let c): return "Pinterest answered \(c). Pull down to try again."
        case .offline(let m): return m
        case .bad: return "Pinterest sent something unexpected. Pull down to try again."
        }
    }
}

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func s(_ k: String) -> String { self[k] as? String ?? "" }
    func i(_ k: String) -> Int { (self[k] as? NSNumber)?.intValue ?? 0 }
    func o(_ k: String) -> JSON { self[k] as? JSON ?? [:] }
    func a(_ k: String) -> [JSON] { self[k] as? [JSON] ?? [] }
}

enum Style {
    static let text = UIColor(white: 0.92, alpha: 1)
    static let dim = UIColor(white: 0.52, alpha: 1)
    static let faint = UIColor(white: 0.14, alpha: 1)
    static let card = UIColor(white: 0.10, alpha: 1)
    /// The one warm accent (Pinterest red), used only for primary actions.
    static let accent = UIColor(red: 0.90, green: 0.12, blue: 0.22, alpha: 1)
    static let link = UIColor(white: 0.92, alpha: 1)
}

/// What Safari on this iPhone calls itself.
let safariUA: String = {
    let v = UIDevice.current.systemVersion
    let major = v.split(separator: ".").first.map(String.init) ?? "15"
    return "Mozilla/5.0 (iPhone; CPU iPhone OS \(v.replacingOccurrences(of: ".", with: "_")) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(major).0 Mobile/15E148 Safari/604.1"
}()

/// A pin, from a search or a person's pins.
struct Pin {
    let j: JSON
    var id: String { j.s("id") }
    var title: String {
        let t = j.s("grid_title").isEmpty ? j.s("title") : j.s("grid_title")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var about: String { j.s("description").trimmingCharacters(in: .whitespacesAndNewlines) }
    var user: String { j.o("pinner").s("username") }
    var userName: String { j.o("pinner").s("full_name") }
    var board: String { j.o("board").s("name") }
    var link: URL? { URL(string: j.s("link")) }
    var page: URL? { URL(string: "https://www.pinterest.com/pin/\(id)/") }
    var color: UIColor {
        let h = j.s("dominant_color").replacingOccurrences(of: "#", with: "")
        guard h.count == 6, let v = Int(h, radix: 16) else { return UIColor(white: 0.12, alpha: 1) }
        // darkened, so it's a quiet placeholder while the picture loads
        return UIColor(red: CGFloat(v >> 16 & 255) / 600, green: CGFloat(v >> 8 & 255) / 600, blue: CGFloat(v & 255) / 600, alpha: 1)
    }

    /// One of Pinterest's sizes ("236x", "474x", "736x", "orig") from an images dict, with h/w.
    static func pick(_ imgs: JSON, _ size: String) -> (URL, CGFloat)? {
        for k in [size, "474x", "736x", "236x", "orig"] {
            let im = imgs.o(k)
            if let u = URL(string: im.s("url")), im.i("width") > 0 {
                return (u, CGFloat(im.i("height")) / CGFloat(im.i("width")))
            }
        }
        return nil
    }

    /// The pin's (cover) picture at the given size.
    func image(_ size: String) -> (URL, CGFloat)? { Pin.pick(j.o("images"), size) }

    /// A multi-photo "carousel" pin's slides (more than one means it's swipeable).
    var slides: [JSON] { j.o("carousel_data").a("carousel_slots") }
    var isGallery: Bool { slides.count > 1 }

    /// Every full-size picture to view: each carousel slide, or just the one cover.
    func allImages(_ size: String = "orig") -> [URL] {
        if isGallery {
            let urls = slides.compactMap { Pin.pick($0.o("images"), size)?.0 }
            if !urls.isEmpty { return urls }
        }
        return (image("736x")?.0 ?? gridImage("736x")?.0).map { [$0] } ?? []
    }

    /// Plays a video pin, and the video pages/blocks of an idea pin. HLS first, then MP4 variants.
    var video: URL? {
        if let u = Pin.pickVideo(j.o("videos").o("video_list")) { return u }
        for page in j.o("story_pin_data").a("pages") {
            if let u = Pin.pickVideo(page.o("video").o("video_list")) { return u }
            for block in page.a("blocks") { if let u = Pin.pickVideo(block.o("video").o("video_list")) { return u } }
        }
        return nil
    }

    /// The best directly-downloadable MP4 for saving to Photos — never the HLS playlist, never the
    /// cover. Pinterest caps video at 720p, so V_720P is the target; otherwise the widest .mp4.
    var videoFile: URL? {
        if let u = Pin.bestMP4(j.o("videos").o("video_list")) { return u }
        for page in j.o("story_pin_data").a("pages") {
            if let u = Pin.bestMP4(page.o("video").o("video_list")) { return u }
            for block in page.a("blocks") { if let u = Pin.bestMP4(block.o("video").o("video_list")) { return u } }
        }
        return nil
    }

    /// From a video_list: the clean 720p progressive MP4 (V_720P), else the widest .mp4 — and never an
    /// HLS (.m3u8) entry, which can't be saved to Photos as a plain file.
    private static func bestMP4(_ list: JSON) -> URL? {
        var cands: [(url: URL, width: Int, is720: Bool)] = []
        for (key, v) in list {
            guard let d = v as? JSON else { continue }
            let s = d.s("url"), k = key.uppercased()
            guard !s.isEmpty, !k.contains("HLS"), !s.hasSuffix(".m3u8"), s.contains(".mp4"), let u = URL(string: s) else { continue }
            cands.append((u, d.i("width"), k == "V_720P"))
        }
        if let p = cands.first(where: { $0.is720 }) { return p.url }
        return cands.max { $0.width < $1.width }?.url
    }

    /// The HLS (.m3u8) master playlist — used only when there's no direct MP4, to assemble one.
    var hlsURL: URL? {
        func hls(_ list: JSON) -> URL? {
            for k in ["V_HLSV4", "V_HLSV3_MOBILE", "V_HLSV3_WEB"] {
                let s = list.o(k).s("url")
                if !s.isEmpty, s.contains(".m3u8"), let u = URL(string: s) { return u }
            }
            for (_, v) in list { if let d = v as? JSON { let s = d.s("url"); if s.contains(".m3u8"), let u = URL(string: s) { return u } } }
            return nil
        }
        if let u = hls(j.o("videos").o("video_list")) { return u }
        for page in j.o("story_pin_data").a("pages") {
            if let u = hls(page.o("video").o("video_list")) { return u }
            for block in page.a("blocks") { if let u = hls(block.o("video").o("video_list")) { return u } }
        }
        return nil
    }

    /// Whether this is a video (for the ▶ badge in the grid), checked without building a URL.
    var isVideo: Bool {
        if !j.o("videos").o("video_list").isEmpty { return true }
        for page in j.o("story_pin_data").a("pages") {
            if !page.o("video").o("video_list").isEmpty { return true }
            for block in page.a("blocks") where !block.o("video").o("video_list").isEmpty { return true }
        }
        return false
    }

    private static func pickVideo(_ list: JSON) -> URL? {
        for k in ["V_HLSV4", "V_HLSV3_MOBILE", "V_HLSV3_WEB", "V_720P", "V_EXP7", "V_EXP6", "V_EXP5", "V_EXP4", "V_480P", "V_240P"] {
            let s = list.o(k).s("url")
            if !s.isEmpty, let u = URL(string: s) { return u }
        }
        for (_, v) in list { if let d = v as? JSON, !d.s("url").isEmpty, let u = URL(string: d.s("url")) { return u } }
        return nil
    }

    /// The grid/cover picture, falling back to an idea pin's first-page image when the pin carries no
    /// top-level images dict — so video and idea pins show a cover instead of being dropped or blank.
    func gridImage(_ size: String) -> (URL, CGFloat)? {
        if let r = image(size) { return r }
        if let page = j.o("story_pin_data").a("pages").first {
            if let r = Pin.pick(page.o("image").o("images"), size) { return r }
            if let r = Pin.pick(page.o("images"), size) { return r }
        }
        return nil
    }

    /// A promoted pin — i.e. an ad. Pinterest slips these into the feed shaped like ordinary pins
    /// (that Audi, that villa). Only ad objects carry these fields, so organic pins are never dropped.
    /// This is the full marker set from Pinterest's own current app model, covering every ad format
    /// (static, video, carousel, catalog, quiz, showcase, third-party, shopping spotlight). Deliberately
    /// NOT used: `has_been_promoted`, `has_been_boost_promoted`, `sponsorship` — ordinary pins carry
    /// those, so matching on them would wrongly hide real pins.
    var isAd: Bool {
        // Boolean flags that are true only on an ad.
        for k in ["is_promoted", "is_promoted_pin", "is_promoted_carousel_pin", "is_promoted_video",
                  "is_third_party_ad", "is_active_ad", "is_cpc_ad", "is_downstream_promotion",
                  "promoted_is_removable", "promoted_is_lead_ad", "promoted_is_catalog_carousel_ad",
                  "promoted_is_max_video", "promoted_is_quiz", "promoted_is_showcase"] {
            if (j[k] as? NSNumber)?.boolValue == true { return true }
        }
        // Identifiers / destination links that are non-empty only on an ad.
        for k in ["pin_promotion_id", "pin_promotion_id_reformatted", "campaign_id_reformatted",
                  "ad_destination_url", "ad_group_id", "promoted_android_deep_link"] {
            if let s = j[k] as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        }
        // An ad-payload object, or an attached promoter — present only on an ad.
        if let d = j["ad_data"] as? JSON, !d.isEmpty { return true }
        if let p = j["promoter"] as? JSON, !p.isEmpty { return true }
        // A shopping-spotlight story unit (a paid module, not an organic idea).
        if j.s("story_type") == "shopping_spotlight" { return true }
        return false
    }

    /// Picture URLs to try when saving, best quality first: Pinterest's listed "orig", the biggest
    /// listed size upgraded to the full-resolution /originals/ path, then that size itself.
    var saveCandidates: [URL] {
        let imgs = j.o("images")
        var urls: [String] = []
        if !imgs.o("orig").s("url").isEmpty { urls.append(imgs.o("orig").s("url")) }
        let sized = ["736x", "600x", "564x", "474x", "236x", "170x"].compactMap { k -> (String, Int)? in
            let im = imgs.o(k); let s = im.s("url"); return s.isEmpty ? nil : (s, im.i("width"))
        }.sorted { $0.1 > $1.1 }
        if let biggest = sized.first?.0 {
            if let orig = Pin.originalize(biggest) { urls.append(orig) }
            urls.append(biggest)
        }
        var seen = Set<String>()
        return urls.filter { seen.insert($0).inserted }.compactMap { URL(string: $0) }
    }

    /// Rewrites an i.pinimg.com thumbnail URL (…/736x/…) to its full-resolution original (…/originals/…).
    static func originalize(_ url: String) -> String? {
        guard url.contains("i.pinimg.com"), let r = url.range(of: #"/\d+x/"#, options: .regularExpression) else { return nil }
        return url.replacingCharacters(in: r, with: "/originals/")
    }
}

/// One of your boards.
struct Board {
    let j: JSON
    var id: String { j.s("id") }
    var name: String { j.s("name") }
    var pinCount: Int { (j["pin_count"] as? NSNumber)?.intValue ?? 0 }
    var isSecret: Bool { (j["privacy"] as? String) == "secret" }
    /// The board's cover picture, trying the shapes Pinterest uses across board objects.
    var cover: URL? {
        for key in ["image_cover_hd_url", "image_cover_url"] {
            if let s = j[key] as? String, let u = URL(string: s), !s.isEmpty { return u }
        }
        let covers = j.o("cover_images")
        for k in ["474x", "236x", "736x", "216x", "200x"] {
            if let u = URL(string: covers.o(k).s("url")), !covers.o(k).s("url").isEmpty { return u }
        }
        if let first = (j["cover_pin"] as? JSON).flatMap({ Pin.pick($0.o("images"), "236x") }) { return first.0 }
        return Pin.pick(j.o("images"), "236x")?.0
    }
    /// Who owns the board — shown on boards that turn up in search (someone else's), blank for your own.
    var owner: String { j.o("owner").s("username") }
}

/// A person, from a People search. Only what the row needs: name, handle, picture, follower count.
struct Person {
    let j: JSON
    var id: String { j.s("id") }
    var username: String { j.s("username") }
    var fullName: String {
        let n = j.s("full_name").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? j.s("username") : n
    }
    var followers: Int { (j["follower_count"] as? NSNumber)?.intValue ?? 0 }
    var pinCount: Int { (j["pin_count"] as? NSNumber)?.intValue ?? 0 }
    var isDefaultImage: Bool { (j["is_default_image"] as? NSNumber)?.boolValue ?? false }
    var image: URL? {
        guard !isDefaultImage else { return nil }
        for k in ["image_large_url", "image_xlarge_url", "image_medium_url", "image_small_url"] {
            if let s = j[k] as? String, !s.isEmpty, let u = URL(string: s) { return u }
        }
        return nil
    }
}

/// A section of one of your boards (a named group of pins inside the board).
struct Section {
    let j: JSON
    var id: String { j.s("id") }
    var title: String { j.s("title").isEmpty ? j.s("name") : j.s("title") }
    var pinCount: Int { (j["pin_count"] as? NSNumber)?.intValue ?? 0 }
}

/// Your Pinterest login. The session cookie lives only in this app's own cookie store on the
/// iPhone (where the sign-in page put it); it is attached to requests and never written to a file,
/// a log, or sent anywhere but Pinterest.
enum Account {
    static let changed = Notification.Name("yrs.pins.account")
    private static let store = WKWebsiteDataStore.default()
    // Pinterest does NOT validate X-APP-VERSION (a value over a year old still works, and omitting it
    // works too), so we ship a known-good default and never make a request wait on reading a fresh one.
    // A one-time background refresh keeps it current as cheap camouflage.
    private static var appVersion = "a89153f"
    private static var versionRefreshed = false
    private static var cachedUsername: String?

    static var isSignedIn: Bool { UserDefaults.standard.bool(forKey: "signedIn") }

    /// Looks at the cookies the sign-in page left, and remembers whether you're signed in.
    static func refresh(_ done: @escaping (Bool) -> Void = { _ in }) {
        store.httpCookieStore.getAllCookies { cookies in
            let auth = cookies.first { $0.name == "_auth" && $0.domain.contains("pinterest") }
            let yes = (auth?.value ?? "0") != "0" && !(auth?.value ?? "").isEmpty
            let was = UserDefaults.standard.bool(forKey: "signedIn")
            UserDefaults.standard.set(yes, forKey: "signedIn")
            if was != yes { NotificationCenter.default.post(name: Account.changed, object: nil) }
            done(yes)
        }
    }

    static func signOut() {
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            let pin = records.filter { $0.displayName.contains("pinterest") }
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: pin) {
                UserDefaults.standard.set(false, forKey: "signedIn")
                cachedUsername = nil
                UserDefaults.standard.removeObject(forKey: "username")
                NotificationCenter.default.post(name: Account.changed, object: nil)
            }
        }
    }

    /// Cookie header, the CSRF token, and the site version, gathered for a signed-in request. Never
    /// blocks on the network: the app version is a cached default (refreshed in the background).
    static func auth(_ done: @escaping (_ cookie: String, _ csrf: String, _ version: String?) -> Void) {
        refreshVersionIfNeeded()
        store.httpCookieStore.getAllCookies { cookies in
            let mine = cookies.filter { $0.domain.contains("pinterest") }
            let header = mine.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            let csrf = mine.first { $0.name == "csrftoken" }?.value ?? ""
            done(header, csrf, appVersion)
        }
    }

    /// Reads the site's current build id once, in the background, to keep X-APP-VERSION fresh. Best
    /// effort: on any failure the known-good default stands, since Pinterest doesn't require this header.
    private static func refreshVersionIfNeeded() {
        if versionRefreshed { return }
        versionRefreshed = true
        var req = URLRequest(url: URL(string: "https://www.pinterest.com/")!)
        req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { d, _, _ in
            let html = d.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            if let r = html.range(of: "\"app_version\":\"") {
                let v = String(html[r.upperBound...].prefix { $0.isHexDigit })
                if v.count >= 5 { appVersion = v }
            }
        }.resume()
    }

    /// Save any cookies Pinterest rotates back on a signed-in reply (it refreshes the session and the
    /// CSRF token over time). Writing them into our cookie jar keeps a signed-in session alive with
    /// use, instead of the saved one going stale after a week. Guest replies are ignored, so a
    /// logged-out request can never clobber a real sign-in.
    static func absorb(_ resp: URLResponse?) {
        guard let http = resp as? HTTPURLResponse, let url = http.url,
              let fields = http.allHeaderFields as? [String: String] else { return }
        let fresh = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
            .filter { $0.domain.contains("pinterest") && !$0.value.isEmpty }
        guard !fresh.isEmpty else { return }
        DispatchQueue.main.async { for c in fresh { store.httpCookieStore.setCookie(c) } }
    }

    /// Pinterest rejected a signed-in request (a 403): the saved session has gone stale. Step down to
    /// signed-out so the app stops sending dead credentials and offers a fresh sign-in. The cookies are
    /// left in place, so if the session is in fact fine, signing in again is a single tap.
    static func sessionRejected() {
        guard UserDefaults.standard.bool(forKey: "signedIn") else { return }
        UserDefaults.standard.set(false, forKey: "signedIn")
        DispatchQueue.main.async { NotificationCenter.default.post(name: Account.changed, object: nil) }
    }

    /// Why opening the app after a week or two used to fail: Pinterest rotates the CSRF token and the
    /// session cookie on a schedule, so the stored ones go stale even though your login is still good —
    /// and the first signed-in request then comes back 403. This asks pinterest.com for a plain page,
    /// which makes Pinterest re-issue fresh cookies; absorb() writes them back into our jar. The caller
    /// retries the request once with the refreshed token, so a good session heals itself silently
    /// instead of bouncing you to the sign-in screen. Best effort: it always calls back.
    static func touch(_ done: @escaping () -> Void) {
        auth { cookie, _, _ in
            var req = URLRequest(url: URL(string: "https://www.pinterest.com/")!)
            req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            req.setValue("1", forHTTPHeaderField: "X-Requested-With")
            URLSession.shared.dataTask(with: req) { _, resp, _ in
                absorb(resp)
                // absorb() writes any rotated cookies on the main queue; let that land before the retry.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { done() }
            }.resume()
        }
    }

    /// Your username, needed for your boards and profile. Pinterest has no "who am I" endpoint, so we
    /// read it once from your logged-in home page (where the viewer's own account fields appear) and cache it.
    static func whoami(_ done: @escaping (String?) -> Void) {
        if let u = cachedUsername, !u.isEmpty { done(u); return }
        if let u = UserDefaults.standard.string(forKey: "username"), !u.isEmpty { cachedUsername = u; done(u); return }
        guard isSignedIn else { done(nil); return }
        auth { cookie, _, _ in
            var req = URLRequest(url: URL(string: "https://www.pinterest.com/")!)
            req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            URLSession.shared.dataTask(with: req) { d, _, _ in
                let html = d.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let name = parseUsername(html)
                if let name = name { cachedUsername = name; UserDefaults.standard.set(name, forKey: "username") }
                DispatchQueue.main.async { done(name) }
            }.resume()
        }
    }

    /// Finds the logged-in user's username in the home HTML: a "username" sitting next to an
    /// account-only field (email / has_password / login_state) that only the viewer object carries.
    private static func parseUsername(_ html: String) -> String? {
        for m in ["\"has_password\"", "\"is_email_verified\"", "\"login_state\"", "\"email\""] {
            var from = html.startIndex
            while let mr = html.range(of: m, range: from ..< html.endIndex) {
                let lo = html.index(mr.lowerBound, offsetBy: -1400, limitedBy: html.startIndex) ?? html.startIndex
                let hi = html.index(mr.upperBound, offsetBy: 1400, limitedBy: html.endIndex) ?? html.endIndex
                if let u = firstString(String(html[lo ..< hi]), key: "username"), u.count >= 3, u.count <= 40 { return u }
                from = mr.upperBound
            }
        }
        return nil
    }

    private static func firstString(_ s: String, key: String) -> String? {
        guard let r = s.range(of: "\"\(key)\":\"") ?? s.range(of: "\"\(key)\": \"") else { return nil }
        let v = String(s[r.upperBound...].prefix { $0 != "\"" })
        return v.isEmpty ? nil : v
    }
}

enum Pinterest {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.httpMaximumConnectionsPerHost = 2
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    /// One of the website's own requests. When signed in, your login cookies are attached so
    /// Pinterest answers as it does in your browser. Replies on the main queue with the data and
    /// the bookmark for the next page (nil at the end).
    static func get(_ resource: String, source: String, handler: String, options: JSON, auth: Bool = false, canGuest: Bool = false, retried: Bool = false, done: @escaping (Result<(Any?, String?), APIError>) -> Void) {
        let body: JSON = ["options": options, "context": [:] as JSON]
        guard let data = try? JSONSerialization.data(withJSONObject: body), let ds = String(data: data, encoding: .utf8) else { done(.failure(.bad)); return }
        var c = URLComponents(string: "https://www.pinterest.com/resource/\(resource)/get/")!
        c.queryItems = [URLQueryItem(name: "source_url", value: source), URLQueryItem(name: "data", value: ds)]
        guard let u = c.url else { done(.failure(.bad)); return }
        var req = URLRequest(url: u)
        req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("www/\(handler).js", forHTTPHeaderField: "X-Pinterest-PWS-Handler")
        req.setValue(source, forHTTPHeaderField: "X-Pinterest-Source-Url")

        let fire = { session.dataTask(with: req) { d, resp, err in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if auth { Account.absorb(resp) }   // keep the session + CSRF fresh from any rotated cookies
            if let err = err {
                let msg = (err as NSError).code == NSURLErrorNotConnectedToInternet ? "No internet connection." : err.localizedDescription
                DispatchQueue.main.async { done(.failure(.offline(msg))) }
                return
            }
            if code == 403, auth {
                if !retried {
                    // First 403 after long disuse is usually just a rotated CSRF token, not a dead login.
                    // Refresh the session from pinterest.com and try the exact request once more.
                    Account.touch {
                        Pinterest.get(resource, source: source, handler: handler, options: options, auth: true, canGuest: canGuest, retried: true, done: done)
                    }
                    return
                }
                // Still refused after a refresh: the saved sign-in really is stale. Step down to signed-out
                // (so the app stops sending dead credentials and offers a fresh sign-in), and — for a view
                // that reads fine logged-out — fetch it logged-out right now so it isn't left broken.
                Account.sessionRejected()
                if canGuest {
                    Pinterest.get(resource, source: source, handler: handler, options: options, auth: false, canGuest: false, done: done)
                } else {
                    DispatchQueue.main.async { done(.failure(.offline("Your Pinterest sign-in expired. Sign in again to see this."))) }
                }
                return
            }
            let r: Result<(Any?, String?), APIError>
            if !(200 ..< 300).contains(code) { r = .failure(.http(code)) }
            else if let j = d.flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? JSON {
                let rr = j.o("resource_response")
                // the next-page bookmark sits on resource_response, or on resource.options.bookmarks
                var bm = rr.s("bookmark")
                if bm.isEmpty { bm = (j.o("resource").o("options")["bookmarks"] as? [Any])?.first as? String ?? "" }
                r = .success((rr["data"], bm.isEmpty || bm == "-end-" ? nil : bm))
            } else {
                r = .failure(.bad)
            }
            DispatchQueue.main.async { done(r) }
        }.resume() }

        if auth {
            Account.auth { cookie, csrf, version in
                if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
                if !csrf.isEmpty { req.setValue(csrf, forHTTPHeaderField: "X-CSRFToken") }
                if let v = version { req.setValue(v, forHTTPHeaderField: "X-APP-VERSION") }
                req.setValue("1", forHTTPHeaderField: "X-Requested-With")
                fire()
            }
        } else {
            fire()
        }
    }

    /// Pins in a search or a list reply, including the ones grouped inside "stories".
    static func pins(_ data: Any?) -> [Pin] {
        let list: [JSON] = (data as? [JSON]) ?? ((data as? JSON)?.a("results") ?? [])
        var out: [Pin] = []
        var seen = Set<String>()
        func add(_ x: JSON) {
            switch x.s("type") {
            case "pin": out.append(Pin(j: x))
            case "story":
                if Pin(j: x).isAd { return }                           // a promoted / shopping-spotlight module — skip it whole
                x.a("objects").forEach(add)                            // otherwise a story just groups ordinary pins
            default:
                if x["images"] != nil { out.append(Pin(j: x)) }        // a pin with no explicit type
                else if !Pin(j: x).isAd { x.a("objects").forEach(add) } // a module wrapping objects — unless it's an ad unit
            }
        }
        list.forEach(add)
        // keep anything with a cover (images, or an idea/video pin's fallback); drop ads and duplicates
        return out.filter { p in
            p.gridImage("236x") != nil && !p.isAd && seen.insert(p.id.isEmpty ? UUID().uuidString : p.id).inserted
        }
    }

    /// A POST to one of the website's write endpoints — create / update / delete (saving a pin;
    /// making, renaming or deleting a board; removing or moving a pin). Needs sign-in.
    static func post(_ resource: String, action: String = "create", source: String = "/", options: JSON, done: @escaping (Result<Any?, APIError>) -> Void) {
        let body: JSON = ["options": options, "context": [:] as JSON]
        guard let data = try? JSONSerialization.data(withJSONObject: body), let ds = String(data: data, encoding: .utf8),
              let u = URL(string: "https://www.pinterest.com/resource/\(resource)/\(action)/") else { done(.failure(.bad)); return }
        var form = URLComponents()
        form.queryItems = [URLQueryItem(name: "source_url", value: source), URLQueryItem(name: "data", value: ds)]
        let bodyData = (form.percentEncodedQuery ?? "").data(using: .utf8)
        Account.auth { cookie, csrf, version in
            var req = URLRequest(url: u)
            req.httpMethod = "POST"
            req.httpBody = bodyData
            req.setValue(safariUA, forHTTPHeaderField: "User-Agent")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.setValue("https://www.pinterest.com/", forHTTPHeaderField: "Referer")
            req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            if !csrf.isEmpty { req.setValue(csrf, forHTTPHeaderField: "X-CSRFToken") }
            if let v = version { req.setValue(v, forHTTPHeaderField: "X-APP-VERSION") }
            session.dataTask(with: req) { d, resp, err in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                Account.absorb(resp)   // keep the session + CSRF fresh from any rotated cookies
                let r: Result<Any?, APIError>
                if let err = err {
                    r = .failure(.offline((err as NSError).code == NSURLErrorNotConnectedToInternet ? "No internet connection." : err.localizedDescription))
                } else if code == 401 || code == 403 {
                    Account.sessionRejected()
                    r = .failure(.offline("Your Pinterest sign-in expired — sign in again."))
                } else if !(200 ..< 300).contains(code) {
                    r = .failure(.http(code))
                } else if let j = (d.flatMap { try? JSONSerialization.jsonObject(with: $0) }) as? JSON {
                    let rr = j.o("resource_response")
                    if let e = rr["error"] as? JSON, !e.isEmpty {
                        r = .failure(.offline(e.s("message").isEmpty ? "Pinterest wouldn't do that." : e.s("message")))
                    } else if rr.s("status") == "error" || rr.s("status") == "failure" {
                        r = .failure(.offline("Pinterest wouldn't do that."))
                    } else {
                        r = .success(rr["data"])
                    }
                } else {
                    r = .failure(.bad)
                }
                DispatchQueue.main.async { done(r) }
            }.resume()
        }
    }

    /// Your own home feed (needs sign-in).
    static func home(bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        var o: JSON = ["field_set_key": "hf_grid", "in_nux": false, "prependPartner": false, "static_feed": false]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("UserHomefeedResource", source: "/", handler: "index", options: o, auth: true) { r in
            done(r.map { (pins($0.0), $0.1) })
        }
    }

    /// Search. `scope` is "pins" or "videos" here (both come back as pins); Boards and People have their
    /// own methods below because they return boards / users, not pins. `gated: false` makes Pinterest
    /// return full pin data even when you're signed out, so search works fully without an account.
    static func search(_ q: String, scope: String = "pins", bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        searchRaw(q, scope: scope, bookmark: bookmark) { done($0.map { (pins($0.0), $0.1) }) }
    }

    /// The shared search request. Returns the raw `data` and the next-page bookmark; callers pick their parser.
    private static func searchRaw(_ q: String, scope: String, bookmark: String?, done: @escaping (Result<(Any?, String?), APIError>) -> Void) {
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        var o: JSON = ["query": q, "scope": scope, "page_size": 25, "gated": false,
                       "rs": "typed", "auto_correction_disabled": false, "redux_normalize_feed": true]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("BaseSearchResource", source: "/search/\(scope)/?q=\(enc)&rs=typed", handler: "search/[scope]",
            options: o, auth: Account.isSignedIn, canGuest: true, done: done)
    }

    /// Search boards (scope "boards"): returns board objects, not pins.
    static func searchBoards(_ q: String, bookmark: String?, done: @escaping (Result<([Board], String?), APIError>) -> Void) {
        searchRaw(q, scope: "boards", bookmark: bookmark) { r in
            done(r.map { d in
                let list = (d.0 as? JSON)?.a("results") ?? (d.0 as? [JSON]) ?? []
                return (list.filter { $0.s("type") == "board" && !$0.s("name").isEmpty }.map { Board(j: $0) }, d.1)
            })
        }
    }

    /// Search people (scope "users"): returns user objects.
    static func searchPeople(_ q: String, bookmark: String?, done: @escaping (Result<([Person], String?), APIError>) -> Void) {
        searchRaw(q, scope: "users", bookmark: bookmark) { r in
            done(r.map { d in
                let list = (d.0 as? JSON)?.a("results") ?? (d.0 as? [JSON]) ?? []
                return (list.filter { $0.s("type") == "user" && !$0.s("username").isEmpty }.map { Person(j: $0) }, d.1)
            })
        }
    }

    static func user(_ name: String, bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        var o: JSON = ["username": name, "field_set_key": "grid_item"]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("UserActivityPinsResource", source: "/\(name)/_created/", handler: "[username]/_created", options: o, auth: Account.isSignedIn, canGuest: true) { r in
            done(r.map { (pins($0.0), $0.1) })
        }
    }

    /// "More like this" — Pinterest's own related feed for a pin (the real recommendations, not a
    /// text search). Works off the pin's id; the caller falls back to a search if this comes back empty.
    static func related(pinID: String, bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        guard !pinID.isEmpty else { done(.success(([], nil))); return }
        var o: JSON = ["pin_id": pinID, "page_size": 25, "add_vase": true, "pins_only": false]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("RelatedModulesResource", source: "/pin/\(pinID)/", handler: "PinCloseup", options: o, auth: Account.isSignedIn, canGuest: true) { r in
            done(r.map { (pins($0.0), $0.1) })
        }
    }

    /// Your boards (needs sign-in). Resolves your username first, then asks for the board list.
    static func boards(bookmark: String?, done: @escaping (Result<([Board], String?), APIError>) -> Void) {
        Account.whoami { name in
            guard let name = name, !name.isEmpty else {
                done(.failure(.offline("Couldn't find your Pinterest profile. Pull down to retry, or sign in again."))); return
            }
            var o: JSON = ["username": name, "field_set_key": "profile_grid_item", "privacy_filter": "all",
                           "sort": "custom", "page_size": 50, "include_archived": true]
            if let b = bookmark { o["bookmarks"] = [b] }
            get("BoardsResource", source: "/\(name)/boards/", handler: "[username]/boards", options: o, auth: true) { r in
                done(r.map { d in ((d.0 as? [JSON] ?? []).filter { !$0.s("name").isEmpty }.map { Board(j: $0) }, d.1) })
            }
        }
    }

    /// The pins in one of your boards. `filter_section_pins: true` keeps pins that live in a section out
    /// of the main feed — those show under their section instead.
    static func boardFeed(boardID: String, bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        var o: JSON = ["board_id": boardID, "field_set_key": "react_grid_pin", "filter_section_pins": true, "page_size": 25]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("BoardFeedResource", source: "/", handler: "[username]/[slug]", options: o, auth: true) { r in
            done(r.map { (pins($0.0), $0.1) })
        }
    }

    /// The sections of one of your boards (named groups of pins inside the board).
    static func boardSections(boardID: String, bookmark: String?, done: @escaping (Result<([Section], String?), APIError>) -> Void) {
        var o: JSON = ["board_id": boardID, "isPrefetch": false, "redux_normalize_feed": true, "page_size": 100]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("BoardSectionsResource", source: "/", handler: "[username]/[slug]", options: o, auth: true) { r in
            done(r.map { d in
                let list = (d.0 as? [JSON]) ?? ((d.0 as? JSON)?.a("results") ?? [])
                return (list.filter { !$0.s("id").isEmpty }.map { Section(j: $0) }, d.1)
            })
        }
    }

    /// The pins inside one section of a board.
    static func sectionFeed(sectionID: String, bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        var o: JSON = ["section_id": sectionID, "currentFilter": -1, "field_set_key": "react_grid_pin",
                       "is_own_profile_pins": true, "redux_normalize_feed": true, "page_size": 25]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("BoardSectionPinsResource", source: "/", handler: "[username]/[slug]", options: o, auth: true) { r in
            done(r.map { (pins($0.0), $0.1) })
        }
    }

    /// "More ideas" for a board — Pinterest's own recommendations for what else to save there.
    static func boardMoreIdeas(boardID: String, bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        var o: JSON = ["type": "board", "id": boardID, "isPrefetch": false, "page_size": 25]
        if let b = bookmark { o["bookmarks"] = [b] }
        get("BoardContentRecommendationResource", source: "/", handler: "[username]/[slug]", options: o, auth: true) { r in
            done(r.map { (pins($0.0), $0.1) })
        }
    }

    /// Your own pins (everything you've saved and created).
    static func myPins(bookmark: String?, done: @escaping (Result<([Pin], String?), APIError>) -> Void) {
        Account.whoami { name in
            guard let name = name, !name.isEmpty else {
                done(.failure(.offline("Couldn't find your Pinterest profile. Pull down to retry, or sign in again."))); return
            }
            var o: JSON = ["username": name, "field_set_key": "grid_item", "is_own_profile_pins": true, "page_size": 25]
            if let b = bookmark { o["bookmarks"] = [b] }
            get("UserPinsResource", source: "/\(name)/_saved/", handler: "[username]", options: o, auth: true) { r in
                done(r.map { (pins($0.0), $0.1) })
            }
        }
    }

    /// Save (repin) a pin onto one of your boards. Succeeds silently; `done(nil)` means it went through.
    static func save(pinID: String, boardID: String, done: @escaping (String?) -> Void) {
        guard !pinID.isEmpty, !boardID.isEmpty else { done("Missing the pin or board."); return }
        post("RepinResource", source: "/pin/\(pinID)/", options: ["pin_id": pinID, "board_id": boardID, "is_buyable_pin": false]) { r in
            switch r {
            case .success: done(nil)
            case .failure(let e): done(e.description)
            }
        }
    }

    // MARK: - editing your boards and saved pins (all need sign-in)
    // These drive the same /resource/ write endpoints pinterest.com's own site uses — PinResource and
    // BoardResource with a create / update / delete action. Deleting a pin is how the site "removes
    // from board" / "unsaves": it removes your saved copy, not the original pin.

    /// Shared wrapper for a write whose only outcome we need is success-or-error-text.
    private static func write(_ resource: String, action: String, _ options: JSON, done: @escaping (String?) -> Void) {
        post(resource, action: action, options: options) { r in
            switch r { case .success: done(nil); case .failure(let e): done(e.description) }
        }
    }

    /// Remove one of your saved pins — unsaves it / takes it off its board. `done(nil)` = removed.
    static func deletePin(pinID: String, done: @escaping (String?) -> Void) {
        guard !pinID.isEmpty else { done("Missing the pin."); return }
        write("PinResource", action: "delete", ["id": pinID], done: done)
    }

    /// Move one of your pins to a different board. `done(nil)` = moved.
    static func movePin(pinID: String, toBoardID boardID: String, done: @escaping (String?) -> Void) {
        guard !pinID.isEmpty, !boardID.isEmpty else { done("Missing the pin or board."); return }
        write("PinResource", action: "update", ["id": pinID, "board_id": boardID], done: done)
    }

    /// Make a new board. `done(nil, id)` = created (id is the new board's when Pinterest returns it).
    static func createBoard(name: String, secret: Bool, done: @escaping (_ error: String?, _ boardID: String?) -> Void) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { done("Give the board a name.", nil); return }
        post("BoardResource", action: "create", options: ["name": name, "description": "", "privacy": secret ? "secret" : "public"]) { r in
            switch r {
            case .success(let data): done(nil, (data as? JSON)?.s("id"))
            case .failure(let e): done(e.description, nil)
            }
        }
    }

    /// Rename a board. Privacy is re-sent unchanged, so a rename can never flip a secret board public.
    static func renameBoard(_ board: Board, to newName: String, done: @escaping (String?) -> Void) {
        let newName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, !board.id.isEmpty else { done("Give the board a name."); return }
        write("BoardResource", action: "update", ["board_id": board.id, "name": newName, "privacy": board.isSecret ? "secret" : "public"], done: done)
    }

    /// Make a board secret or public. The name is re-sent unchanged.
    static func setBoardPrivacy(_ board: Board, secret: Bool, done: @escaping (String?) -> Void) {
        guard !board.id.isEmpty else { done("Missing the board."); return }
        write("BoardResource", action: "update", ["board_id": board.id, "privacy": secret ? "secret" : "public", "name": board.name], done: done)
    }

    /// Delete a board — and everything saved in it. `done(nil)` = deleted.
    static func deleteBoard(boardID: String, done: @escaping (String?) -> Void) {
        guard !boardID.isEmpty else { done("Missing the board."); return }
        write("BoardResource", action: "delete", ["board_id": boardID], done: done)
    }

    /// Make a new section inside a board. `done(nil, id)` = created (id is the new section's).
    static func createSection(boardID: String, name: String, done: @escaping (_ error: String?, _ sectionID: String?) -> Void) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !boardID.isEmpty else { done("Give the section a name.", nil); return }
        post("BoardSectionResource", action: "create", options: ["board_id": boardID, "initial_pins": [], "name": name, "name_source": 0]) { r in
            switch r {
            case .success(let data): done(nil, (data as? JSON)?.s("id"))
            case .failure(let e): done(e.description, nil)
            }
        }
    }

    /// Delete a section. Pinterest keeps the pins — they move back onto the board. `done(nil)` = deleted.
    static func deleteSection(sectionID: String, done: @escaping (String?) -> Void) {
        guard !sectionID.isEmpty else { done("Missing the section."); return }
        write("BoardSectionEditResource", action: "delete", ["section_id": sectionID], done: done)
    }
}

// MARK: - HLS video → MP4 (for streaming-only pins)

/// Turns a Pinterest HLS video into one playable MP4 on the phone — no ffmpeg. Modern HLS (CMAF/fMP4)
/// is an init segment plus fragments that concatenate byte-for-byte into a valid MP4. Pinterest keeps
/// AUDIO in a SEPARATE track, so we assemble the video and the audio each into a file, then mux them
/// into one with AVFoundation. (An old MPEG-TS stream — no init segment — can't be assembled → fallback.)
enum HLSVideo {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpMaximumConnectionsPerHost = 8     // fetch segments in parallel for speed (HTTP/2 multiplexes)
        c.timeoutIntervalForRequest = 30
        c.httpAdditionalHeaders = ["User-Agent": safariUA]
        return URLSession(configuration: c)
    }()

    /// `progress` is 0…1 (called on the main queue). `done` (main queue) gets a local .mp4 with video
    /// AND audio, or an error code ("ts" = MPEG-TS can't assemble; else a generic failure).
    static func assemble(_ master: URL, progress rawProgress: @escaping (Double) -> Void, done rawDone: @escaping (URL?, String?) -> Void) {
        let progress: (Double) -> Void = { f in DispatchQueue.main.async { rawProgress(f) } }
        let done: (URL?, String?) -> Void = { f, c in DispatchQueue.main.async { rawDone(f, c) } }
        text(master) { t in
            guard let t = t else { done(nil, "net"); return }
            guard t.contains("#EXT-X-STREAM-INF") else {              // already a media playlist (muxed)
                parseDownload(t, base: master, progress: progress) { f, code in done(f, f == nil ? (code ?? "net") : nil) }
                return
            }
            guard let s = pickStreams(t, base: master) else { done(nil, "net"); return }
            let vWeight = s.audio == nil ? 1.0 : 0.5                   // video 0–50%, audio 50–90%, mux → 100%
            mediaFile(s.video, progress: { progress($0 * vWeight) }) { vFile, code in
                guard let vFile = vFile else { done(nil, code ?? "net"); return }
                guard let audio = s.audio else { done(vFile, nil); return }   // audio already muxed into the video
                mediaFile(audio, progress: { progress(0.5 + $0 * 0.4) }) { aFile, _ in
                    guard let aFile = aFile else { done(vFile, nil); return }  // no audio → video-only (not worse)
                    mux(video: vFile, audio: aFile) { out in progress(1); done(out ?? vFile, nil) }
                }
            }
        }
    }

    private static func text(_ u: URL, done: @escaping (String?) -> Void) {
        session.dataTask(with: u) { d, _, _ in done(d.flatMap { String(data: $0, encoding: .utf8) }) }.resume()
    }

    /// Reads an HLS tag attribute, quoted ("…") or bare, e.g. attr(line, "AUDIO") / attr(line, "RESOLUTION").
    private static func attr(_ line: String, _ key: String) -> String {
        guard let r = line.range(of: key + "=") else { return "" }
        let rest = line[r.upperBound...]
        if rest.first == "\"" { return String(rest.dropFirst().prefix { $0 != "\"" }) }
        return String(rest.prefix { $0 != "," && !$0.isWhitespace })
    }

    /// From a master playlist: the highest-resolution video variant and its paired audio rendition (if any).
    private static func pickStreams(_ master: String, base: URL) -> (video: URL, audio: URL?)? {
        let lines = master.components(separatedBy: .newlines)
        var audio: [String: URL] = [:]       // GROUP-ID → audio playlist
        for raw in lines {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("#EXT-X-MEDIA:"), l.contains("TYPE=AUDIO") {
                let gid = attr(l, "GROUP-ID"), uri = attr(l, "URI")
                if !gid.isEmpty, !uri.isEmpty, let u = URL(string: uri, relativeTo: base)?.absoluteURL { audio[gid] = u }
            }
        }
        var best: (score: Int, url: URL, group: String)?
        var i = 0
        while i < lines.count {
            let l = lines[i].trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("#EXT-X-STREAM-INF") {
                var score = 0
                let res = attr(l, "RESOLUTION").split(separator: "x")
                if res.count == 2, let w = Int(res[0]), let h = Int(res[1]) { score = w * h }
                if score == 0 { score = Int(attr(l, "BANDWIDTH")) ?? 0 }
                let group = attr(l, "AUDIO")
                var j = i + 1
                while j < lines.count {
                    let uri = lines[j].trimmingCharacters(in: .whitespaces)
                    if !uri.isEmpty, !uri.hasPrefix("#") {
                        if let u = URL(string: uri, relativeTo: base)?.absoluteURL, best == nil || score > best!.score { best = (score, u, group) }
                        break
                    }
                    j += 1
                }
                i = j
            }
            i += 1
        }
        guard let b = best else { return nil }
        return (b.url, audio[b.group])
    }

    /// Fetch a media playlist (if needed), download its init + fragments, and join into one .mp4.
    private static func mediaFile(_ url: URL, progress: @escaping (Double) -> Void, done: @escaping (URL?, String?) -> Void) {
        text(url) { t in
            guard let t = t else { done(nil, "net"); return }
            parseDownload(t, base: url, progress: progress, done: done)
        }
    }

    private static func parseDownload(_ media: String, base: URL, progress: @escaping (Double) -> Void, done: @escaping (URL?, String?) -> Void) {
        var initURL: URL?
        var segs: [URL] = []
        for raw in media.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-MAP:") { let uri = attr(line, "URI"); if !uri.isEmpty { initURL = URL(string: uri, relativeTo: base)?.absoluteURL } }
            else if !line.isEmpty, !line.hasPrefix("#") { if let u = URL(string: line, relativeTo: base)?.absoluteURL { segs.append(u) } }
        }
        guard let initURL = initURL else { done(nil, "ts"); return }    // no init segment = MPEG-TS
        guard !segs.isEmpty else { done(nil, "net"); return }

        let all = [initURL] + segs
        var parts = [Data?](repeating: nil, count: all.count)
        var finished = 0
        var failed = false
        let lock = NSLock()
        let group = DispatchGroup()
        for (idx, u) in all.enumerated() {
            group.enter()
            session.dataTask(with: u) { d, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                lock.lock()
                if let d = d, !d.isEmpty, (200 ..< 300).contains(code) { parts[idx] = d } else { failed = true }
                finished += 1
                let frac = Double(finished) / Double(all.count)
                lock.unlock()
                progress(frac)
                group.leave()
            }.resume()
        }
        group.notify(queue: .global(qos: .userInitiated)) {
            if failed { done(nil, "net"); return }
            var full = Data()
            for p in parts { guard let p = p else { done(nil, "net"); return }; full.append(p) }
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-\(UUID().uuidString).mp4")
            do { try full.write(to: out) } catch { done(nil, "save"); return }
            done(out, nil)
        }
    }

    /// Mux a video-only file and an audio-only file into one MP4 — lossless passthrough, re-encoding only
    /// if passthrough can't. On any failure, returns the video-only file so it's never worse than before.
    private static func mux(video: URL, audio: URL, done: @escaping (URL?) -> Void) {
        let comp = AVMutableComposition()
        let vAsset = AVURLAsset(url: video), aAsset = AVURLAsset(url: audio)
        guard let vTrack = vAsset.tracks(withMediaType: .video).first,
              let vComp = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            cleanup(audio); done(video); return
        }
        do { try vComp.insertTimeRange(CMTimeRange(start: .zero, duration: vAsset.duration), of: vTrack, at: .zero) }
        catch { cleanup(audio); done(video); return }
        if let aTrack = aAsset.tracks(withMediaType: .audio).first,
           let aComp = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let dur = CMTimeMinimum(vAsset.duration, aAsset.duration)
            try? aComp.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: aTrack, at: .zero)
        }
        exportComposition(comp, preset: AVAssetExportPresetPassthrough) { out in
            if let out = out { cleanup(video); cleanup(audio); done(out); return }
            exportComposition(comp, preset: AVAssetExportPresetHighestQuality) { out2 in
                cleanup(audio)
                if let out2 = out2 { cleanup(video); done(out2) } else { done(video) }
            }
        }
    }

    private static func exportComposition(_ comp: AVMutableComposition, preset: String, done: @escaping (URL?) -> Void) {
        guard let export = AVAssetExportSession(asset: comp, presetName: preset) else { done(nil); return }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-\(UUID().uuidString).mp4")
        export.outputURL = out
        export.outputFileType = .mp4
        export.exportAsynchronously { done(export.status == .completed ? out : nil) }
    }

    private static func cleanup(_ u: URL) { try? FileManager.default.removeItem(at: u) }
}

// MARK: - pictures

enum Images {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        // Keep what you've already scrolled past decoded in memory, so scrolling back is instant with no
        // reload. The old 16 MB was far too small — it kept dumping thumbnails you'd just seen and
        // re-decoding them (the main reason loading felt slow). Size it to the phone: a 2 GB 6s stays
        // modest, a modern phone holds hundreds of tiles hot.
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        c.totalCostLimit = gb <= 2.5 ? 48_000_000 : (gb <= 4.5 ? 160_000_000 : 320_000_000)
        return c
    }()

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpMaximumConnectionsPerHost = (Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824) <= 2.5 ? 6 : 8
        c.httpAdditionalHeaders = ["User-Agent": safariUA, "Accept": "image/jpeg,image/png,image/*;q=0.8"]
        return URLSession(configuration: c)
    }()

    /// What keeps scrolling smooth on an A9: decode only a couple of pictures at a time (decoding is the
    /// heavy part), instead of letting every visible cell decode at once — the jank Opaline hit on an iPad mini 2.
    private static let work: OperationQueue = {
        let q = OperationQueue()
        // Decoding is the heavy part. A 2 GB phone stays at 2 so a fast flick never janks; newer phones
        // decode 4 at once, so prefetched tiles finish sooner and arriving at them feels instant.
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        q.maxConcurrentOperationCount = gb <= 2.5 ? 2 : 4
        q.qualityOfService = .userInitiated
        return q
    }()

    /// On-disk copy of the shrunk pictures, so a picture seen once never downloads or re-decodes again —
    /// even after the app is relaunched. This is the big win: re-opening and scrolling back are instant.
    private static let diskDir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("yrs-img", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// How large to decode on this device. A 2 GB iPhone (the 6s) keeps thumbnails small to spare memory;
    /// newer phones get sharper ones. (Opaline does the same — thumbnail size chosen from device RAM.)
    static let ramCapPx: CGFloat = {
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        return gb <= 2.5 ? 700 : 1400
    }()

    static func forget() { cache.removeAllObjects() }

    /// A picture shrunk to `px` pixels on its longest side (never larger than this device's RAM budget).
    @discardableResult
    static func load(_ u: URL, px: CGFloat, done: @escaping (UIImage?) -> Void) -> URLSessionDataTask? {
        let px = min(px, ramCapPx)
        return get(u, key: "\(Int(px))", make: { downsample($0, px: px) }, done: done)
    }

    /// A square thumbnail, filled to `side` points.
    @discardableResult
    static func thumb(_ u: URL, side: CGFloat, done: @escaping (UIImage?) -> Void) -> URLSessionDataTask? {
        let scale = UIScreen.main.scale
        return get(u, key: "t\(Int(side))", make: { d in
            guard let img = downsample(d, px: min(side * scale * 2, ramCapPx)) else { return nil }
            let f = UIGraphicsImageRendererFormat()
            f.scale = scale
            f.opaque = true
            return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { _ in
                let s = img.size, k = max(side / s.width, side / s.height)
                img.draw(in: CGRect(x: (side - s.width * k) / 2, y: (side - s.height * k) / 2, width: s.width * k, height: s.height * k))
            }
        }, done: done)
    }

    private static func diskURL(_ k: String) -> URL {
        var h: UInt64 = 14695981039346656037          // FNV-1a — a stable name for this key
        for b in k.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return diskDir.appendingPathComponent(String(h, radix: 16) + ".img")
    }

    private static func remember(_ img: UIImage, _ k: String) {
        cache.setObject(img, forKey: k as NSString, cost: Int(img.size.width * img.size.height * img.scale * img.scale * 4))
    }

    private static func get(_ u: URL, key: String, make: @escaping (Data) -> UIImage?, done: @escaping (UIImage?) -> Void) -> URLSessionDataTask? {
        let k = key + u.absoluteString
        if let i = cache.object(forKey: k as NSString) { done(i); return nil }   // already in memory — instant
        let file = diskURL(k)
        // the download; only resumed if the picture isn't already on disk
        let task = session.dataTask(with: u) { data, _, _ in
            guard let data = data else { DispatchQueue.main.async { done(nil) }; return }
            work.addOperation {   // bounded — at most 2 decodes run at once
                let img = autoreleasepool { make(data) }
                if let img = img {
                    remember(img, k)
                    try? img.jpegData(compressionQuality: 0.85)?.write(to: file, options: .atomic)
                }
                DispatchQueue.main.async { done(img) }
            }
        }
        // check the disk first (also bounded); fall through to the download only on a miss
        work.addOperation {
            if let d = try? Data(contentsOf: file), let img = UIImage(data: d) {
                remember(img, k)
                DispatchQueue.main.async { done(img) }
            } else {
                task.resume()
            }
        }
        return task
    }

    /// Keep the on-disk cache from growing forever: drop the oldest files past a size cap.
    static func trimDisk() {
        work.addOperation {
            let fm = FileManager.default
            let keys: [URLResourceKey] = [.contentModificationDateKey, .totalFileAllocatedSizeKey]
            guard let files = try? fm.contentsOfDirectory(at: diskDir, includingPropertiesForKeys: keys) else { return }
            var items = files.map { url -> (URL, Date, Int) in
                let v = try? url.resourceValues(forKeys: Set(keys))
                return (url, v?.contentModificationDate ?? .distantPast, v?.totalFileAllocatedSize ?? 0)
            }
            var total = items.reduce(0) { $0 + $1.2 }
            let cap = 250_000_000
            guard total > cap else { return }
            items.sort { $0.1 < $1.1 }   // oldest first
            for (url, _, size) in items where total > cap {
                try? fm.removeItem(at: url)
                total -= size
            }
        }
    }

    private static func downsample(_ d: Data, px: CGFloat) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: px,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

