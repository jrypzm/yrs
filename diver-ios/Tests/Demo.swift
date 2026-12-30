// Only in the copy for the simulator: uses Diver as a finger would, looks at what came, and writes down how it went.
import AVFoundation
import CryptoKit
import UIKit
enum Demo {
    static var log = "", right = 0, wrong = 0
    static func say(_ s: String) { log += s + "\n"; NSLog("diver %@", s); try? log.write(toFile: NSHomeDirectory() + "/tmp/\(name).txt", atomically: true, encoding: .utf8) }
    static func ok(_ b: Bool, _ s: String) { if b { right += 1; say("right: " + s) } else { wrong += 1; say("WRONG: " + s) } }
    static var name: String { CommandLine.arguments.contains("-many") ? "many" : CommandLine.arguments.contains("-again") ? "again" : "first" }
    static func nap(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    @MainActor static func until(_ s: Double, _ f: () -> Bool) async -> Bool { for _ in 0 ..< Int(s * 10) { if f() { return true }; await nap(0.1) }; return f() }
    @MainActor static func shot(_ n: String, _ s: UIViewController) { let v = s.view!; let i = UIGraphicsImageRenderer(bounds: v.bounds).image { _ in _ = v.drawHierarchy(in: v.bounds, afterScreenUpdates: false) }; try? i.pngData()?.write(to: URL(fileURLWithPath: NSHomeDirectory() + "/tmp/\(name)-\(n).png")) }
    static var files: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: Jobs.folder.path)) ?? []).filter { $0.hasSuffix(".m4a") }.sorted() }
    static let rick = Song(id: "dQw4w9WgXcQ", name: "Never Gonna Give You Up", artist: "Rick Astley", album: "Whenever You Need Somebody", secs: 213, art: "")
    @MainActor static func tap(_ n: Int, _ s: Screen) { s.tableView(s.table, didSelectRowAt: IndexPath(row: n, section: 0)) }
    @MainActor static func row(_ n: Int, _ s: Screen) -> Row { s.table.cellForRow(at: IndexPath(row: n, section: 0)) as! Row }

    @MainActor static func run(_ s: Screen) {
        Task { @MainActor in
            await nap(1.5); say("iOS \(UIDevice.current.systemVersion), \(Int(s.view.bounds.width))x\(Int(s.view.bounds.height))")
            if name == "many" { await many(s) } else if name == "again" { await again(s) } else { await first(s) }
            if !Tube.trouble.isEmpty { say("lines that broke and were tried again: \(Tube.trouble.count)"); for x in Tube.trouble.prefix(5) { say("   " + x) } }
            say("\(right) right, \(wrong) wrong"); say("END")
        }
    }
    @MainActor static func first(_ s: Screen) async {
        shot("1-empty", s); ok(s.say.text == "" && s.clear.isHidden, "nothing yet, nothing said")
        s.field.becomeFirstResponder(); await nap(0.8); shot("2-typing", s)
        var t = Date(); s.field.text = "pearls sade"; s.find(0); ok(await until(12) { !s.found.isEmpty }, String(format: "search in %.2f s, %d songs", Date().timeIntervalSince(t), s.found.count))
        if let a = s.found.first { ok(a.name == "Pearls" && a.artist == "Sade" && a.album == "Love Deluxe" && a.secs > 200, "\(a.name) by \(a.artist), \(a.album), \(a.secs) s") }
        s.field.resignFirstResponder(); await nap(2.5); shot("3-found", s); ok(row(0, s).art.image != nil, "covers in the results"); ok(s.say.text == "Tap to download", "says what to do")
        s.field.text = "asdkjhqwelkjhzxcmnb qpwoeiruty zmxncbv"; s.find(0); _ = await until(10) { s.say.text != "Searching" }; say("   for nonsense: \(s.say.text ?? "-"), \(s.found.count) songs")
        // anything, not only songs
        for q in ["lofi rain 1 hour", "joe rogan podcast", "steve jobs stanford speech", "tum hi ho", "how to weld steel"] {
            let t = Date(); let a = (try? await Tube.search(q)) ?? []; ok(a.count > 10, String(format: "%@: %d found in %.2f s", q, a.count, Date().timeIntervalSince(t))); for x in a.prefix(4) { say("   \(x.name.prefix(60)) | \(x.artist) | \(x.album) | \(x.secs) s") }
        }
        s.field.text = "lofi rain 1 hour"; s.find(0); _ = await until(12) { s.asked.hasPrefix("lofi") && !s.found.isEmpty && s.found[0].id != "" }; await nap(3); shot("3b-anything", s)
        // a pasted link, and a tap on it
        s.field.text = "https://youtu.be/dQw4w9WgXcQ?si=abc"; t = Date(); s.find(0); ok(await until(15) { s.found.count == 1 && s.found[0].id == rick.id }, String(format: "a pasted link in %.2f s: %@ by %@", Date().timeIntervalSince(t), s.found.first?.name ?? "-", s.found.first?.artist ?? "-"))
        guard !s.found.isEmpty else { return }
        await nap(1); t = Date(); tap(0, s); ok(Jobs.shared.going == 1, "a tap downloads"); await nap(0.12); shot("4-going", s)
        let done = await until(40) { Jobs.shared.job(rick.id)?.state == .done }; let took = Date().timeIntervalSince(t), j = Jobs.shared.job(rick.id)
        ok(done, String(format: "there after %.2f s (link %.2f, song %.2f, cover and tags %.2f) %@", took, j?.t.link ?? 0, j?.t.load ?? 0, j?.t.make ?? 0, "\(j?.state ?? .wait)")); await nap(0.6); shot("5-there", s)
        guard done, let f = j?.file else { return }
        await sound(f); ok(FileManager.default.fileExists(atPath: Jobs.small(rick.id).path), "its small cover is kept")
        tap(0, s); ok(Jobs.shared.going == 0 && files.count == 1, "a second tap doesn't download it twice")
        s.hold(0); await nap(0.4); ok(row(0, s).del.title(for: .normal) == "Delete" && !row(0, s).del.isHidden, "held in the search: Delete"); shot("6-held", s); tap(0, s); await nap(0.4); ok(row(0, s).del.isHidden && files.count == 1, "a tap elsewhere puts it away")
        s.home(); await nap(0.6); shot("7-home", s); ok(s.shown.count == 1 && s.say.text == "Latest" && !s.clear.isHidden, "home shows it, with Clear")
        s.hold(0); await nap(0.4); shot("8-delete", s); row(0, s).del.sendActions(for: .touchUpInside); await nap(0.5); ok(files.isEmpty && s.shown.isEmpty && Jobs.shared.job(rick.id) == nil, "deleted from the phone and the list")
        // cancelled on the way
        Jobs.shared.get(rick); s.hold(0); ok(row(0, s).del.title(for: .normal) == "Cancel", "held on its way: Cancel"); row(0, s).del.sendActions(for: .touchUpInside); await nap(3); ok(files.isEmpty && Jobs.shared.all.isEmpty, "cancelled, nothing left behind")
        // the ways: what each of them answers here
        for w in Road.allCases { let t = Date(); do { let a = try await Wire.send(URL(string: "https://www.youtube.com/sw.js_data")!, w); say(String(format: "   way %@: %d, %d bytes in %.2f s", w.rawValue, a.code, a.body.count, Date().timeIntervalSince(t))) } catch { say("   way \(w.rawValue): \(error.localizedDescription)") } }
        // the phone had used the new kind of address, which leads nowhere here: it has to find the other by itself
        UserDefaults.standard.set("six", forKey: "road"); Tube.forget(rick.id); t = Date(); Jobs.shared.get(rick); _ = await until(40) { Jobs.shared.going == 0 }; ok(Jobs.shared.job(rick.id)?.state == .done, String(format: "finds the other way by itself in %.2f s, by %@", Date().timeIntervalSince(t), Jobs.shared.job(rick.id)?.road ?? "-")); Jobs.shared.delete(rick.id)
        // a link made for another address, as on his phone: YouTube refuses it, and Diver still brings the song
        if let l = try? await Tube.link(rick.id).0 {
            let bad = Link(url: l.url.replacingOccurrences(of: "&ip=[^&]*", with: "&ip=203.0.113.7", options: .regularExpression), size: l.size, rate: l.rate, till: l.till, agent: l.agent, road: l.road, from: l.from, face: l.face)
            let a = try? await Wire.send(URL(string: bad.url)!, bad.road, head: ["User-Agent": bad.agent, "Range": "bytes=0-99"]); say("   a link for another address: \(a?.code ?? 0)")
            Tube.pretend(rick.id, bad); t = Date(); Jobs.shared.get(rick); _ = await until(40) { Jobs.shared.going == 0 }; ok(Jobs.shared.job(rick.id)?.state == .done, String(format: "refused with 403 at first, there all the same after %.2f s", Date().timeIntervalSince(t))); Jobs.shared.delete(rick.id)
        }
        // one YouTube doesn't give
        Jobs.shared.get(Song(id: "aaaaaaaaaaa", name: "No such song", artist: "Nobody")); ok(await until(25) { if case .wrong = Jobs.shared.job("aaaaaaaaaaa")?.state { return true }; return false }, "a song that isn't there says so: \(row(0, s).who.text ?? "")"); shot("9-wrong", s); Jobs.shared.delete("aaaaaaaaaaa")
        // ten at once, over one line each, over four each, and as Diver decides
        if let l = Tube.ready(rick.id) {
            for round in 0 ..< 2 { for f in [1, 2, 4, nil] as [Int?] {
                Tube.force = f; let t = Date(); for n in 0 ..< 10 { var x = rick; x.id = "TEN\(round)\(f ?? 9)0000\(10 + n)"; Tube.pretend(x.id, l); Jobs.shared.get(x) }
                _ = await until(60) { Jobs.shared.going == 0 }; say(String(format: "   ten at once, %@: %.2f s", f.map { "\($0) lines each" } ?? "as Diver decides", Date().timeIntervalSince(t))); for j in Jobs.shared.all { Jobs.shared.delete(j.song.id) }
            } }
            for f in [1, 2, 4, nil] as [Int?] { Tube.force = f; let u = FileManager.default.temporaryDirectory.appendingPathComponent("o.part"); var a: [Double] = []; for _ in 0 ..< 8 { Tube.pretend(rick.id, l); let t = Date(); _ = try? await Tube.fetch(rick.id, to: u, part: { _ in }); a.append(Date().timeIntervalSince(t)) }; a.sort(); say(String(format: "   one alone, %@: %.2f s, slowest %.2f s", f.map { "\($0) lines" } ?? "as Diver decides", a[4], a[7])) }
            Tube.force = nil
        }
        // a long one: large, in pieces, stopped in the middle, and gone on with
        if let big = Tube.largest {
            func sum(_ u: URL) -> String { (try? Data(contentsOf: u, options: .mappedIfSafe)).map { SHA256.hash(data: $0).prefix(6).map { String(format: "%02x", $0) }.joined() } ?? "-" }
            let a = FileManager.default.temporaryDirectory.appendingPathComponent("a.part"), b = FileManager.default.temporaryDirectory.appendingPathComponent("b.part"), map = a.appendingPathExtension("map"); var seen = 0.0
            Tube.pretend("LONG0000001", big); t = Date(); let whole = try? await Tube.fetch("LONG0000001", to: b) { _ in }; let took = Date().timeIntervalSince(t); ok(whole?.size == big.size, String(format: "%.1f MB in %.2f s", Double(big.size) / 1048576, took))
            Tube.pretend("LONG0000001", big); let half = Task { try? await Tube.fetch("LONG0000001", to: a) { p in DispatchQueue.main.async { seen = p } } }; _ = await until(20) { seen > 0.35 }; half.cancel(); _ = await half.value
            let kept = FileManager.default.fileExists(atPath: map.path), at = seen; var first = -1.0; Tube.pretend("LONG0000001", big); let rest = try? await Tube.fetch("LONG0000001", to: a) { p in if first < 0 { first = p } }
            ok(rest != nil && sum(a) == sum(b), String(format: "stopped at %.0f%% (kept %d), went on at %.0f%%, the very same bytes %@", at * 100, kept ? 1 : 0, first * 100, sum(a))); ok(!FileManager.default.fileExists(atPath: map.path), "and tidied up")
            for f in [a, b] { try? FileManager.default.removeItem(at: f) }
            var x = rick; x.id = "LONG0000002"; x.art = "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"; x.name = "A long one"; x.secs = 36000; Tube.pretend(x.id, big); t = Date(); Jobs.shared.get(x); _ = await until(20) { (Jobs.shared.job(x.id)?.part ?? 0) > 0.15 }; shot("9b-long", s); say("   says: \(row(0, s).who.text ?? "-")")
            _ = await until(40) { Jobs.shared.going == 0 }; ok(Jobs.shared.job(x.id)?.state == .done, String(format: "a long one there after %.2f s, tags %.2f s", Date().timeIntervalSince(t), Jobs.shared.job(x.id)?.t.make ?? 0))
            if let f = Jobs.shared.job(x.id)?.file { let v = AVURLAsset(url: Jobs.folder.appendingPathComponent(f)); ok(abs(v.duration.seconds - 212) < 3 && v.commonMetadata.contains { $0.commonKey == .commonKeyArtwork }, String(format: "put together where it lay: %.1f s, with its cover", v.duration.seconds)) }; Jobs.shared.delete(x.id)
        } else { ok(false, "nothing long to try") }
        // shared from another app
        do {
            let c = ShareViewController(); c.text = "Look at this! https://www.youtube.com/watch?v=dQw4w9WgXcQ&feature=share"; c.den = URL(fileURLWithPath: NSHomeDirectory()); var how = ""; c.ended = { how = $0 }
            t = Date(); s.addChild(c); c.view.frame = s.view.bounds; s.view.addSubview(c.view); c.beginAppearanceTransition(true, animated: false); c.endAppearanceTransition(); c.didMove(toParent: s); await nap(0.55); shot("9c-share", s); _ = await until(30) { !c.tick.isHidden }; await nap(0.25); shot("9d-shared", s); let took = Date().timeIntervalSince(t); _ = await until(5) { !how.isEmpty }
            ok(how == "saved" && files.count == 1, String(format: "shared from another app: %@ in %.2f s, %@", how, took, files.first ?? "-")); c.view.removeFromSuperview(); c.removeFromParent()
            Jobs.shared.back(); await nap(0.3); ok(Jobs.shared.job(rick.id)?.state == .done && s.shown.count == 1, "and Diver knows it when it opens"); Jobs.shared.delete(rick.id); ok(files.isEmpty, "and can delete it")
        }
        // twenty times in a row, to see whether one of them ever hangs
        do { var worst = 0.0, sum = 0.0, bad = 0; let f = FileManager.default.temporaryDirectory.appendingPathComponent("t.part"); for _ in 0 ..< 20 { Tube.forget(rick.id); let t = Date(); if (try? await Tube.fetch(rick.id, to: f, part: { _ in })) == nil { bad += 1 }; let d = Date().timeIntervalSince(t); worst = max(worst, d); sum += d }; ok(bad == 0 && worst < 7, String(format: "twenty in a row: %.2f s each, the slowest %.2f s, %d failed", sum / 20, worst, bad)) }
        // ten at once
        guard let l = Tube.ready(rick.id) else { ok(false, "no link"); return }
        t = Date(); for n in 0 ..< 10 { var x = rick; x.id = "TEST000000\(n)"; x.name = "Song \(n)"; x.art = ""; Tube.pretend(x.id, l); Jobs.shared.get(x) }
        await nap(0.25); shot("10-ten", s); ok(await until(60) { Jobs.shared.going == 0 }, String(format: "ten songs at once in %.2f s", Date().timeIntervalSince(t))); await nap(0.5); shot("11-ten-there", s)
        ok(files.count == 10, "\(files.count) files"); s.clear.sendActions(for: .touchUpInside); await nap(0.5); ok(s.shown.isEmpty && files.count == 10 && s.clear.isHidden, "Clear empties the list, all \(files.count) songs stay"); shot("12-cleared", s)
        Jobs.shared.get(Jobs.shared.all[0].song); await nap(0.4); ok(s.shown.count == 1 && Jobs.shared.going == 0, "asked again for one that is here: back in the list, not downloaded again")
    }
    @MainActor static func sound(_ f: String) async {
        let u = Jobs.folder.appendingPathComponent(f), a = AVURLAsset(url: u), m = a.commonMetadata; func s(_ k: AVMetadataKey) -> String { m.first { $0.commonKey == k }?.stringValue ?? "-" }
        let c = m.first { $0.commonKey == .commonKeyArtwork }?.dataValue.flatMap { UIImage(data: $0) }
        ok(abs(a.duration.seconds - 213) < 2 && a.isPlayable, String(format: "%@ is %.1f s long and plays", f, a.duration.seconds)); ok(s(.commonKeyTitle).contains("Never Gonna") && s(.commonKeyArtist).contains("Rick"), "tags: \(s(.commonKeyTitle)), \(s(.commonKeyArtist)), \(s(.commonKeyAlbumName))"); ok(c != nil && c!.size.width == c!.size.height && c!.size.width > 500, "cover \(Int(c?.size.width ?? 0))x\(Int(c?.size.height ?? 0))")
        if let p = try? AVAudioPlayer(contentsOf: u) { p.volume = 0; p.currentTime = 150; p.play(); await nap(0.8); ok(p.currentTime > 150.3 && abs(p.duration - 213) < 2, String(format: "jumps to 150 s and goes on: %.1f of %.1f", p.currentTime, p.duration)) } else { ok(false, "the player can't open it") }
    }
    /// Twelve songs, and then somebody closes Diver.
    @MainActor static func many(_ s: Screen) async {
        ok(s.shown.count == 1 && files.count == 10, "after a restart: \(s.shown.count) in the list, \(files.count) songs"); shot("1-restarted", s)
        guard let l = try? await Tube.link(rick.id).0 else { ok(false, "no link"); return }
        // tapped in the very moment Diver is being closed: four with a link, eight without
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            guard Jobs.shared.all.count < 12 else { return }
            for n in 0 ..< 12 { var x = rick; x.id = "MANY00000\(10 + n)"; x.name = "Away \(n)"; Tube.pretend(x.id, l); Jobs.shared.get(x) }
            say("closing with \(Jobs.shared.going) on their way")
        }
        say("GO"); _ = await until(60) { Jobs.shared.all.count > 12 && Jobs.shared.going == 0 }; ok(Jobs.shared.all.count > 12 && Jobs.shared.going == 0, "all twelve there"); ok(files.count == 22, "\(files.count) files, \(Jobs.shared.all.filter { if case .wrong = $0.state { return true }; return false }.count) wrong, app \(UIApplication.shared.applicationState == .background ? "closed" : "open")")
    }
    @MainActor static func again(_ s: Screen) async {
        if CommandLine.arguments.contains("-given") { return }
        ok(files.count == 22, "\(files.count) songs on the phone"); ok(Jobs.shared.going == 0 && s.shown.count == 13, "\(s.shown.count) in the list, \(Jobs.shared.going) on their way"); shot("1", s) }
}
