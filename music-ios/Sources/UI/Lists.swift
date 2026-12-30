// Pearl. The header, the rows, and a page that is a list of songs.
import UIKit
import UniformTypeIdentifiers

/// The one header: a symbol on the left, a quiet name in the middle, a word or a symbol on the right.
class Bar: UIView {
    static let high: CGFloat = 60.6
    let title = Word(.caps)
    var start: UIView? { didSet { oldValue?.removeFromSuperview(); if let v = start { addSubview(v) } } }
    /// From the right edge inwards.
    var ends: [UIView] = [] { didSet { oldValue.forEach { $0.removeFromSuperview() }; ends.forEach { addSubview($0) }; setNeedsLayout() } }
    init(_ t: String = "") {
        super.init(frame: .zero)
        backgroundColor = .black
        title.textAlignment = .center
        addSubview(title)
        title.say(t.uppercased())
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let m = bounds.height - Bar.high / 2
        let s = title.size(bounds.width - 168)
        title.frame = CGRect(x: px((bounds.width - s.width) / 2), y: px(m - s.height / 2), width: s.width, height: s.height)
        start?.center = CGPoint(x: 24 - MarkTap.step + 24, y: px(m))
        var x = bounds.width
        for e in ends {
            if e is MarkTap { x -= 24 - MarkTap.step; e.frame.origin = CGPoint(x: x - 48, y: px(m - 24)); x -= 48 + 8 }
            else { let r = x == bounds.width ? x - 24 : x; (e as? WordTap)?.at(x: r, middle: m, right: true); x = r - e.bounds.width - 20 }
        }
    }
}

/// Song over artist, with the cover before them.
class SongCell: UITableViewCell {
    let art = UIImageView(frame: CGRect(x: 24, y: 11, width: 50, height: 50))
    let name = Word(.title), who = Word(.sub)
    private(set) var track: Track?
    var end: CGFloat { 0 }          // how much the right side needs
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .black; contentView.backgroundColor = .black
        selectionStyle = .none
        art.isOpaque = true
        for v in [art, name, who] as [UIView] { contentView.addSubview(v) }
        for w in [name, who] { w.backgroundColor = .black; w.isOpaque = true }
        isAccessibilityElement = true
        accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ t: Track) {
        name.say(t.name); who.say(t.who)
        accessibilityLabel = "\(t.name), \(t.who)"
        if track?.artKey == t.artKey, art.image != nil { track = t; return }
        track = t
        if let i = Art.ready(t) { art.image = i; return }
        art.image = nil
        Art.thumb(t) { [weak self] i in if self?.track?.artKey == t.artKey { self?.art.image = i } }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width - 90 - end
        name.frame = CGRect(x: 90, y: 15, width: w, height: 20)
        who.frame = CGRect(x: 90, y: 39, width: w, height: 18)
    }
    override func setHighlighted(_ on: Bool, animated: Bool) {
        guard on != isHighlighted else { return }
        super.setHighlighted(on, animated: false)
        UIView.animate(withDuration: on ? 0.05 : 0.28, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.contentView.alpha = on ? 0.58 : 1 }
    }
}

/// The row everyone knows: its length at the end, or what it is doing.
final class RowCell: SongCell {
    enum Tail: Equatable { case time, playing, plus, check }
    private let time = Word(.rowTime), said = Word(.sub13, "Playing")
    private var mark: Mark?
    private var tail = Tail.time, on = false
    override var end: CGFloat { tail == .time ? time.bounds.width + 36 : tail == .playing ? said.bounds.width + 40 : 55 }
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        contentView.addSubview(time)
        said.isHidden = true
        contentView.addSubview(said)
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ t: Track, playing: Bool, tail: Tail = .time) {
        show(t)
        self.tail = tail; on = playing
        time.isHidden = tail != .time; said.isHidden = tail != .playing
        if tail == .time { time.say(Names.clock(t.secs)); time.bounds.size = time.size() } else { said.bounds.size = said.size() }
        if tail == .plus || tail == .check {
            let g: Glyph = tail == .plus ? .plus : .check
            if mark == nil { mark = Mark(g); contentView.addSubview(mark!) }
            mark!.isHidden = false
            mark!.turn(g, tail == .plus ? Ink.mute : Ink.accent)
        } else { mark?.isHidden = true }
        accessibilityValue = tail == .check ? "In Up next" : tail == .plus ? "Not in Up next" : playing ? "Playing now" : Names.clock(t.secs)
        paint(0)
        setNeedsLayout()
    }
    func paint(_ secs: Double) {
        time.tint(on ? Ink.accent : Ink.dim, over: secs)
        said.tint(Ink.accent, over: secs)
        if tail == .check { mark?.color = Ink.accent }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let r = contentView.bounds.width - 24
        time.frame.origin = CGPoint(x: px(r - time.bounds.width), y: px(36 - time.bounds.height / 2))
        said.frame.origin = CGPoint(x: px(r - said.bounds.width), y: px(36 - said.bounds.height / 2))
        if let m = mark { m.center = CGPoint(x: r - m.bounds.width / 2, y: 36) }
    }
}

/// A song you can carry: a handle where the length was, and a way out to either side.
final class MoveCell: SongCell {
    private let grip = Mark(.grip, Ink.dim)
    let close = MarkTap(.close, "Remove", Ink.mute)
    var remove: (() -> Void)?
    private var out: Word?, pan: UIPanGestureRecognizer?, slide: Spring!
    override var end: CGFloat { close.isHidden ? 60 : 60 + 44 }
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        contentView.addSubview(grip); contentView.addSubview(close)
        close.go = { [weak self] in self?.remove?() }
        slide = Spring { [weak self] x in self?.contentView.frame.origin.x = x }
        let p = UIPanGestureRecognizer(target: self, action: #selector(swiped(_:)))
        p.delegate = self
        addGestureRecognizer(p)
        pan = p
        accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Remove") { [weak self] _ in self?.remove?(); return true }]
    }
    required init?(coder: NSCoder) { fatalError() }
    override func prepareForReuse() { super.prepareForReuse(); slide.snap(0); out?.isHidden = true }
    override func layoutSubviews() {
        let x = slide.x
        super.layoutSubviews()
        contentView.frame.origin.x = x
        grip.center = CGPoint(x: contentView.bounds.width - 24 - 6.3, y: 36)
        close.center = CGPoint(x: contentView.bounds.width - 60 - 16, y: 36)
    }
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === pan, close.isHidden else { return g !== pan && super.gestureRecognizerShouldBegin(g) }
        let v = pan!.velocity(in: self)
        return abs(v.x) > abs(v.y) * 1.2 && pan!.location(in: self).x < bounds.width - 60
    }
    @objc private func swiped(_ g: UIPanGestureRecognizer) {
        let x = g.translation(in: self).x, w = bounds.width
        switch g.state {
        case .began, .changed:
            if out == nil { out = Word(.act.with(Ink.dim), "Remove"); insertSubview(out!, at: 0) }
            let s = out!.size()
            out!.isHidden = false
            out!.frame = CGRect(x: x > 0 ? 24 : px(w - 24 - s.width), y: px(36 - s.height / 2), width: s.width, height: s.height)
            slide.snap(x)
        case .ended where abs(x) > w * 0.45 || (abs(g.velocity(in: self).x) > 900 && abs(x) > 40 && g.velocity(in: self).x * x > 0):
            Tick.hold()
            slide.go(x > 0 ? w : -w, 1, 500, velocity: g.velocity(in: self).x) { [weak self] in self?.remove?() }
        default:
            slide.go(0, 0.85, 420) { [weak self] in self?.out?.isHidden = true }
        }
    }
}

/// Lets a finger carry a row by its handle, in a table whose rows are MoveCells.
final class Carrier: NSObject, UIGestureRecognizerDelegate {
    private weak var table: UITableView?
    private let section: Int, move: (Int, Int) -> Void, drop: () -> Void
    private var at: IndexPath?, shot: UIView?, lift: CGFloat = 0, link: CADisplayLink?, finger: CGFloat = 0
    init(_ t: UITableView, section: Int, move: @escaping (Int, Int) -> Void, drop: @escaping () -> Void = {}) {
        table = t; self.section = section; self.move = move; self.drop = drop
        super.init()
        let g = UILongPressGestureRecognizer(target: self, action: #selector(run(_:)))
        g.minimumPressDuration = 0; g.delegate = self
        t.addGestureRecognizer(g)
    }
    var busy: Bool { at != nil }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool {
        guard let table = table, !busy else { return false }
        let p = t.location(in: table)
        guard p.x > table.bounds.width - 60, let i = table.indexPathForRow(at: p), i.section == section else { return false }
        return table.cellForRow(at: i) is MoveCell
    }
    @objc private func run(_ g: UILongPressGestureRecognizer) {
        guard let table = table else { return }
        let p = g.location(in: table)
        switch g.state {
        case .began:
            guard let i = table.indexPathForRow(at: p), let c = table.cellForRow(at: i), let s = c.contentView.snapshotView(afterScreenUpdates: false) else { return }
            Tick.hold()
            at = i; lift = c.center.y - p.y; finger = p.y - table.contentOffset.y
            let v = UIView(frame: c.frame); v.backgroundColor = Ink.lift
            s.frame = v.bounds; v.addSubview(s); shot = v
            table.addSubview(v)
            c.isHidden = true
            UIView.animate(withDuration: 0.2) { v.transform = CGAffineTransform(scaleX: 1.02, y: 1.02) }
            link = CADisplayLink(target: self, selector: #selector(near)); link?.add(to: .main, forMode: .common)
        case .changed:
            finger = p.y - table.contentOffset.y
            follow(p.y)
        default:
            link?.invalidate(); link = nil
            guard let i = at, let v = shot else { at = nil; return }
            Tick.tick()
            UIView.animate(withDuration: 0.22, animations: { v.transform = .identity; v.frame = table.rectForRow(at: i) }) { _ in
                table.cellForRow(at: i)?.isHidden = false
                v.removeFromSuperview()
                self.at = nil; self.shot = nil
                self.drop()
            }
        }
    }
    private func follow(_ y: CGFloat) {
        guard let table = table, let i = at, let v = shot else { return }
        v.center.y = y + lift
        table.bringSubviewToFront(v)
        guard let to = table.indexPathForRow(at: CGPoint(x: 10, y: v.center.y)), to.section == section, to != i else { return }
        Tick.tick()
        move(i.row, to.row)
        table.moveRow(at: i, to: to)
        at = to
        table.cellForRow(at: to)?.isHidden = true
    }
    /// Held near an edge, the list moves along.
    @objc private func near() {
        guard let table = table, at != nil else { return }
        let top = table.adjustedContentInset.top + 40, low = table.bounds.height - 90
        let d: CGFloat = finger < top ? -5 : finger > low ? 5 : 0
        if d == 0 { return }
        let y = clamp(table.contentOffset.y + d, -table.adjustedContentInset.top, max(-table.adjustedContentInset.top, table.contentSize.height - table.bounds.height + table.adjustedContentInset.bottom))
        if y != table.contentOffset.y { table.contentOffset.y = y; follow(finger + y) }
    }
}

/// A calm empty page: a headline, one line of help, and at most two things to do.
final class Quiet: UIView {
    private let title: Word, body: Word, acts: [WordTap]
    private let gap: CGFloat
    init(_ t: String, _ b: String, gap: CGFloat = 24, _ acts: [WordTap] = []) {
        title = Word(.big, t, lines: 0); body = Word(.body, b, lines: 0); self.acts = acts; self.gap = gap
        super.init(frame: .zero)
        ([title, body] + acts).forEach { addSubview($0) }
    }
    required init?(coder: NSCoder) { fatalError() }
    /// Lays itself out and says how tall it is.
    @discardableResult func fit(_ w: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        if !title.said.isEmpty { let s = title.size(w - 48); title.frame = CGRect(x: 24 - title.style.air(title.said).0, y: 0, width: s.width, height: s.height); y = s.height + 10 }
        let b = body.size(min(w - 48, 340))
        body.frame = CGRect(x: 24, y: y, width: b.width, height: b.height); y += b.height
        var x: CGFloat = 24
        if !acts.isEmpty { y += 14 }
        for a in acts { a.at(x: x, middle: y + a.bounds.height / 2); x += a.bounds.width + gap }
        y += acts.first?.bounds.height ?? 0
        bounds.size = CGSize(width: w, height: y)
        return y
    }
}

/// A page whose header leaves with the list and comes back as soon as you scroll up. It moves with the finger, and never stops halfway.
class Page: UIView, UITableViewDataSource, UITableViewDelegate, UITableViewDataSourcePrefetching {
    unowned let root: Root
    let bar: Bar, table = UITableView(frame: .zero, style: .plain)
    private let clock = UIView()          // the status bar keeps its black ground
    private var shift: CGFloat = 0, last: CGFloat = 0, keys: CGFloat = 0
    /// What the strip at the bottom needs; pages over the player have none.
    var strip: CGFloat { root.deck.stripRoom }

    init(_ root: Root, _ bar: Bar) {
        self.root = root; self.bar = bar
        super.init(frame: root.view.bounds)
        backgroundColor = .black
        table.backgroundColor = .black
        table.separatorStyle = .none
        table.indicatorStyle = .white
        table.rowHeight = 72; table.estimatedRowHeight = 0
        table.contentInsetAdjustmentBehavior = .never
        table.keyboardDismissMode = .onDrag
        table.dataSource = self; table.delegate = self; table.prefetchDataSource = self
        if #available(iOS 15, *) { table.sectionHeaderTopPadding = 0 }
        table.register(RowCell.self, forCellReuseIdentifier: "row")
        table.register(MoveCell.self, forCellReuseIdentifier: "move")
        clock.backgroundColor = .black
        for v in [table, bar, clock] as [UIView] { addSubview(v) }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.4
        table.addGestureRecognizer(hold)
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(playing), name: Player.changed, object: nil)
        n.addObserver(self, selector: #selector(tinted), name: Ink.accentChanged, object: nil)
        n.addObserver(self, selector: #selector(library), name: Library.changed, object: nil)
        n.addObserver(self, selector: #selector(typing(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    var top: CGFloat { root.topInset }
    override func layoutSubviews() {
        super.layoutSubviews()
        if table.frame != bounds { table.frame = bounds }
        bar.frame = CGRect(x: 0, y: shift, width: bounds.width, height: top + Bar.high)
        clock.frame = CGRect(x: 0, y: 0, width: bounds.width, height: top)
        insets()
    }
    func insets() {
        let i = UIEdgeInsets(top: top + Bar.high + 3, left: 0, bottom: max(strip + 8, keys), right: 0)
        if table.contentInset == i { return }
        let first = table.contentInset == .zero
        table.contentInset = i
        table.verticalScrollIndicatorInsets = UIEdgeInsets(top: top + 8, left: 0, bottom: max(strip, keys), right: 0)
        if first { table.contentOffset.y = -i.top }
        last = table.contentOffset.y
    }
    func toTop() { table.contentOffset.y = -table.contentInset.top; settle(0, false) }

    // ---------- songs ----------

    /// The songs on this page, the list a tapped one plays from.
    var songs: [Track] = []
    @objc func library() {}
    func tapped(_ t: Track, _ i: IndexPath) { Tick.start(); Player.shared.play(t, from: songs) }
    func tail(_ t: Track) -> RowCell.Tail { .time }
    @objc func playing() { table.visibleCells.forEach { if let c = $0 as? RowCell, let t = c.track { c.show(t, playing: t == Player.shared.current, tail: tail(t)) } }; insets() }
    @objc private func tinted() { table.visibleCells.forEach { ($0 as? RowCell)?.paint(0.7) } }

    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { songs.count }
    func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "row", for: i) as! RowCell, s = songs[i.row]
        c.show(s, playing: s == Player.shared.current, tail: tail(s))
        return c
    }
    func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: false)
        if songs.indices.contains(i.row) { tapped(songs[i.row], i) }
    }
    func tableView(_ t: UITableView, prefetchRowsAt p: [IndexPath]) { for i in p where songs.indices.contains(i.row) { Art.thumb(songs[i.row]) { _ in } } }
    @objc private func held(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: table)
        guard g.state == .began, let i = table.indexPathForRow(at: p), let c = table.cellForRow(at: i) as? SongCell, let t = c.track else { return }
        if c is MoveCell, p.x > table.bounds.width - 60 { return }
        Tick.hold()
        table.panGestureRecognizer.isEnabled = false; table.panGestureRecognizer.isEnabled = true
        c.setHighlighted(false, animated: true)
        endEditing(true)
        root.panels.show(.song(t))
    }

    // ---------- the header that tucks itself away ----------

    func scrollViewDidScroll(_ s: UIScrollView) {
        let y = s.contentOffset.y, up = s.contentInset.top, end = max(-up, s.contentSize.height - s.bounds.height + s.contentInset.bottom)
        defer { last = y }
        if y <= -up { if shift != 0 { put(0) }; return }
        if y >= end || last >= end || !(s.isTracking || s.isDecelerating || s.isDragging) { return }
        put(clamp(shift - (y - last), -Bar.high, 0))
    }
    private func put(_ v: CGFloat) { shift = v; bar.frame.origin.y = v }
    func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate d: Bool) { if !d { rest() } }
    func scrollViewDidEndDecelerating(_ s: UIScrollView) { rest() }
    private func rest() {
        if shift == 0 || shift == -Bar.high { return }
        settle(shift < -Bar.high / 2 && table.contentOffset.y > -table.contentInset.top + Bar.high ? -Bar.high : 0, true)
    }
    private func settle(_ to: CGFloat, _ smooth: Bool) {
        if !smooth { put(to); return }
        shift = to
        UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]) { self.bar.frame.origin.y = to }
    }
    func scrollViewShouldScrollToTop(_ s: UIScrollView) -> Bool { true }
    @objc private func typing(_ n: Notification) {
        guard window != nil, let f = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        keys = max(0, bounds.height - convert(f, from: nil).minY)
        insets()
    }

    // ---------- when there is nothing ----------

    private var note: Quiet?
    /// Words under the header, where the first song would be.
    func quiet(_ q: Quiet?, inset: CGFloat = 33) {
        note?.removeFromSuperview(); note = q
        guard let q = q else { return }
        q.fit(bounds.width)
        q.frame.origin = CGPoint(x: 0, y: inset)
        table.addSubview(q)
    }
    func arrived() {}
}

// ---------- the home: just the songs ----------

final class HomePage: Page {
    private let count = Word(.meta)
    private var words: Quiet?
    init(_ root: Root) {
        super.init(root, Bar())
        let search = WordTap("Search", pad: UIEdgeInsets(top: 15, left: 0, bottom: 15, right: 0)) { [unowned root] in root.go(SearchPage(root)) }
        bar.ends = [MarkTap(.more, "More") { [unowned root] in root.panels.show(.menu) }, search]
        bar.addSubview(count)
        library()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.library() }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let s = count.size()
        count.frame = CGRect(x: px(24 - count.style.air(count.said).0), y: px(bar.bounds.height - Bar.high / 2 - s.height / 2), width: s.width, height: s.height)
        if let w = words { let h = w.fit(bounds.width); w.frame.origin = CGPoint(x: 0, y: bounds.height - 128 - h) }
    }
    @objc override func library() {
        let l = Library.shared
        let same = songs.count == l.tracks.count && zip(songs, l.tracks).allSatisfy { $0 === $1 }
        songs = l.tracks
        count.say(Names.songs(songs.count).uppercased())
        let none = songs.isEmpty && l.settled
        bar.isHidden = songs.isEmpty; table.isHidden = songs.isEmpty
        words?.removeFromSuperview(); words = nil
        if none {
            let w = Quiet("No music yet", "Put songs in the Pearl folder in Files, or choose the folders to look in.", gap: 28, [
                WordTap("Choose folders", .act.with(Ink.accent), pad: UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)) { [unowned root] in root.go(FoldersPage(root)) },
                WordTap("Look again", .act.with(Ink.mute), pad: UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)) { [unowned root] in Library.shared.scan { root.say(Library.shared.tracks.isEmpty ? "Nothing new yet" : "Found \(Names.songs(Library.shared.tracks.count))") } },
            ])
            words = w; addSubview(w)
        }
        if !same { table.reloadData() }
        setNeedsLayout()
    }
}

// ---------- loved ----------

final class LovedPage: Page {
    private var editing = false, carrier: Carrier?
    init(_ root: Root) {
        super.init(root, Bar("Loved"))
        bar.start = MarkTap(.back, "Back") { [unowned root] in root.back() }
        carrier = Carrier(table, section: 0) { [weak self] a, b in guard let s = self else { return }; s.songs.insert(s.songs.remove(at: a), at: b) }
        NotificationCenter.default.addObserver(self, selector: #selector(library), name: Library.lovedChanged, object: nil)
        library()
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc override func library() {
        if editing { return }
        songs = Library.shared.lovedTracks
        ends()
        table.reloadData()
        quiet(songs.isEmpty ? Quiet("", "Tap the heart in the player and the song lands here.") : nil, inset: 11)
    }
    private func ends() {
        bar.ends = songs.isEmpty ? [] : [WordTap(editing ? "Done" : "Edit", .act.with(editing ? Ink.accent : Ink.mute)) { [weak self] in self?.edit() }]
    }
    private func edit() {
        if editing { finish() } else { editing = true; ends(); table.reloadData() }
    }
    private func finish() { editing = false; Library.shared.reorderLoved(songs); library() }
    // leaving in the middle keeps the new order
    override func willMove(toWindow w: UIWindow?) { super.willMove(toWindow: w); if w == nil, editing { editing = false; Library.shared.reorderLoved(songs) } }
    override func tapped(_ t: Track, _ i: IndexPath) { if !editing { super.tapped(t, i) } }
    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        if !editing { return super.tableView(t, cellForRowAt: i) }
        let c = t.dequeueReusableCell(withIdentifier: "move", for: i) as! MoveCell, s = songs[i.row]
        c.show(s); c.close.isHidden = false; c.setNeedsLayout()
        c.remove = { [weak self] in
            guard let me = self, let n = me.songs.firstIndex(of: s) else { return }
            me.songs.remove(at: n)
            t.deleteRows(at: [IndexPath(row: n, section: 0)], with: .fade)
            if me.songs.isEmpty { me.finish() }
        }
        return c
    }
}

// ---------- search ----------

/// A header you type in: a symbol, the words, and one word at the end.
final class SearchBar: Bar, UITextFieldDelegate {
    let field = UITextField()
    var typed: ((String) -> Void)?
    init() {
        super.init()
        var a = Style.big.attributes()
        field.defaultTextAttributes = a
        a[.foregroundColor] = Ink.off
        field.attributedPlaceholder = NSAttributedString(string: "Search", attributes: a)
        field.tintColor = Ink.accent
        field.returnKeyType = .search
        field.autocorrectionType = .no; field.spellCheckingType = .no; field.autocapitalizationType = .none
        field.keyboardAppearance = .dark
        field.delegate = self
        field.accessibilityLabel = "Search"
        field.addTarget(self, action: #selector(changed), for: .editingChanged)
        addSubview(field)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        field.frame = CGRect(x: 64.5, y: bounds.height - Bar.high + 8, width: bounds.width - 64.5 - 86, height: Bar.high - 16)
    }
    @objc private func changed() { typed?(field.text ?? "") }
    func textFieldShouldReturn(_ f: UITextField) -> Bool { f.resignFirstResponder(); return true }
}

class SearchPage: Page {
    fileprivate let find: SearchBar
    private var later: DispatchWorkItem?, asked = 0
    fileprivate var empty: [Track] { [] }
    init(_ root: Root) {
        find = SearchBar()
        super.init(root, find)
        find.start = MarkTap(.back, "Back") { [weak self] in self?.leave() }
        find.typed = { [weak self] q in self?.ask(q) }
        dress("")
        songs = empty
    }
    required init?(coder: NSCoder) { fatalError() }
    fileprivate func leave() { find.field.resignFirstResponder(); root.back() }
    fileprivate func dress(_ q: String) {
        find.ends = q.isEmpty ? [] : [WordTap("Clear", .act.with(Ink.mute)) { [weak self] in self?.find.field.text = ""; self?.ask("") }]
    }
    override func arrived() { find.field.becomeFirstResponder() }
    @objc override func library() { ask(find.field.text ?? "") }
    func ask(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespaces)
        dress(raw)
        later?.cancel(); asked += 1
        if q.isEmpty { answer(q, empty); return }
        let mine = asked, all = Library.shared.tracks
        let w = DispatchWorkItem { [weak self] in
            let f = Search.run(q, in: all)
            DispatchQueue.main.async { if self?.asked == mine { self?.answer(q, f) } }
        }
        later = w
        // one at a time and in order: the words to search in are worked out once per song
        SearchPage.desk.asyncAfter(deadline: .now() + 0.09, execute: w)
    }
    private static let desk = DispatchQueue(label: "pearl.search", qos: .userInitiated)
    private func answer(_ q: String, _ f: [Track]) {
        songs = f
        quiet(!q.isEmpty && f.isEmpty ? Quiet("Nothing found", "No song or artist matches “\(q)”.") : nil)
        table.reloadData()
        toTop()
    }
    override func tapped(_ t: Track, _ i: IndexPath) { endEditing(true); super.tapped(t, i) }
}

/// Every song, with a plus. Type to narrow it down; tap to add, tap again to take it out.
final class AddPage: SearchPage {
    var close: () -> Void = {}
    override fileprivate var empty: [Track] { Library.shared.tracks }
    override var strip: CGFloat { 32 + root.view.safeAreaInsets.bottom }
    override fileprivate func leave() { find.field.resignFirstResponder(); close() }
    override fileprivate func dress(_ q: String) { if find.ends.isEmpty { find.ends = [WordTap("Done", .act.with(Ink.accent)) { [weak self] in self?.leave() }] } }
    override func arrived() {}
    override func tail(_ t: Track) -> RowCell.Tail { t == Player.shared.current ? .playing : Player.shared.queue.has(t) ? .check : .plus }
    override func tapped(_ t: Track, _ i: IndexPath) {
        let p = Player.shared
        if t == p.current { return }
        Tick.flip(!p.queue.has(t))
        if p.queue.has(t) { p.unpick(t) } else { p.pick(t) }
    }
}

// ---------- settings: few, honest, calm ----------

final class SetRow: Tap {
    private let title: Word, sub: Word?, value: Word
    init(_ t: String, _ s: String?, _ v: String, on: Bool = true, _ go: @escaping () -> Void) {
        title = Word(.setting, t); sub = s.map { Word(.sub13, $0, lines: 0) }
        value = Word(.sans("Medium", 16, -0.012, on ? .white : Ink.off), v)
        super.init(go)
        ([title, value] + (sub.map { [$0] } ?? [])).forEach { addSubview($0) }
        accessibilityLabel = [t, s].compactMap { $0 }.joined(separator: ", "); accessibilityValue = v
    }
    required init?(coder: NSCoder) { fatalError() }
    func fit(_ w: CGFloat) -> CGFloat {
        let v = value.size(), room = w - 48 - 20 - v.width
        let a = title.size(room), b = sub?.size(room) ?? .zero, tall = a.height + (sub == nil ? 0 : 3 + b.height)
        let h = max(72, ceil(tall) + 20)
        title.frame = CGRect(x: 24, y: px((h - tall) / 2), width: a.width, height: a.height)
        sub?.frame = CGRect(x: 24, y: title.frame.maxY + 3, width: b.width, height: b.height)
        value.frame = CGRect(x: w - 24 - v.width, y: px((h - v.height) / 2), width: v.width, height: v.height)
        bounds.size = CGSize(width: w, height: h)
        return h
    }
}

/// A page made of a few rows, not of songs.
class RowsPage: Page {
    private let box = UIView()
    init(_ root: Root, _ name: String) {
        super.init(root, Bar(name))
        bar.start = MarkTap(.back, "Back") { [unowned root] in root.back() }
        table.addSubview(box)
        table.dataSource = nil
        fill()
    }
    required init?(coder: NSCoder) { fatalError() }
    func rows() -> [UIView] { [] }
    func fill() {
        box.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 0
        for v in rows() {
            var h: CGFloat = 0
            if let r = v as? SetRow { h = r.fit(bounds.width); r.frame.origin = CGPoint(x: 0, y: y) }
            else if let w = v as? Word { let s = w.size(bounds.width - 48); y += 22; w.frame = CGRect(x: 24, y: y, width: s.width, height: s.height); h = s.height }
            box.addSubview(v)
            y += h
        }
        box.frame = CGRect(x: 0, y: 0, width: bounds.width, height: y + 24)
        table.contentSize = box.frame.size
    }
    override func layoutSubviews() { super.layoutSubviews(); if table.contentSize != box.frame.size { table.contentSize = box.frame.size } }
}

final class SettingsPage: RowsPage {
    init(_ root: Root) { super.init(root, "Settings") }
    required init?(coder: NSCoder) { fatalError() }
    override func rows() -> [UIView] {
        let names = Settings.folders.sorted { ($0 == Places.own ? "" : $0) < ($1 == Places.own ? "" : $1) }.map(Places.name)
        let folders = names.isEmpty ? "None chosen" : names.count > 3 ? "\(names[0]), \(names[1]) and \(names.count - 2) more" : names.joined(separator: ", ")
        func flip(_ t: String, _ s: String?, _ on: Bool, _ go: @escaping () -> Void) -> SetRow { SetRow(t, s, on ? "On" : "Off", on: on) { [weak self] in Tick.flip(!on); go(); self?.fill() } }
        return [
            SetRow("Folders", folders, "Edit", on: false) { [unowned root] in root.go(FoldersPage(root)) },
            flip("Battery saver", "The cover in a box on black", Settings.saver) { Settings.saver.toggle() },
            flip("Skip short files", "Under 30 seconds", Settings.skipShort) { Settings.skipShort.toggle() },
            flip("Look for new music on open", nil, Settings.lookOnOpen) { Settings.lookOnOpen.toggle() },
            flip("Previous starts the song again", "After the first three seconds", Settings.restart) { Settings.restart.toggle() },
            flip("Colour from the cover", "One tone from the artwork", Settings.colour) { [unowned root] in Settings.colour.toggle(); root.tint() },
            flip("Clean song names", "Only on screen. Files never change", Settings.clean) { Settings.clean.toggle() },
            SetRow("About", nil, Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", on: false) { [unowned root] in root.go(AboutPage(root)) },
            Word(.small, "Pearl never goes online.", lines: 0),
        ]
    }
    override func arrived() { fill() }
}

/// The lily, the name in chalk, and which Pearl this is.
final class AboutPage: Page {
    private let flower = Flower.view(), name = UIImageView(image: Flower.picture("name"))
    private let version = Word(.small, Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    init(_ root: Root) {
        super.init(root, Bar())
        bar.start = MarkTap(.back, "Back") { [unowned root] in root.back() }
        table.isHidden = true
        for v in [flower, name, version] as [UIView] { insertSubview(v, belowSubview: bar) }
        name.isAccessibilityElement = true; name.accessibilityLabel = "Pearl"; name.accessibilityTraits = .staticText
        bar.backgroundColor = .clear
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let low = bounds.height - max(strip, 24), f = Flower.size(bounds.size), i = name.image?.size ?? CGSize(width: 1, height: 1)
        let w: CGFloat = 220, h = w * i.height / i.width, gap: CGFloat = 46
        let y = max((low - 30 - f.height - gap - h) * 0.46, top + 24)
        flower.frame = CGRect(x: Flower.dot((bounds.width - f.width) / 2), y: Flower.dot(y), width: f.width, height: f.height)
        name.frame = CGRect(x: Flower.dot((bounds.width - w) / 2), y: Flower.dot(flower.frame.maxY + gap), width: w, height: h)
        version.spot(bounds.width / 2, low - 14, 0.5)
    }
}

final class FoldersPage: RowsPage, UIDocumentPickerDelegate {
    private var found = Library.shared.counted()
    init(_ root: Root) {
        super.init(root, "Folders")
        bar.ends = [WordTap("Add", .act.with(Ink.mute)) { [weak self] in self?.add() }]
        NotificationCenter.default.addObserver(self, selector: #selector(library), name: Library.searched, object: nil)
        // the first visit looks by itself, so there is something to choose from
        if Places.wide, Library.shared.look == nil, Library.shared.folders.isEmpty { Library.shared.searchPhone() }
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc override func library() { found = Library.shared.counted(); fill() }
    override func rows() -> [UIView] {
        let l = Library.shared, on = Settings.folders, look = l.look
        var out: [UIView] = []
        if Places.wide {
            let s: String
            if let k = look, k.running { s = k.of == 0 ? "Starting…" : "\(k.name), \(k.number) of \(k.of)" }
            else if let k = look { s = k.found > 0 ? "Found \(Names.count(k.found)) new \(k.found == 1 ? "song" : "songs")" : "Nothing new. \(Names.songs(l.folders.values.reduce(0, +))) on this iPhone" }
            else { s = "Goes through every folder to find music" }
            out.append(SetRow("Search the whole phone", s, look?.running == true ? "Stop" : "Search") { look?.running == true ? Library.shared.stopSearch() : Library.shared.searchPhone() })
        }
        func row(_ id: String, _ n: Int, _ sub: String) {
            let is_on = on.contains(id)
            out.append(SetRow(Places.name(id), sub, is_on ? "On" : "Off", on: is_on) { [weak self] in
                if is_on { Settings.folders.remove(id) } else { Settings.folders.insert(id) }
                self?.fill()
            })
        }
        row(Places.own, 0, Names.songs(Folders.inside(found, Places.own)) + " · iPhone")
        for (id, n) in Folders.show(found, on: on, own: Places.own) {
            let fresh = look?.fresh.contains { $0 == id || $0.hasPrefix(id + "/") } == true
            row(id, n, (fresh ? "New · " : "") + Names.songs(n) + " · " + Places.words(id).components(separatedBy: " / ").dropLast().joined(separator: " / "))
        }
        if !Places.wide { out.append(Word(.small, "Tap Add to choose a folder in Files. Pearl plays the songs from where they are.", lines: 0)) }
        if l.unplayable > 0 { out.append(Word(.small, "\(Names.songs(l.unplayable)) in a format this iPhone can’t play, such as Opus.", lines: 0)) }
        return out
    }
    private func add() {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        p.delegate = self
        p.overrideUserInterfaceStyle = .dark
        root.present(p, animated: true)
    }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt u: [URL]) {
        guard let f = u.first else { return }
        guard let id = Places.add(f) else { root.say("That folder can’t be opened"); return }
        Settings.folders.insert(id)
        fill()
        Library.shared.scan { [weak self] in self?.library(); self?.root.say("Added \(Places.name(id))") }
    }
}
