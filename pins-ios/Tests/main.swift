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
print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
