// Diver. Makes a proper song file out of what YouTube sends, without touching the sound.
//
// YouTube cuts a song into hundreds of small pieces, each with its own little table (a "fragmented" MP4). Players on old iPhones read
// the length of such a file wrongly, and there is no place in it for a cover. Here the pieces are laid one after another, one table is
// written for all of them, and the name, artist, album and cover go in. Every byte of sound stays the byte it was.
import Foundation

struct Tags { var name = "", artist = "", album = "", cover: Data? }

enum Box {
    struct Broken: Error { let what: String }
    /// A box inside the file: its four letters, where what is in it begins, and where it ends.
    struct Part { let kind: String, start: Int, body: Int, end: Int }

    static func parts(_ d: Data, _ from: Int, _ to: Int) throws -> [Part] {
        var a: [Part] = [], p = from
        while p + 8 <= to {
            var n = Int(d.u32(p)), head = 8
            if n == 1 { guard p + 16 <= to else { throw Broken(what: "a cut box") }; n = Int(d.u64(p + 8)); head = 16 } else if n == 0 { n = to - p }
            guard n >= head, p + n <= to else { throw Broken(what: "a cut file") }
            a.append(Part(kind: String(decoding: d[d.startIndex + p + 4 ..< d.startIndex + p + 8], as: UTF8.self), start: p, body: p + head, end: p + n))
            p += n
        }
        return a
    }

    /// `from` is the file as it came, `to` the finished song. A long one isn't copied: the pieces stay where they are, their little tables are
    /// crossed out, and the one table for all of them is written behind. Ten hours of sound take no more time or room than that.
    static func finish(_ from: URL, _ to: URL, _ tags: Tags) throws {
        let d = try Data(contentsOf: from, options: .mappedIfSafe)
        let top = try parts(d, 0, d.count), stay = d.count > 24 << 20
        guard let moov = top.first(where: { $0.kind == "moov" }) else { throw Broken(what: "no table") }
        let inside = try parts(d, moov.body, moov.end)
        guard let mvhd = inside.first(where: { $0.kind == "mvhd" }), let trak = inside.first(where: { $0.kind == "trak" }) else { throw Broken(what: "no sound in it") }
        let moofs = top.filter { $0.kind == "moof" }
        try? FileManager.default.removeItem(at: to)
        /// The long way: whatever isn't sound is crossed out, and the table goes behind it.
        func behind(_ m: Data) throws {
            let h = try FileHandle(forUpdating: from), free = Data("free".utf8)
            for x in top where ["moov", "moof", "sidx", "styp", "emsg", "prft"].contains(x.kind) { try h.seek(toOffset: UInt64(x.start + 4)); try h.write(contentsOf: free) }
            try h.seekToEnd(); try h.write(contentsOf: m); try h.close(); try FileManager.default.moveItem(at: from, to: to)
        }
        if stay, moofs.isEmpty {
            var m = Data(); for x in inside where x.kind != "udta" { m.append(d.cut(x.start, x.end)) }
            m.append(udta(tags)); try behind(box("moov", m)); return
        }
        var out: FileHandle!
        if !stay { guard FileManager.default.createFile(atPath: to.path, contents: nil) else { throw Broken(what: "can't write") }; out = try FileHandle(forWritingTo: to) }
        defer { try? out?.close() }

        if moofs.isEmpty {
            // already in one piece: the same file, its table moved to the end with the names in it
            var m = Data(); for x in inside where x.kind != "udta" { m.append(d.cut(x.start, x.end)) }
            m.append(udta(tags))
            for x in top { if x.kind == "moov" { out.write(box("free", Data(count: x.end - x.start - 8))) } else { out.write(d.cut(x.start, x.end)) } }
            out.write(box("moov", m)); return
        }

        // what is true for every piece unless it says otherwise
        var length = 1024, size = 0
        if let mvex = inside.first(where: { $0.kind == "mvex" }), let trex = try parts(d, mvex.body, mvex.end).first(where: { $0.kind == "trex" }) { length = Int(d.u32(trex.body + 12)); size = Int(d.u32(trex.body + 16)) }
        var sizes: [Int] = [], lengths: [(n: Int, l: Int)] = [], runs: [(Int, Int)] = [], whole = 0
        for f in moofs {
            for t in try parts(d, f.body, f.end) where t.kind == "traf" {
                let q = try parts(d, t.body, t.end)
                guard let h = q.first(where: { $0.kind == "tfhd" }) else { continue }
                let flags = d.u32(h.body) & 0xffffff
                var p = h.body + 8, base = f.start, l0 = length, s0 = size
                if flags & 1 != 0 { base = Int(d.u64(p)); p += 8 }
                if flags & 2 != 0 { p += 4 }
                if flags & 8 != 0 { l0 = Int(d.u32(p)); p += 4 }
                if flags & 0x10 != 0 { s0 = Int(d.u32(p)); p += 4 }
                var at = f.end + 8
                for r in q where r.kind == "trun" {
                    let g = d.u32(r.body) & 0xffffff, n = Int(d.u32(r.body + 4)); var p = r.body + 8
                    if g & 1 != 0 { at = base + Int(Int32(bitPattern: d.u32(p))); p += 4 }
                    if g & 4 != 0 { p += 4 }
                    let step = [0x100, 0x200, 0x400, 0x800].reduce(0) { $0 + (g & UInt32($1) != 0 ? 4 : 0) }
                    guard p + n * step <= r.end else { throw Broken(what: "a cut list") }
                    let first = at
                    for _ in 0 ..< n {
                        var l = l0, s = s0, k = p
                        if g & 0x100 != 0 { l = Int(d.u32(k)); k += 4 }
                        if g & 0x200 != 0 { s = Int(d.u32(k)) }
                        p += step; at += s; whole += l; sizes.append(s)
                        if let e = lengths.last, e.l == l { lengths[lengths.count - 1].n += 1 } else { lengths.append((1, l)) }
                    }
                    guard at <= d.count else { throw Broken(what: "the end is missing") }
                    if let e = runs.last, e.1 == first { runs[runs.count - 1].1 = at } else { runs.append((first, at)) }
                }
            }
        }
        guard !sizes.isEmpty else { throw Broken(what: "no sound in it") }

        // the one table for all of it
        let t = try parts(d, trak.body, trak.end)
        guard let mdia = t.first(where: { $0.kind == "mdia" }) else { throw Broken(what: "no sound in it") }
        let m = try parts(d, mdia.body, mdia.end)
        guard let mdhd = m.first(where: { $0.kind == "mdhd" }), let minf = m.first(where: { $0.kind == "minf" }) else { throw Broken(what: "no sound in it") }
        let n = try parts(d, minf.body, minf.end)
        guard let stbl = n.first(where: { $0.kind == "stbl" }), let stsd = try parts(d, stbl.body, stbl.end).first(where: { $0.kind == "stsd" }) else { throw Broken(what: "no sound in it") }
        let clock = Double(d.u32(mdhd.body + (d[d.startIndex + mdhd.body] == 1 ? 20 : 12))), film = Double(d.u32(mvhd.body + (d[d.startIndex + mvhd.body] == 1 ? 20 : 12)))
        let ftyp = box("ftyp", Data("M4A ".utf8) + be(0x200) + Data("M4A mp42isom".utf8))
        let sound = sizes.reduce(0, +), each = 43                                          // about a second in every chunk, so a player finds any place fast
        // where every second begins, and how many frames it has: one behind the other in a new file, or wherever its piece lies in the old one
        var seconds: [(at: Int, n: Int)] = [], k = 0, r = 0, at = stay ? runs[0].0 : 0
        while k < sizes.count {
            if stay, at >= runs[r].1, r + 1 < runs.count { r += 1; at = runs[r].0 }
            let first = at, end = min(k + each, sizes.count); var n = 0
            while k < end, !stay || at < runs[r].1 { at += sizes[k]; k += 1; n += 1 }
            if n == 0 { throw Broken(what: "a cut list") }
            seconds.append((first, n))
        }

        func table(_ first: Int) -> Data {
            var stts = List(0, lengths.count); for e in lengths { stts.add(e.n); stts.add(e.l) }
            var stsz = List(0, 0, sizes.count); stsz.b.reserveCapacity(sizes.count * 4 + 12); for s in sizes { stsz.add(s) }
            var stco = List(0, seconds.count), stsc = List(), lines = 0, last = -1; stco.b.reserveCapacity(seconds.count * 4 + 8)
            for (i, c) in seconds.enumerated() { stco.add(c.at + first); if c.n != last { stsc.add(i + 1); stsc.add(c.n); stsc.add(1); lines += 1; last = c.n } }
            let s = d.cut(stsd.start, stsd.end) + box("stts", stts.data) + box("stsc", List(0, lines).data + stsc.data) + box("stsz", stsz.data) + box("stco", stco.data)
            var mi = Data(); for x in n { mi += x.kind == "stbl" ? box("stbl", s) : d.cut(x.start, x.end) }
            var md = Data(); for x in m { md += x.kind == "minf" ? box("minf", mi) : x.kind == "mdhd" ? timed(d.cut(x.start, x.end), 16, 24, UInt64(whole)) : d.cut(x.start, x.end) }
            let long = UInt64((Double(whole) / clock * film).rounded())
            var tr = Data()
            for x in t where x.kind != "udta" { tr += x.kind == "mdia" ? box("mdia", md) : x.kind == "tkhd" ? timed(d.cut(x.start, x.end), 20, 28, long) : x.kind == "edts" ? edit(d, x, long, clock, film) : d.cut(x.start, x.end) }
            return box("moov", timed(d.cut(mvhd.start, mvhd.end), 16, 24, long) + box("trak", tr) + udta(tags))
        }
        if stay { try behind(table(0)); return }
        let size0 = table(0).count
        out.write(ftyp); out.write(table(ftyp.count + size0 + 8)); out.write(be(UInt32(sound + 8)) + Data("mdat".utf8))
        // a megabyte at a time, so an hour-long mix takes no more memory than a song
        for r in runs { var p = r.0; while p < r.1 { let e = min(p + 1 << 20, r.1); autorelease { out.write(d.cut(p, e)) }; p = e } }
    }

    /// Numbers in a row, the way the file wants them; quick, for there may be more than a million.
    private struct List { var b: [UInt8] = []; init(_ v: Int...) { for x in v { add(x) } }; mutating func add(_ v: Int) { let u = UInt32(truncatingIfNeeded: v); b.append(UInt8(u >> 24)); b.append(UInt8(u >> 16 & 255)); b.append(UInt8(u >> 8 & 255)); b.append(UInt8(u & 255)) }; var data: Data { Data(b) } }
    /// The length in a header, at one place in its short kind and at another in its long kind.
    private static func timed(_ h: Data, _ short: Int, _ long: Int, _ v: UInt64) -> Data {
        var h = h
        if h[8] == 1 { h.replaceSubrange(long + 8 ..< long + 16, with: be(UInt32(v >> 32)) + be(UInt32(v & 0xffffffff))) } else { h.replaceSubrange(short + 8 ..< short + 12, with: be(UInt32(min(v, 0xffffffff)))) }
        return h
    }
    /// The first moment of the sound is silence the encoder needs; the file says how much of it to pass over.
    private static func edit(_ d: Data, _ x: Part, _ long: UInt64, _ clock: Double, _ film: Double) -> Data {
        guard let l = try? parts(d, x.body, x.end).first(where: { $0.kind == "elst" }), d.u32(l.body + 4) == 1 else { return Data() }
        let one = d[d.startIndex + l.body] == 1, skip = one ? Int64(bitPattern: d.u64(l.body + 16)) : Int64(Int32(bitPattern: d.u32(l.body + 12)))
        guard skip > 0 else { return Data() }
        let left = max(Double(long) - Double(skip) / clock * film, 0)
        return box("edts", box("elst", be(0) + be(1) + be(UInt32(left)) + be(UInt32(skip)) + be(0x10000)))
    }
    private static func udta(_ t: Tags) -> Data {
        func item(_ k: [UInt8], _ kind: UInt32, _ v: Data) -> Data { v.isEmpty ? Data() : box(k, box("data", be(kind) + be(0) + v)) }
        let c: UInt8 = 0xa9
        var l = item([c] + Array("nam".utf8), 1, Data(t.name.utf8)) + item([c] + Array("ART".utf8), 1, Data(t.artist.utf8)) + item(Array("aART".utf8), 1, Data(t.artist.utf8)) + item([c] + Array("alb".utf8), 1, Data(t.album.utf8))
        if let p = t.cover, p.count > 4 { l += item(Array("covr".utf8), p[p.startIndex] == 0x89 ? 14 : 13, p) }
        let hdlr = box("hdlr", be(0) + be(0) + Data("mdirappl".utf8) + be(0) + be(0) + Data([0]))
        return box("udta", box("meta", be(0) + hdlr + box("ilst", l)))
    }
    private static func box(_ k: String, _ v: Data) -> Data { box(Array(k.utf8), v) }
    private static func box(_ k: [UInt8], _ v: Data) -> Data { be(UInt32(v.count + 8)) + Data(k) + v }
    private static func be(_ v: UInt32) -> Data { Data([UInt8(v >> 24), UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255)]) }
    private static func autorelease(_ f: () -> Void) {
        #if canImport(ObjectiveC)
        autoreleasepool(invoking: f)
        #else
        f()
        #endif
    }
}
private extension Data {
    func u32(_ p: Int) -> UInt32 { guard p >= 0, p + 4 <= count else { return 0 }; let i = startIndex + p; return UInt32(self[i]) << 24 | UInt32(self[i + 1]) << 16 | UInt32(self[i + 2]) << 8 | UInt32(self[i + 3]) }
    func u64(_ p: Int) -> UInt64 { UInt64(u32(p)) << 32 | UInt64(u32(p + 4)) }
    /// A piece of its own, counted from nought.
    func cut(_ a: Int, _ b: Int) -> Data { Data(self[startIndex + a ..< startIndex + b]) }
}
