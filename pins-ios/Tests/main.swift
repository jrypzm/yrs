// Tests for the core (no UIKit). Run on Linux or macOS:
//   swiftc -swift-version 6 Sources/Core/*.swift Tests/main.swift -o /tmp/pins-tests && /tmp/pins-tests
// An optional real Pinterest reply can be passed as the first argument to check parsing against it.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var passed = 0

func check(_ ok: @autoclosure () -> Bool, _ what: String, line: Int = #line) {
    if ok() { passed += 1 } else { failures += 1; print("FAIL line \(line): \(what)") }
}

func json(_ s: String) -> Any? { try? JSONSerialization.jsonObject(with: Data(s.utf8)) }

func img(_ w: Int, _ h: Int, _ tag: String) -> String {
    #"{"url":"https://i.pinimg.com/\#(w)x/aa/bb/\#(tag).jpg","width":\#(w),"height":\#(h)}"#
}

func pinJSON(_ id: String, extra: String = "") -> String {
    ##"{"type":"pin","id":"\##(id)","title":" Hello ","dominant_color":"#336699","pinner":{"username":"ann","full_name":"Ann"},"images":{"236x":\##(img(236, 354, id)),"474x":\##(img(474, 711, id)),"736x":\##(img(736, 1104, id)),"orig":\##(img(1000, 1500, id))},"ad_match_reason":0,"tracking_params":"abc","is_downstream_promotion":false\##(extra)}"##
}

// MARK: models and feed

do {
    let reply = json("""
    [\(pinJSON("1")),
     \(pinJSON("2", extra: #","is_promoted":true"#)),
     {"type":"story","story_type":"shop_tab_upsell","objects":[\(pinJSON("3"))]},
     {"type":"story","story_type":"search_story_separator","objects":[]},
     {"type":"story","story_type":"ideas","objects":[\(pinJSON("4")), \(pinJSON("1"))]},
     \(pinJSON("5", extra: #","promoter":{"id":"9"}"#)),
     \(pinJSON("e1_AbC"))]
    """)
    let pins = Feed.pins(reply)
    check(pins.map(\.id) == ["1", "4", "e1_AbC"], "ads, shopping modules and duplicates are dropped: \(pins.map(\.id))")
    let p = pins[0]
    check(p.title == "Hello", "title is trimmed")
    check(p.user == "ann" && p.userName == "Ann", "pinner")
    check(p.color == 0x336699, "dominant colour")
    check(p.gridPicture(sharp: false)?.width == 236 && p.gridPicture(sharp: true)?.width == 474, "grid picture sizes")
    check(abs(p.ratio - 1.5) < 0.001, "ratio")
    check(p.saveCandidates.first?.contains("1000x") == true, "save starts from the listed original")
    check(p.hasNumericID && !pins[2].hasNumericID, "numeric vs e1_ ids")
    check(pins[2].page == nil, "no page link for an e1_ id")
    check(Pin.originalize("https://i.pinimg.com/736x/aa/b.jpg") == "https://i.pinimg.com/originals/aa/b.jpg", "originalize")
}

do {
    // an idea pin with no top-level images falls back to its first page
    let reply = json(#"[{"type":"pin","id":"7","story_pin_data":{"pages":[{"image":{"images":{"236x":\#(img(236, 420, "s"))}},"blocks":[{"video":{"video_list":{"V_HLSV3_MOBILE":{"url":"https://v1.pinimg.com/x.m3u8"}}}}]}]}}]"#)
    let pins = Feed.pins(reply)
    check(pins.count == 1 && pins[0].isVideo && pins[0].video?.hls == "https://v1.pinimg.com/x.m3u8", "idea pin cover and its HLS video")
    check(pins.first?.video?.saveFile == nil, "HLS-only video has no direct file to save")
}

do {
    let list = json("""
    {"V_HLSV4":{"url":"https://v1.pinimg.com/a.m3u8"},
     "V_HEVC_MP4_T1_V2":{"url":"https://v1.pinimg.com/hevcMp4V3/a_240w.mp4","width":240,"height":426},
     "V_HEVC_MP4_T3_V2":{"url":"https://v1.pinimg.com/hevcMp4V3/a_540w.mp4","width":540,"height":960},
     "V_HEVC_MP4_T2_V2":{"url":"https://v1.pinimg.com/hevcMp4V3/a_360w.mp4","width":360,"height":640},
     "V_720P":{"url":"https://v1.pinimg.com/720p/a.mp4","width":720,"height":1280},
     "V_EXP4":{"url":"https://v1.pinimg.com/expMp4/a_480w.mp4","width":480,"height":854}}
    """) as? JSON ?? [:]
    let v = Video(list)
    check(v?.hevc.map(\.width) == [240, 360, 540], "HEVC ladder sorted")
    check(v?.playable(maxWidth: 400).first?.contains("360w") == true, "plays the widest HEVC that fits")
    check(v?.playable(maxWidth: 400).last == "https://v1.pinimg.com/a.m3u8", "HLS is the last resort")
    check(v?.saveFile == "https://v1.pinimg.com/720p/a.mp4", "saves the 720p H.264 file")
    let only = Video(["V_HEVC_MP4_T1_V2": ["url": "https://v1.pinimg.com/hevcMp4V3/b_240w.mp4", "width": 240]] as JSON)
    check(only?.playable(maxWidth: 100).first?.contains("b_240w") == true, "falls back to the narrowest HEVC")
    check(Video([:]) == nil, "no video")
}

do {
    let boards = Feed.boards(json(#"{"results":[{"type":"board","id":"b1","name":"Cats","pin_count":12,"privacy":"secret","image_cover_url":"https://i.pinimg.com/c.jpg","owner":{"username":"z"}},{"type":"user","username":"x"},{"type":"board","name":""}]}"#), searchResults: true)
    check(boards.count == 1 && boards[0].isSecret && boards[0].pinCount == 12 && boards[0].owner == "z" && boards[0].cover == "https://i.pinimg.com/c.jpg", "boards from search")
    let people = Feed.people(json(#"[{"type":"user","id":"u","username":"ann","full_name":" ","follower_count":5,"is_default_image":true,"image_large_url":"x"}]"#))
    check(people.first?.fullName == "ann" && people.first?.image == nil && people.first?.followers == 5, "people")
    let sections = Feed.sections(json(#"[{"id":"s1","title":"","name":"Old","pin_count":3},{"id":""}]"#))
    check(sections.count == 1 && sections[0].title == "Old", "sections")
}

// MARK: masonry

do {
    var m = MasonryMath(width: 375, gap: 10, columns: 2, top: 0)
    check(m.columnWidth == 172, "column width on a 375 pt iPhone 6s screen")
    m.append(ratios: [1, 2, 1, 1])
    check(m.frames[0].minX == 10 && m.frames[1].minX == 192, "two columns")
    check(m.frames[2].minX == 10 && m.frames[2].minY == 192, "third tile under the shorter column")
    // thousands of tiles, page by page: visible() must match a brute-force scan everywhere
    var rng = SystemRandomNumberGenerator()
    for _ in 0 ..< 200 { m.append(ratios: (0 ..< 25).map { _ in Double.random(in: 0.5 ... 2.2, using: &rng) }) }
    check(m.count == 5004, "appended")
    var ok = true
    for y in stride(from: 0.0, to: m.height, by: 997) {
        let band = (y, y + 667.0)
        let want = m.frames.indices.filter { m.frames[$0].maxY >= band.0 && m.frames[$0].minY <= band.1 }
        let got = Array(m.visible(minY: band.0, maxY: band.1))
        if !Set(want).isSubset(of: Set(got)) || got.count > want.count + 6 { ok = false; print("band \(band): want \(want.count) got \(got.count)") }
    }
    check(ok, "binary-search visible tiles cover every tile on screen")
    for i in 1 ..< m.count where m.frames[i].minY < m.frames[i - 1].minY { ok = false }
    check(ok, "tile tops never go up")
    check(MasonryMath(width: 375).visible(minY: 0, maxY: 100).isEmpty, "empty grid")
}

// MARK: client (with a fake network)

final class FakeNet: Transport, @unchecked Sendable {
    var replies: [(Int, String)]
    var sent: [URLRequest] = []
    init(_ r: [(Int, String)]) { replies = r }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        sent.append(request)
        let (code, body) = replies.isEmpty ? (500, "") : replies.removeFirst()
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: "HTTP/2", headerFields: [:])!)
    }
}

struct FakeJar: CookieJar {
    func header() async -> (cookie: String, csrf: String) { ("_auth=1; csrftoken=t", "t") }
    func absorb(_ response: HTTPURLResponse) async {}
}

final class Counter: @unchecked Sendable { var n = 0 }

do {
    let ok = #"{"resource_response":{"data":[\#(pinJSON("1"))],"bookmark":"B2"}}"#
    // a normal page
    do {
        let net = FakeNet([(200, ok)])
        let c = PinterestClient(transport: net, cookies: FakeJar(), userAgent: "UA")
        let p = try await c.get(Call.make("BaseSearchResource", source: "/search/pins/?q=cats", handler: "search/[scope]",
                                          options: ["query": "cats"], auth: false), parse: Feed.pins)
        check(p.items.count == 1 && p.next == "B2", "page and bookmark")
        let r = net.sent[0]
        check(r.value(forHTTPHeaderField: "X-Pinterest-PWS-Handler") == "www/search/[scope].js", "the required header")
        check(r.value(forHTTPHeaderField: "Cookie") == nil, "no cookies on a signed-out read")
        check(r.url?.absoluteString.contains("BaseSearchResource/get/") == true, "GET url")
    } catch { check(false, "page: \(error)") }

    // refused twice while signed in: refresh once, then report "expired" and fall back to a signed-out read
    do {
        let net = FakeNet([(403, ""), (403, ""), (200, ok)])
        let refreshed = Counter(), expired = Counter()
        let c = PinterestClient(transport: net, cookies: FakeJar(), userAgent: "UA",
                                refreshSession: { refreshed.n += 1 }, onExpired: { expired.n += 1 })
        let p = try await c.get(Call.make("UserActivityPinsResource", options: [:], auth: true, canGuest: true), parse: Feed.pins)
        check(p.items.count == 1, "falls back to signed out")
        check(refreshed.n == 1 && expired.n == 1, "refreshed once, expiry reported once (\(refreshed.n), \(expired.n))")
        check(net.sent.count == 3 && net.sent[2].value(forHTTPHeaderField: "Cookie") == nil, "the third try is signed out")
    } catch { check(false, "fallback: \(error)") }

    // refused twice with no signed-out version: an "expired" error, never a silent sign-out
    do {
        let net = FakeNet([(403, ""), (403, "")])
        let c = PinterestClient(transport: net, cookies: FakeJar(), userAgent: "UA")
        _ = try await c.get(Call.make("UserHomefeedResource", options: [:], auth: true), parse: Feed.pins)
        check(false, "should have thrown")
    } catch let e as APIError { check(e == .expired, "expired error") } catch { check(false, "\(error)") }

    // a refused first try that works after the refresh
    do {
        let net = FakeNet([(403, ""), (200, ok)])
        let expired = Counter()
        let c = PinterestClient(transport: net, cookies: FakeJar(), userAgent: "UA", onExpired: { expired.n += 1 })
        let p = try await c.get(Call.make("UserHomefeedResource", options: [:], auth: true), parse: Feed.pins)
        check(p.items.count == 1 && expired.n == 0, "healed by one refresh")
        check(net.sent[0].value(forHTTPHeaderField: "X-CSRFToken") == "t", "csrf header when signed in")
    } catch { check(false, "heal: \(error)") }

    // "Login required" (related pins signed out) comes back as a readable refusal
    do {
        let net = FakeNet([(412, #"{"resource_response":{"error":{"message":"Login required."}}}"#)])
        let c = PinterestClient(transport: net, cookies: FakeJar(), userAgent: "UA")
        _ = try await c.get(Call.make("RelatedModulesResource", options: [:], auth: false), parse: Feed.pins)
        check(false, "should have thrown")
    } catch let e as APIError { check(e == .refused("Login required."), "412 refusal: \(e)") } catch { check(false, "\(error)") }

    // a write: POST form body, error text surfaced
    do {
        let net = FakeNet([(200, #"{"resource_response":{"data":{"id":"new1"}}}"#), (200, #"{"resource_response":{"error":{"message":"Nope"}}}"#)])
        let c = PinterestClient(transport: net, cookies: FakeJar(), userAgent: "UA")
        let id = try await c.write(Call.make("BoardResource", action: "create", options: ["name": "a+b"], auth: true))
        check(id == "new1", "created id")
        let body = String(data: net.sent[0].httpBody ?? Data(), encoding: .utf8) ?? ""
        check(net.sent[0].httpMethod == "POST" && body.contains("a%2Bb"), "form body keeps + as %2B: \(body.prefix(80))")
        do { try await c.write(Call.make("BoardResource", action: "delete", options: [:], auth: true)); check(false, "should throw") }
        catch let e as APIError { check(e == .refused("Nope"), "write error text") }
    } catch { check(false, "write: \(error)") }

    // optional: a real reply saved from Pinterest
    if CommandLine.arguments.count > 1, let d = FileManager.default.contents(atPath: CommandLine.arguments[1]),
       let j = try? JSONSerialization.jsonObject(with: d) as? JSON {
        let pins = Feed.pins(j.o("resource_response")["data"])
        print("real reply: \(pins.count) pins, \(pins.filter(\.isVideo).count) videos, first: \(pins.first.map { "\($0.id) \($0.ratio)" } ?? "-")")
        check(!pins.isEmpty, "real reply parses")
    }
}
// MARK: your username from the signed-in home page
do {
    let html = String(repeating: "x", count: 3000) + #"{"username":"someone_else"}"# + String(repeating: "y", count: 3000)
        + #"{"id":"1","username":"me_here","has_password":true,"email":"a@b.c"}"#
    check(Profile.username(in: html) == "me_here", "username next to has_password: \(Profile.username(in: html) ?? "nil")")
    check(Profile.username(in: "<html>nothing</html>") == nil, "no username on a signed-out page")
}

// MARK: multi-photo pins, keys, domains
do {
    let slots = #","carousel_data":{"carousel_slots":[{"images":{"474x":\#(img(474, 600, "s1t")),"736x":\#(img(736, 900, "s1"))}},{"images":{"236x":\#(img(236, 300, "s2t")),"orig":\#(img(1000, 1200, "s2"))}}]}"#
    let p = Pin(json(pinJSON("7", extra: slots + #","link":"https://www.Example.com/a","board":{"id":"b9","name":"B"}"#)) as! JSON)
    check(p.isGallery && p.slides.count == 2 && p.thumbs.count == 2, "carousel slides and thumbs: \(p.slides.count) \(p.thumbs.count)")
    check(p.thumb(0, sharp: true)?.contains("s1t") == true && p.thumb(1, sharp: true)?.contains("s2t") == true, "slide thumbs at grid size")
    check(p.domain == "example.com", "domain without www: \(p.domain)")
    check(p.boardID == "b9", "board id read")
    check(p.imageKey == "7", "image key is the file name: \(p.imageKey)")

    let pages = #","story_pin_data":{"page_count":3,"pages":[{"blocks":[{"image_signature":"9ca4a5c1226ae0fd9bda74276c439b4d"}]},{"image_signature":"0011223344556677889900aabbccddee"}]}"#
    let q = Pin(json(pinJSON("8", extra: pages)) as! JSON)
    check(q.slides.count == 2 && q.slides[0] == "https://i.pinimg.com/736x/9c/a4/a5/9ca4a5c1226ae0fd9bda74276c439b4d.jpg", "idea-pin pages from signatures: \(q.slides)")
    check(q.thumbs.first == "https://i.pinimg.com/474x/9c/a4/a5/9ca4a5c1226ae0fd9bda74276c439b4d.jpg", "page thumbs at 474")
    check(q.pageCount == 3 && q.needsSlides, "page count says one is missing")
    check(Pin.signatureURL("zz", "736x") == nil, "bad signature refused")

    let plain = Pin(json(pinJSON("9")) as! JSON)
    check(!plain.isGallery && plain.thumbs.isEmpty && !plain.needsSlides, "an ordinary pin has no slides to swipe")
    let fuller = Pin(id: "9", slides: ["a", "b", "c"], thumbs: ["at", "bt", "ct"], pageCount: 3)
    let merged = plain.withSlides(of: fuller)
    check(merged.slides == ["a", "b", "c"] && merged.thumbs == ["at", "bt", "ct"] && merged.title == plain.title, "slides merged from a fuller copy")

    let copy = merged.withID("777", boardID: "b1")
    check(copy.id == "777" && copy.boardID == "b1" && copy.slides == merged.slides && copy.imageKey == merged.imageKey, "a saved copy keeps the picture under its own id")
    check(merged.withID("8").boardID == merged.boardID, "no board given keeps the board")

    let data = try! JSONEncoder().encode([q])
    let back = try! JSONDecoder().decode([Pin].self, from: data)
    check(back == [q], "pins round-trip through the cache")
    let b = Board(json(#"{"id":"1","name":"N","url":"/me/n-board/"}"#) as! JSON)
    check(b.webURL?.absoluteString == "https://www.pinterest.com/me/n-board/", "board address")
}

// MARK: colour
do {
    check(Colour.family(0xE61F38) == .red, "red")
    check(Colour.family(0x2E86DE) == .blue, "blue")
    check(Colour.family(0x3BB273) == .green, "green")
    check(Colour.family(0x808080) == .neutral && Colour.family(0x0A0505) == .neutral, "greys and near-black are neutral")
    check(Colour.family(0x8B5A2B) == .brown, "brown")
    check(Colour.hex(0x0A0B0C) == "#0A0B0C", "hex")
    let pins = [Pin(id: "grey", color: 0x777777), Pin(id: "blue", color: 0x2244DD), Pin(id: "none"),
                Pin(id: "red", color: 0xDD2222), Pin(id: "white", color: 0xF0F0F0), Pin(id: "green", color: 0x22AA44)]
    check(Colour.sortedByColour(pins).map(\.id) == ["red", "green", "blue", "white", "grey", "none"], "rainbow then greys then none: \(Colour.sortedByColour(pins).map(\.id))")
    check(Colour.distance(0xFF0000, 0xFF0000) < 0.001 && Colour.distance(0xFF0000, 0x0000FF) > 100, "Lab distance")
    var px = [UInt32](repeating: 0xFF0000, count: 60) + [UInt32](repeating: 0x0000FF, count: 30) + [UInt32](repeating: 0xFFFFFF, count: 10)
    px.shuffle()
    let pal = Palette.extract(px, k: 3)
    check(pal == [0xFF0000, 0x0000FF, 0xFFFFFF], "palette biggest first: \(pal.map(Colour.hex))")
    check(Palette.extract([0x123456], k: 5) == [0x123456], "one colour, one swatch")
}

// MARK: filters and words
do {
    let q = SearchQuery("cake  -chocolate -nuts")
    check(q.text == "cake" && q.excluded == ["chocolate", "nuts"], "minus words: \(q)")
    check(!q.allows(Pin(id: "1", title: "Chocolate cake")) && q.allows(Pin(id: "2", title: "Lemon cake")), "minus word hides")
    check(LikelyAI.guess(Pin(id: "1", title: "Castle, Midjourney v6")) && LikelyAI.guess(Pin(id: "2", about: "#ai fantasy")), "AI words")
    check(!LikelyAI.guess(Pin(id: "3", title: "Painted chair, said to be old")), "no false AI match inside words")
    let wide = Pin(id: "w", small: Picture(url: "u", width: 200, height: 100))
    let tall = Pin(id: "t", small: Picture(url: "u", width: 100, height: 200))
    check(Shape.of(ratio: wide.rawRatio) == .wide && Shape.of(ratio: tall.rawRatio) == .tall && Shape.of(ratio: 1) == .square, "shapes")
    var f = FeedFilter()
    f.hiddenIDs = ["h"]; f.mutedDomains = ["spam.com"]; f.mutedUsers = ["bob"]; f.hideVideos = true
    check(!f.allows(Pin(id: "h")), "hidden id")
    check(!f.allows(Pin(id: "d", link: "https://www.spam.com/x")), "muted site")
    check(!f.allows(Pin(id: "u", user: "Bob")), "muted person, any case")
    check(!f.allows(Pin(id: "v", video: { var v = Video(); v.mp4 = "x"; return v }())), "videos hidden")
    check(f.allows(Pin(id: "ok", user: "ann", link: "https://good.com")), "others pass")
    f = FeedFilter(); f.shape = .tall
    check(f.allows(tall) && !f.allows(wide), "shape filter")
    f = FeedFilter(); f.family = .blue
    check(f.allows(Pin(id: "b", color: 0x2244DD)) && !f.allows(Pin(id: "r", color: 0xDD2222)) && !f.allows(Pin(id: "n")), "colour filter")
}

// MARK: recent searches
do {
    var r = RecentList(cap: 3)
    r.add(" cats "); r.add("dogs"); r.add("Cats"); r.add("birds"); r.add("fish"); r.add("")
    check(r.items == ["fish", "birds", "Cats"], "newest first, no duplicates, capped: \(r.items)")
    check(r.matching("ca") == ["Cats"] && r.matching("") == r.items, "typing filters")
    r.remove("BIRDS")
    check(r.items == ["fish", "Cats"], "remove ignores case")
    let back = try! JSONDecoder().decode(RecentList.self, from: try! JSONEncoder().encode(r))
    check(back == r, "recents round-trip")
}

// MARK: look-alikes, smart boards, mixing, sampling
do {
    let ramp = (0 ..< 72).map { UInt8(255 - ($0 % 9) * 20) }
    check(DHash.hash(ramp) == UInt64.max, "falling ramp sets every bit")
    check(DHash.hash([UInt8](repeating: 9, count: 72)) == 0, "flat picture clears every bit")
    check(DHash.distance(0b1011, 0b0001) == 2, "hamming distance")
    let g = DHash.groups([("a", 0), ("b", 0b111), ("c", UInt64.max), ("d", 0b1111_1111_1111), ("e", UInt64.max ^ 1)], within: 4)
    check(g == [["a", "b"], ["c", "e"]], "look-alike groups: \(g)")

    let rule = SmartRule(name: "Blue tall", words: "kitchen -dark", family: .blue, shape: .tall, videosOnly: false, minStars: 2)
    let tallBlue = Pin(id: "1", title: "Bright kitchen", color: 0x2244DD, small: Picture(url: "u", width: 100, height: 200))
    check(rule.matches(tallBlue, stars: 3), "rule matches")
    check(!rule.matches(tallBlue, stars: 1), "too few stars")
    check(!rule.matches(Pin(id: "2", title: "Dark kitchen", color: 0x2244DD, small: Picture(url: "u", width: 100, height: 200)), stars: 3), "minus word in a rule")
    check(SmartRule(name: "x", words: "note").matches(Pin(id: "3"), note: "my note"), "rules search private notes too")
    check(rule.summary.contains("Blue") && SmartRule(name: "all").summary == "Everything you've saved", "rule summary")

    func pk(_ id: String) -> Pin { Pin(id: id, small: Picture(url: "https://i.pinimg.com/236x/\(id).jpg", width: 1, height: 1)) }
    let mixed = Mix.shared([[pk("a"), pk("s"), pk("b")], [pk("c"), pk("s"), pk("d"), pk("e")]], excluding: ["c"])
    check(mixed.map(\.id) == ["s", "a", "b", "d", "e"], "shared first, then in turn: \(mixed.map(\.id))")
    let s1 = Sample.pick(Array(0 ..< 50), count: 10, seed: 42), s2 = Sample.pick(Array(0 ..< 50), count: 10, seed: 42)
    check(s1 == s2 && Set(s1).count == 10 && s1 != Array(0 ..< 10), "seeded sample: \(s1)")
    check(Sample.pick([1, 2], count: 5, seed: 1).count == 2, "sample never invents items")
}
print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
