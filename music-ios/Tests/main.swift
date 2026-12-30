// Run on any computer: swiftc Sources/Core/*.swift Tests/main.swift -o /tmp/t && /tmp/t <folder with test songs>
import Foundation

var bad = 0, good = 0
func eq<T: Equatable>(_ want: T, _ got: T, _ what: String = "", line: Int = #line) {
    if want == got { good += 1 } else { bad += 1; print("line \(line) \(what): wanted \(want), got \(got)") }
}
let all = (0..<30).map { Track(id: "me:/\($0).flac", title: "Song \($0)") }
func n(_ t: [Track]) -> [Int] { t.map { x in all.firstIndex(of: x)! } }
func line(_ q: Queue) -> [Int] { n(q.items.map(\.track)) }

// names
func t(_ a: String, _ b: String = "") -> String { Names.title(a, b) }
eq("Elephant", t("Tame Impala - Elephant", "Tame Impala"))
eq("About You", t("The 1975 - About You (Official)", "The 1975"))
eq("Paper Moons", t("Paper Moons [Official Music Video]"))
eq("Tame Impala – Elephant", t("Tame Impala - Elephant", "TameImpalaVEVO"))
eq("Nafeesisboujee – Stephanie", t("Nafeesisboujee - Nafeesisboujee - Stephanie"))
eq("Aasa kooda – sai abhyankkar [Edit]", t("Aasa kooda - sai abhyankkar [Edit]", "AFORK"))
eq("“This Is Dexter” it’s", t("\"This Is Dexter\" it's"))
eq("Pearls", t("Pearls", "Sade")); eq("Twenty-One", t("Twenty-One")); eq("(Official Video)", t("(Official Video)")); eq("Sade -", t("Sade - ", "Sade"))
eq("SonySoundtracks", Names.artist("SonySoundtracksVEVO")); eq("Sade", Names.artist("Sade - Topic")); eq("VEVO", Names.artist("VEVO"))
eq("beyonces halo 2", Names.plain("Beyoncé’s  Halo (2)")); eq("ஆசை", Names.plain("ஆசை"))
eq("3:07", Names.clock(187.9)); eq("1:00:05", Names.clock(3605)); eq("0:00", Names.clock(.nan))
eq("1,204 songs", Names.songs(1204)); eq("1 song", Names.songs(1)); eq("1,234,567", Names.count(1234567))
eq("44.1 KHZ", Names.khz(44100)); eq("48 KHZ", Names.khz(48000))

var sg = Sign(); sg.step = .given; sg.writes = true; sg.picture = true; sg.left = 17; sg.when = 1_798_640_000
eq(sg, Sign(number: sg.number), "the widget's sign")

// the queue: the same story as the Android test
var q = Queue().start(all, 4)
eq([], n(q.picks)); eq(5, q.following(.all)); eq(4, q.following(.one)); eq(5, q.following(.one, skipping: true))
q = q.add(all[7]).add(all[20]).add(all[10])
eq([7, 20, 10], n(q.picks))
q = q.add(all[15], next: true); eq([15, 7, 20, 10], n(q.picks))
q = q.add(all[7]); eq([15, 20, 10, 7], n(q.picks), "again goes to the end")
q = q.remove(q.upcoming[0]); q = q.move(q.upcoming[2], q.upcoming[0]); eq([7, 20, 10], n(q.picks))
q = q.loop(); eq([4, 7, 20, 10], line(q)); eq(1, q.following(.off))
q = q.reached(1); eq([7, 20, 10, 4], line(q)); q = q.reached(1).reached(1).reached(1); eq([4, 7, 20, 10], line(q), "came round")
eq(4, q.rest!.anchor); eq(3, q.preceding(.off))
let note = Queue(note: q.note, Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) }))!
eq(q, note, "remembered in a round")
var u = q.reached(1).unloop(); eq(7, n([u.current!])[0]); eq([20, 10, 4], n(u.picks)); eq(5, line(u)[u.at + 4], "then the rest of the list")
u = u.clear(); eq([], n(u.picks)); eq(5, line(u)[u.at + 1])
var e = Queue().start(Array(all[0...2]), 1).add(all[9]).reached(2); eq(9, n([e.current!])[0]); e = e.reached(3); e = e.reached(0); eq([0, 1, 2], line(e), "picked once, not twice")
eq(nil, Queue().start(Array(all[0...2]), 2).following(.off)); eq(0, Queue().start(Array(all[0...2]), 2).following(.all)); eq(nil, Queue().following(.all))
// a song that is gone
var have = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) }); have["me:/4.flac"] = nil
var k = Queue().start(all, 4).add(all[7]).keeping(have); eq(true, k.lost); eq(7, n([k.queue.current!])[0], "the next one takes over")
k = Queue().start(all, 5).keeping(have); eq(false, k.lost); eq(5, n([k.queue.current!])[0]); eq(4, k.queue.at)
k = Queue().start([all[4]], 0).keeping(have); eq(true, k.lost); eq(true, k.queue.items.isEmpty)
k = Queue().start(all, 29).keeping(have.filter { $0.key != "me:/29.flac" }); eq(true, k.lost); eq(0, k.queue.at)
eq([Mode.all, .one, .off], [Mode.off.next, Mode.all.next, Mode.one.next])

// search and order
let lib = [Track(id: "me:/a", title: "Halo", artist: "Beyoncé"), Track(id: "me:/b", title: "Say My Name", artist: "Halo Kids"), Track(id: "me:/c", title: "The Halo Song", artist: "X", year: "1999"), Track(id: "me:/d", title: "Shalom", artist: "Halom", year: "2020")]
eq(["me:/a", "me:/c", "me:/b", "me:/d"], Search.run("halo", in: lib).map(\.id)); eq(["me:/a"], Search.run("beyonce HALO", in: lib).map(\.id)); eq([], Search.run("  ", in: lib).map(\.id))
eq(["me:/a", "me:/b", "me:/d", "me:/c"], Sort.title.order(lib, up: true).map(\.id)); eq("me:/d", Sort.year.order(lib, up: false)[0].id)
let back = Track.read(Track.write(lib + [Track(id: "app:x/ü.mp3", title: "a\nb", secs: 12.5, size: 9)])); eq(5, back.count); eq("a b", back[4].title); eq(12.5, back[4].secs); eq("ü", back[4].stem); eq("mp3", back[4].ext)

// folders
let found = ["me:/D": 3, "p:/Download/New": 5, "p:/Download": 3, "p:/Zed": 4]
eq(["p:/Download/New", "p:/Zed", "p:/Download"], Folders.show(found, on: [], own: "me:").map(\.0)); eq([8, 4], Folders.show(found, on: ["p:/Download"], own: "me:").map(\.1)); eq(3, Folders.inside(found, "me:"))

// colour
func col(_ c: [UInt32]) -> Colour.RGB { Colour.pick((0..<4096).flatMap { i -> [UInt8] in let v = c[i % c.count]; return [UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255), 255] }) }
let blue = col([0x0B4FA8, 0xFFFFFF]); eq(true, blue.b > blue.r && blue.b > blue.g); let red = col([0xB01818, 0]); eq(true, red.r > red.g + 0.2)
eq(true, col([0xFFFFFF, 0, 0x808080]) == Colour.silver)

// the glow: the cover untouched at the top, black at the bottom, and below it no two neighbours a visible step apart
let two = (0..<40_000).flatMap { i -> [UInt8] in i % 200 < 100 ? [0xE0, 0x30, 0x20, 255] : [16, 16, 16, 255] }
for (w, high, h) in [(750, 750, 1334), (900, 620, 1000)] {
    let g = Glow.melt(two, 200, w: w, high: high, h: h)
    func dot(_ x: Int, _ y: Int, _ c: Int) -> Int { Int(g[(y * w + x) * 4 + c]) }
    eq(true, abs(dot(w / 4, high / 4, 0) - 0xE0) <= 1); eq(true, abs(dot(w * 3 / 4, high / 4, 0) - 16) <= 1)
    eq(true, (0..<w).allSatisfy { dot($0, h - 1, 0) == 0 }); eq(true, dot(w / 5, high + (h - high) / 5, 0) > 2 * dot(w / 5, high + (h - high) / 5, 1))
    var steps = 0
    for y in high..<h { for x in 1..<w { for c in 0..<3 where abs(dot(x, y, c) - dot(x - 1, y, c)) > 3 { steps += 1 } } }
    eq(0, steps, "smooth")
}
// the widgets' picture: the cover at the top, black where the names are, even for a white cover
let white = [UInt8](repeating: 255, count: 40_000 * 4)
for (w, h, wide, name) in [(642, 296, true, 185), (642, 648, false, 480), (296, 296, false, 222)] {
    let g = Glow.card(white, 200, w: w, h: h, wide: wide)
    func row(_ y: Int) -> Int { Int(g[(y * w + w / 2) * 4]) }
    eq(true, row(h / 10) >= 253, "bright at the top"); eq(true, row(name) < 110, "dark behind the name: \(row(name))"); eq(0, row(h - 1), "black at the end")
    var up = 0; for y in (h / 10)..<h where row(y) > row(y - 1) + 3 { up += 1 }; eq(0, up, "never brighter on the way down")
}
// the note for the widgets
let began = Date(timeIntervalSince1970: 1_000_000), on = Show(name: "a", who: "b", key: "k", red: 1, green: 0, blue: 0, secs: 200, at: 50, stamp: began, playing: true)
eq(80, on.moment(began.addingTimeInterval(30))); eq(200, on.moment(began.addingTimeInterval(9999))); eq(0.4, on.part(began.addingTimeInterval(30)))
let beats = on.beats(began, most: 14); eq(14, beats.count); eq(began, beats[0]); eq(true, beats.last! < began.addingTimeInterval(150))
eq(1, on.beats(began.addingTimeInterval(148), most: 14).count, "nearly over"); eq(1, on.beats(began, most: 1).count); eq(5, on.beats(began.addingTimeInterval(130), most: 14).count, "never faster than every four seconds")
var off = on; off.playing = false; eq(50, off.moment(began.addingTimeInterval(500))); eq(1, off.beats(began, most: 14).count)
eq(on, try! JSONDecoder().decode(Show.self, from: JSONEncoder().encode(on)))
var endless = on; endless.secs = 0; eq(0, endless.part(began))

if CommandLine.arguments.count == 7 {      // raw cover, its side, width, height, "wide" or not, where to put it
    let a = CommandLine.arguments, d = [UInt8](try! Data(contentsOf: URL(fileURLWithPath: a[1])))
    try! Data(Glow.card(d, Int(a[2])!, w: Int(a[3])!, h: Int(a[4])!, wide: a[5] == "wide")).write(to: URL(fileURLWithPath: a[6])); exit(0)
}
if CommandLine.arguments.count == 6 {      // raw cover, its side, width, height, where to put it: for comparing with Android
    let a = CommandLine.arguments, d = [UInt8](try! Data(contentsOf: URL(fileURLWithPath: a[1]))), w = Int(a[3])!, h = Int(a[4])!
    let t = Date(); let o = Glow.melt(d, Int(a[2])!, w: w, high: min(w, Int((Double(h) * 0.62).rounded())), h: h)
    print(Int(Date().timeIntervalSince(t) * 1000), "ms"); try! Data(o).write(to: URL(fileURLWithPath: a[5])); exit(0)
}

// tags, from real files made by ffmpeg
if CommandLine.arguments.count > 1 {
    let d = CommandLine.arguments[1]
    for f in ["a.flac", "b.mp3", "c.mp3"] {
        guard let g = Tags.read(d + "/" + f, art: false) else { bad += 1; print("\(f): nothing read"); continue }
        eq("Ünï – Song", g.title, f); eq("Mara Vell", g.artist, f); eq("Slow Weather", g.album, f); eq(3, g.number, f); eq("2024", g.year, f)
        eq(true, Tags.read(d + "/" + f, art: true)?.art?.starts(with: [0xFF, 0xD8]) == true, f + " cover")
    }
    let g = Tags.read(d + "/a.flac", art: false)!; eq(2, Int(g.secs.rounded())); eq(44100, g.rate); eq(16, g.bits)
    eq(true, Tags.read(d + "/d.wav", art: false) == nil); eq(true, Tags.read(d + "/none", art: false) == nil)
}
print("\(good) right, \(bad) wrong"); exit(bad == 0 ? 0 : 1)
