// Pins, boards, people and sections as small typed values. They're read once from Pinterest's JSON
// (on a background thread) and the JSON is let go of, so a long feed costs a few hundred bytes a pin
// instead of the whole reply. Foundation only, so this is tested on Linux.

import Foundation

/// One picture: where it is and its shape.
struct Picture: Sendable, Equatable, Codable {
    let url: String
    let width: Int
    let height: Int
    /// Height ÷ width.
    var ratio: Double { width > 0 ? Double(height) / Double(width) : 1 }

    init(url: String, width: Int, height: Int) { self.url = url; self.width = width; self.height = height }

    init?(_ j: JSON) {
        let u = j.s("url")
        guard !u.isEmpty, j.i("width") > 0 else { return nil }
        self.init(url: u, width: j.i("width"), height: j.i("height"))
    }
}

/// The ways a pin's video can be fetched. Pinterest's own sizes: an HEVC ladder (`V_HEVC_MP4_T1_V2`…, 240–720 wide;
/// the iPhone 6s decodes HEVC in hardware), a 720p H.264 MP4 (`V_720P`), and HLS playlists.
struct Video: Sendable, Equatable, Codable {
    var hevc: [Picture] = []     // narrowest first
    var mp4: String?             // the 720p H.264 file (best for Photos)
    var otherMP4: [Picture] = [] // any other .mp4, widest first
    var hls: String?

    var isEmpty: Bool { hevc.isEmpty && mp4 == nil && otherMP4.isEmpty && hls == nil }

    /// What to play inline, best first: a small HEVC file (starts fastest, hardware-decoded), then the 720p
    /// H.264 file, then any MP4, then HLS. The player falls through the list if one won't play.
    func playable(maxWidth: Int) -> [String] {
        var out: [String] = []
        if let h = hevc.last(where: { $0.width <= maxWidth }) ?? hevc.first { out.append(h.url) }
        if let m = mp4 { out.append(m) }
        out += otherMP4.map(\.url)
        if let h = hls { out.append(h) }
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }
    }

    /// The file to save to Photos: 720p H.264 first (every app can play it), then the widest MP4, then the widest
    /// HEVC. Nil means only HLS is offered and it has to be assembled.
    var saveFile: String? { mp4 ?? otherMP4.first?.url ?? hevc.last?.url }

    init() {}

    init?(_ list: JSON) {
        guard !list.isEmpty else { return nil }
        for (key, value) in list {
            guard let d = value as? JSON else { continue }
            let url = d.s("url"), k = key.uppercased()
            guard !url.isEmpty else { continue }
            if url.contains(".m3u8") || k.contains("HLS") {
                // V_HLSV4 is the full ladder; prefer it over the mobile/web ones
                if hls == nil || k == "V_HLSV4" { hls = url }
            } else if k.contains("HEVC") || url.contains("hevc") || url.contains("h265") {
                hevc.append(Picture(url: url, width: d.i("width"), height: d.i("height")))
            } else if k == "V_720P" {
                mp4 = url
            } else if url.contains(".mp4") {
                otherMP4.append(Picture(url: url, width: d.i("width"), height: d.i("height")))
            }
        }
        hevc.sort { $0.width < $1.width }
        otherMP4.sort { $0.width > $1.width }
        if isEmpty { return nil }
    }
}

struct Pin: Sendable, Equatable, Codable, Identifiable {
    let id: String
    let title: String
    let about: String
    let user: String
    let userName: String
    let board: String
    let link: String
    /// The picture's main colour, 0xRRGGBB, shown darkened while the picture loads.
    let color: UInt32?
    let small: Picture?   // 236 wide
    let medium: Picture?  // 474 wide
    let large: Picture?   // 736 wide
    let original: Picture?
    /// Every full-size picture of a multi-photo pin (one entry for an ordinary pin).
    let slides: [String]
    /// The same pictures at grid size (474 wide), one per slide; empty for an ordinary pin.
    let thumbs: [String]
    /// How many pages Pinterest says the pin has (may be more than `slides` when a reply leaves some out).
    let pageCount: Int
    /// The board it's saved on (empty when the reply doesn't say).
    let boardID: String
    let video: Video?
    let isAd: Bool

    var isVideo: Bool { video != nil }
    var isGallery: Bool { slides.count > 1 }
    /// Pinterest says there are more pages than the reply carried, and the pin can be looked up for them.
    var needsSlides: Bool { pageCount > max(slides.count, 1) && hasNumericID }
    /// The grid picture for slide `i` (the cover for an ordinary pin).
    func thumb(_ i: Int, sharp: Bool) -> String? {
        if isGallery, thumbs.indices.contains(i) { return thumbs[i] }
        return gridPicture(sharp: sharp)?.url
    }
    /// The picture's file name without extension: the same for every copy (repin) of a picture, so it says
    /// "you've saved this" even though your saved copy has its own pin id.
    var imageKey: String {
        guard let u = (small ?? medium ?? large ?? original)?.url, let last = u.split(separator: "/").last else { return id }
        return String(last.split(separator: ".").first ?? last)
    }
    /// The website the pin links to, without "www." (empty when it links nowhere).
    var domain: String {
        guard let h = URL(string: link)?.host?.lowercased() else { return "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    /// The picture's height ÷ width, unclamped (for shape filters).
    var rawRatio: Double { (small ?? medium ?? large ?? original)?.ratio ?? 1 }
    /// Pinterest's own lookups only accept numeric ids; signed out, most pins now carry `e1_…` ids instead.
    var hasNumericID: Bool { !id.isEmpty && id.allSatisfy(\.isASCII) && id.allSatisfy(\.isNumber) }
    var page: URL? { hasNumericID ? URL(string: "https://www.pinterest.com/pin/\(id)/") : nil }
    var linkURL: URL? { link.isEmpty ? nil : URL(string: link) }
    /// Height ÷ width of the cover, kept within sensible bounds for the grid.
    var ratio: Double { min(max((small ?? medium ?? large)?.ratio ?? 1, 0.5), 2.2) }

    /// The grid picture: the 236 one while scrolling fast, the 474 one once you're looking.
    func gridPicture(sharp: Bool) -> Picture? { sharp ? (medium ?? large ?? small) : (small ?? medium ?? large) }
    /// The picture on the pin's own screen.
    var detailPicture: Picture? { large ?? medium ?? original ?? small }

    /// Picture URLs to try when saving, best first: the listed original, the biggest size moved to /originals/, then that size.
    var saveCandidates: [String] {
        var urls: [String] = []
        if let o = original?.url { urls.append(o) }
        if let big = (large ?? medium ?? small)?.url {
            if let o = Pin.originalize(big) { urls.append(o) }
            urls.append(big)
        }
        var seen = Set<String>()
        return urls.filter { seen.insert($0).inserted }
    }

    /// Rewrites an i.pinimg.com sized URL (…/736x/…) to its full-resolution original (…/originals/…).
    static func originalize(_ url: String) -> String? {
        guard url.contains("i.pinimg.com"), let r = url.range(of: #"/\d+x/"#, options: .regularExpression) else { return nil }
        return url.replacingCharacters(in: r, with: "/originals/")
    }

    init(id: String, title: String = "", about: String = "", user: String = "", userName: String = "", board: String = "",
         link: String = "", color: UInt32? = nil, small: Picture? = nil, medium: Picture? = nil, large: Picture? = nil,
         original: Picture? = nil, slides: [String] = [], thumbs: [String] = [], pageCount: Int = 1, boardID: String = "",
         video: Video? = nil, isAd: Bool = false) {
        self.id = id; self.title = title; self.about = about; self.user = user; self.userName = userName
        self.board = board; self.link = link; self.color = color; self.small = small; self.medium = medium
        self.large = large; self.original = original; self.slides = slides
        self.thumbs = slides.count > 1 && thumbs.count == slides.count ? thumbs : (slides.count > 1 ? slides : [])
        self.pageCount = max(pageCount, slides.count, 1); self.boardID = boardID; self.video = video; self.isAd = isAd
    }

    /// This pin with the slides of a fuller copy of it (looked up because the feed left them out).
    func withSlides(of detail: Pin) -> Pin {
        guard detail.slides.count > slides.count else { return self }
        return Pin(id: id, title: title, about: about, user: user, userName: userName, board: board, link: link, color: color,
                   small: small, medium: medium, large: large, original: original, slides: detail.slides, thumbs: detail.thumbs,
                   pageCount: max(pageCount, detail.pageCount), boardID: boardID, video: video, isAd: isAd)
    }

    /// This pin under another id: the copy Pinterest made when you saved it to one of your boards (deleting or moving
    /// that copy must use its own id, not the id of the pin it came from).
    func withID(_ newID: String, boardID newBoard: String = "") -> Pin {
        Pin(id: newID, title: title, about: about, user: user, userName: userName, board: board, link: link, color: color,
            small: small, medium: medium, large: large, original: original, slides: slides, thumbs: thumbs,
            pageCount: pageCount, boardID: newBoard.isEmpty ? boardID : newBoard, video: video, isAd: isAd)
    }

    /// An i.pinimg.com address for a picture signature at a size folder ("236x", "474x", "736x").
    static func signatureURL(_ sig: String, _ size: String) -> String? {
        let s = sig.lowercased()
        guard s.count >= 6, s.allSatisfy({ $0.isHexDigit }) else { return nil }
        let a = s.prefix(2), b = s.dropFirst(2).prefix(2), c = s.dropFirst(4).prefix(2)
        return "https://i.pinimg.com/\(size)/\(a)/\(b)/\(c)/\(s).jpg"
    }

    init(_ j: JSON) {
        let title = (j.s("grid_title").isEmpty ? j.s("title") : j.s("grid_title")).trimmingCharacters(in: .whitespacesAndNewlines)
        var imgs = j.o("images")
        let pages = j.o("story_pin_data").a("pages")
        if imgs.isEmpty, let first = pages.first {
            // an idea pin with no top-level pictures: use its first page as the cover
            imgs = first.o("image").o("images")
            if imgs.isEmpty { imgs = first.o("images") }
        }
        func pic(_ keys: String...) -> Picture? { keys.lazy.compactMap { Picture(imgs.o($0)) }.first }
        let small = pic("236x", "170x"), medium = pic("474x", "564x"), large = pic("736x", "600x"), original = pic("orig")

        // multi-photo pins: a carousel's slots, or an idea pin's pages (by their picture, or their picture signature)
        var slides: [String] = [], thumbs: [String] = []
        let slots = j.o("carousel_data").a("carousel_slots")
        for s in slots {
            let si = s.o("images")
            guard let full = (Picture(si.o("orig")) ?? Picture(si.o("736x")) ?? Picture(si.o("474x")) ?? Picture(si.o("236x")))?.url else { continue }
            slides.append(full)
            thumbs.append((Picture(si.o("474x")) ?? Picture(si.o("236x")) ?? Picture(si.o("736x")))?.url ?? full)
        }
        if slides.count < 2, pages.count > 1 {
            slides = []; thumbs = []
            for page in pages {
                let pi = page.o("image").o("images")
                if let full = (Picture(pi.o("736x")) ?? Picture(pi.o("orig")) ?? Picture(pi.o("originals")))?.url {
                    slides.append(full)
                    thumbs.append((Picture(pi.o("474x")) ?? Picture(pi.o("236x")))?.url ?? full)
                    continue
                }
                var sig = page.s("image_signature")
                if sig.isEmpty { sig = page.a("blocks").lazy.map { $0.s("image_signature") }.first { !$0.isEmpty } ?? "" }
                if let full = Pin.signatureURL(sig, "736x"), let small = Pin.signatureURL(sig, "474x") {
                    slides.append(full); thumbs.append(small)
                }
            }
        }
        if slides.count < 2 { slides = [(original ?? large ?? medium ?? small)?.url].compactMap { $0 }; thumbs = [] }
        let pageCount = max(j.o("story_pin_data").i("page_count"), slots.count, slides.count)

        var video = Video(j.o("videos").o("video_list"))
        if video == nil {
            outer: for page in pages {
                if let v = Video(page.o("video").o("video_list")) { video = v; break }
                for block in page.a("blocks") { if let v = Video(block.o("video").o("video_list")) { video = v; break outer } }
            }
        }

        let hex = j.s("dominant_color").replacingOccurrences(of: "#", with: "")
        self.init(id: j.s("id"), title: title, about: j.s("description").trimmingCharacters(in: .whitespacesAndNewlines),
                  user: j.o("pinner").s("username"), userName: j.o("pinner").s("full_name"), board: j.o("board").s("name"),
                  link: j.s("link"), color: hex.count == 6 ? UInt32(hex, radix: 16) : nil,
                  small: small, medium: medium, large: large, original: original, slides: slides, thumbs: thumbs,
                  pageCount: pageCount, boardID: j.o("board").s("id"), video: video, isAd: Ads.isAd(j))
    }
}

/// What makes a pin or a module an ad. Ordinary pins also carry `ad_match_reason: 0`, `tracking_params`,
/// `has_been_promoted` and `sponsorship`, so only true flags and non-empty ids count.
enum Ads {
    static let flags = ["is_promoted", "is_promoted_pin", "is_promoted_carousel_pin", "is_promoted_video",
                        "is_third_party_ad", "is_active_ad", "is_cpc_ad", "is_downstream_promotion",
                        "promoted_is_removable", "promoted_is_lead_ad", "promoted_is_catalog_carousel_ad",
                        "promoted_is_max_video", "promoted_is_quiz", "promoted_is_showcase"]
    static let ids = ["pin_promotion_id", "pin_promotion_id_reformatted", "campaign_id_reformatted",
                      "ad_destination_url", "ad_group_id", "promoted_android_deep_link"]
    /// Paid or shopping modules that arrive as "stories": the shopping spotlight, and the shop upsell that
    /// search now slips in (a block of product pins).
    static func isShopStory(_ type: String) -> Bool {
        let t = type.lowercased()
        return t == "shopping_spotlight" || t.hasPrefix("shop_") || t.contains("shopping") || t.contains("product")
    }

    static func isAd(_ j: JSON) -> Bool {
        if flags.contains(where: { j.b($0) }) { return true }
        if ids.contains(where: { !j.s($0).trimmingCharacters(in: .whitespaces).isEmpty }) { return true }
        if !j.o("ad_data").isEmpty || !j.o("promoter").isEmpty { return true }
        return isShopStory(j.s("story_type"))
    }
}

/// A board.
struct Board: Sendable, Equatable, Codable, Identifiable {
    let id: String
    let name: String
    let pinCount: Int
    let isSecret: Bool
    let cover: String?
    /// Who owns it: shown on boards from search, blank for your own.
    let owner: String
    /// Its address on pinterest.com ("/name/slug/"), when the reply gives it.
    let url: String

    init(id: String, name: String, pinCount: Int = 0, isSecret: Bool = false, cover: String? = nil, owner: String = "", url: String = "") {
        self.id = id; self.name = name; self.pinCount = pinCount; self.isSecret = isSecret; self.cover = cover; self.owner = owner
        self.url = url
    }

    var webURL: URL? { url.hasPrefix("/") ? URL(string: "https://www.pinterest.com" + url) : nil }

    init(_ j: JSON) {
        var cover: String?
        for k in ["image_cover_hd_url", "image_cover_url"] where cover == nil && !j.s(k).isEmpty { cover = j.s(k) }
        let covers = j.o("cover_images")
        for k in ["474x", "236x", "736x", "216x", "200x"] where cover == nil { cover = Picture(covers.o(k))?.url ?? (covers.o(k).s("url").isEmpty ? nil : covers.o(k).s("url")) }
        if cover == nil { cover = Picture(j.o("cover_pin").o("images").o("236x"))?.url ?? Picture(j.o("images").o("236x"))?.url }
        self.init(id: j.s("id"), name: j.s("name"), pinCount: j.i("pin_count"), isSecret: j.s("privacy") == "secret",
                  cover: cover, owner: j.o("owner").s("username"), url: j.s("url"))
    }
}

/// A person, from a People search.
struct Person: Sendable, Equatable, Identifiable {
    let id: String
    let username: String
    let fullName: String
    let followers: Int
    let pinCount: Int
    let image: String?

    init(_ j: JSON) {
        let n = j.s("full_name").trimmingCharacters(in: .whitespacesAndNewlines)
        var image: String?
        if !j.b("is_default_image") {
            for k in ["image_large_url", "image_xlarge_url", "image_medium_url", "image_small_url"] where image == nil && !j.s(k).isEmpty { image = j.s(k) }
        }
        id = j.s("id"); username = j.s("username"); fullName = n.isEmpty ? j.s("username") : n
        followers = j.i("follower_count"); pinCount = j.i("pin_count"); self.image = image
    }
}

/// A named group of pins inside a board.
struct Section: Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let pinCount: Int

    init(_ j: JSON) {
        id = j.s("id"); title = j.s("title").isEmpty ? j.s("name") : j.s("title"); pinCount = j.i("pin_count")
    }
}

/// Reading lists out of a reply.
enum Feed {
    private static func list(_ data: Any?) -> [JSON] { (data as? [JSON]) ?? ((data as? JSON)?.a("results") ?? []) }

    /// The pins in a reply, including those grouped inside "stories", without ads, shopping modules or duplicates.
    static func pins(_ data: Any?) -> [Pin] {
        var out: [Pin] = []
        var seen = Set<String>()
        func add(_ x: JSON) {
            switch x.s("type") {
            case "pin": out.append(Pin(x))
            case "story":
                if Ads.isAd(x) { return }                    // a paid or shopping module: skip it whole
                x.a("objects").forEach(add)
            default:
                if x["images"] != nil || x["story_pin_data"] != nil { out.append(Pin(x)) }
                else if !Ads.isAd(x) { x.a("objects").forEach(add) }
            }
        }
        list(data).forEach(add)
        return out.filter { p in
            !p.isAd && p.gridPicture(sharp: false) != nil && seen.insert(p.id.isEmpty ? UUID().uuidString : p.id).inserted
        }
    }

    static func boards(_ data: Any?, searchResults: Bool = false) -> [Board] {
        list(data).filter { (!searchResults || $0.s("type") == "board") && !$0.s("name").isEmpty }.map(Board.init)
    }

    static func people(_ data: Any?) -> [Person] {
        list(data).filter { $0.s("type") == "user" && !$0.s("username").isEmpty }.map(Person.init)
    }

    static func sections(_ data: Any?) -> [Section] { list(data).filter { !$0.s("id").isEmpty }.map(Section.init) }
}
