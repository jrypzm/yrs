// Pearl. What plays, and in which order. The same rules as on Android.
import Foundation

/// A song in line. [picked] songs were put there by hand; the others are just the list that was playing.
struct Entry: Equatable { var track: Track; var picked: Bool }

enum Mode: Int {
    case all, one, off
    /// Off, then everything, then this song.
    var next: Mode { self == .off ? .all : self == .all ? .one : .off }
}

/// Usually: the list a song was started from, with the picked songs slipped in right after the one playing.
/// Going round (`rest` is set): only the playing song and the picked ones, the playing song always first.
/// The list that was playing waits in `rest` until the round is over.
struct Queue: Equatable {
    struct Rest: Equatable { var tracks: [Track]; var anchor: Int }
    var items: [Entry] = []
    var at = -1
    var rest: Rest?

    var loops: Bool { rest != nil }
    var current: Track? { items.indices.contains(at) ? items[at].track : nil }

    /// Places in `items` of the songs shown as Up next, in the order they will play.
    var upcoming: [Int] {
        if at < 0 { return [] }
        return loops ? items.indices.filter { $0 != at } : items.indices.dropFirst(at + 1).filter { items[$0].picked }
    }
    var picks: [Track] { upcoming.map { items[$0].track } }
    /// The list underneath, without anything picked.
    var base: [Track] { rest?.tracks ?? items.filter { !$0.picked }.map(\.track) }
    func has(_ t: Track) -> Bool { upcoming.contains { items[$0].track == t } }

    /// Another song from a list: the picked songs come along and stay right behind it.
    func start(_ list: [Track], _ index: Int) -> Queue {
        let t = list[index]
        if loops {
            // the song that only happened to be playing gives its place to the new one
            let stay = upcoming.map { items[$0] }.filter { $0.picked && $0.track != t }
            let leaving = items.indices.contains(at) && items[at].picked && items[at].track != t ? [items[at]] : []
            let asked = items.contains { $0.picked && $0.track == t }
            return Queue(items: [Entry(track: t, picked: asked)] + stay + leaving, at: 0, rest: Rest(tracks: list, anchor: index))
        }
        let keep = picks.filter { $0 != t }.map { Entry(track: $0, picked: true) }
        let plain = list.map { Entry(track: $0, picked: false) }
        return Queue(items: Array(plain[...index]) + keep + Array(plain[(index + 1)...]), at: index)
    }

    /// At the end of the picked songs, or right after the one playing when `next`.
    func add(_ t: Track, next: Bool = false) -> Queue {
        if at < 0 || current == t { return self }
        var q = self
        if let i = upcoming.first(where: { items[$0].track == t }) { q = q.remove(i) }
        q.items.insert(Entry(track: t, picked: true), at: next ? q.at + 1 : (q.upcoming.last ?? q.at) + 1)
        return q
    }

    func remove(_ i: Int) -> Queue {
        guard i != at, items.indices.contains(i) else { return self }
        var q = self
        q.items.remove(at: i)
        if i < at { q.at -= 1 }
        return q
    }

    func move(_ from: Int, _ to: Int) -> Queue {
        guard from != at, to != at, items.indices.contains(from), items.indices.contains(to) else { return self }
        var q = self
        q.items.insert(q.items.remove(at: from), at: to)
        return q
    }

    /// Only this song and the picked ones, round and round.
    func loop() -> Queue {
        if loops || at < 0 { return self }
        // the last song of the list that has played: that is where the list goes on afterwards
        let anchor = items[...at].filter { !$0.picked }.count - 1
        return Queue(items: [items[at]] + upcoming.map { items[$0] }, at: 0, rest: Rest(tracks: base, anchor: anchor))
    }

    /// Out of the round: what is still in line plays once more, then the list goes on where it was.
    func unloop() -> Queue {
        guard let rest = rest else { return self }
        guard let now = current else { return Queue() }
        let before = Array(rest.tracks.prefix(rest.anchor + 1))
        let onList = before.last == now
        let left = upcoming.map { Entry(track: items[$0].track, picked: true) }.filter { !onList || $0.track != now }
        let head = (onList ? Array(before.dropLast()) : before).map { Entry(track: $0, picked: false) }
        let tail = rest.tracks.dropFirst(rest.anchor + 1).map { Entry(track: $0, picked: false) }
        return Queue(items: head + [Entry(track: now, picked: !onList)] + left + tail, at: head.count)
    }

    func clear() -> Queue {
        var q = loops ? unloop() : self
        let drop = Set(q.upcoming)
        q.items = q.items.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
        return q
    }

    /// The music moved on to `index`. In a round, everything before it goes to the bottom.
    func reached(_ index: Int) -> Queue {
        guard items.indices.contains(index) else { return self }
        var q = self
        if loops { q.items = Array(items[index...]) + Array(items[..<index]); q.at = 0 }
        // round the end of a list set to Repeat: songs picked once do not come by a second time
        else if index == 0, at == items.count - 1, items.count > 2 {
            q.items = items.enumerated().filter { $0.offset == 0 || !$0.element.picked }.map(\.element); q.at = 0
        } else { q.at = index }
        return q
    }

    /// Where the music goes when a song ends by itself (`skipping` false) or when you skip.
    func following(_ mode: Mode, skipping: Bool = false) -> Int? {
        if at < 0 { return nil }
        if !skipping, !loops, mode == .one { return at }
        if loops { return items.count > 1 ? 1 : 0 }
        if at + 1 < items.count { return at + 1 }
        return mode == .off ? nil : 0
    }
    func preceding(_ mode: Mode) -> Int? {
        if at < 0 { return nil }
        if loops { return items.count - 1 }
        return at > 0 ? at - 1 : mode == .off ? nil : items.count - 1
    }

    /// Songs that are gone drop out; everything else keeps its place, and the songs are swapped for their newest version.
    /// The playing song leaving hands over to the one that came after it; `lost` says so.
    func keeping(_ have: [String: Track]) -> (queue: Queue, lost: Bool) {
        if items.isEmpty { return (self, false) }
        var q = Queue(), lost = true
        for (i, e) in items.enumerated() {
            if let t = have[e.track.id] {
                if i == at { q.at = q.items.count; lost = false } else if i > at, lost, q.at < 0 { q.at = q.items.count }
                q.items.append(Entry(track: t, picked: e.picked))
            }
        }
        if q.items.isEmpty { return (Queue(), true) }
        if q.at < 0 { q.at = 0 }
        if let r = rest {
            q.rest = Rest(tracks: r.tracks.compactMap { have[$0.id] }, anchor: r.tracks.prefix(r.anchor + 1).filter { have[$0.id] != nil }.count - 1)
            if q.at > 0 { q = q.reached(q.at) }
        }
        return (q, lost)
    }

    // ---------- remembered ----------

    var note: String {
        func ids(_ t: [Track]) -> String { t.map(\.id).joined(separator: "\n") }
        var s = "\(at) \(rest?.anchor ?? -1) \(rest == nil ? 0 : 1)\n" + items.map { ($0.picked ? "+" : "-") + $0.track.id }.joined(separator: "\n")
        if let r = rest { s += "\n\n" + ids(r.tracks) }
        return s
    }
    init(items: [Entry] = [], at: Int = -1, rest: Rest? = nil) { self.items = items; self.at = at; self.rest = rest }
    init?(note: String, _ have: [String: Track]) {
        let parts = note.components(separatedBy: "\n\n")
        var lines = parts[0].components(separatedBy: "\n")
        let head = lines.removeFirst().split(separator: " ").compactMap { Int($0) }
        guard head.count == 3 else { return nil }
        let old = Queue(
            items: lines.filter { !$0.isEmpty }.map { Entry(track: Track(id: String($0.dropFirst())), picked: $0.hasPrefix("+")) }, at: head[0],
            rest: head[2] == 1 ? Rest(tracks: parts.count > 1 ? parts[1].components(separatedBy: "\n").filter { !$0.isEmpty }.map { Track(id: $0) } : [], anchor: head[1]) : nil
        )
        guard old.items.indices.contains(old.at) else { return nil }
        self = old.keeping(have).queue
        if items.isEmpty { return nil }
    }
}
