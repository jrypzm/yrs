// The two-column grid of pins, built to stay smooth on an iPhone 6s:
//   • the layout only does work for new pins (a new page is placed in microseconds; nothing already placed
//     is recomputed) and finds what's on screen by binary search;
//   • new pages are inserted, never reloaded, so cells on screen don't flash or redo their pictures;
//   • tiles are opaque bitmaps with their corners already drawn (see Pictures.swift), so scrolling only
//     moves finished pictures around;
//   • while you fling, tiles use Pinterest's small picture; once you slow down, the tiles on screen are swapped
//     for a sharp one that matches the iPhone's pixels;
//   • the next page is asked for well before you reach the end.

import UIKit

/// Two columns; each pin goes under the shorter one. Incremental: appending pins only places the new ones.
final class Masonry: UICollectionViewLayout {
    var ratio: (Int) -> Double = { _ in 1 }
    /// A full-width band above the grid (the pin's own picture and details, on a pin screen).
    var headerHeight: CGFloat = 0 { didSet { if headerHeight != oldValue { rebuild = true } } }
    static let gap: CGFloat = 10

    private var math = MasonryMath(width: 0)
    private var attrs: [UICollectionViewLayoutAttributes] = []
    private var rebuild = true

    func reset() { rebuild = true; invalidateLayout() }

    override func prepare() {
        guard let cv = collectionView else { return }
        let n = cv.numberOfSections > 0 ? cv.numberOfItems(inSection: 0) : 0
        let w = Double(cv.bounds.width)
        if rebuild || w != math.width || n < math.count {
            let top = Double(headerHeight) + (headerHeight > 0 ? Double(Masonry.gap) : 0)
            math = MasonryMath(width: w, gap: Double(Masonry.gap), columns: 2, top: top)
            attrs.removeAll(keepingCapacity: true)
            rebuild = false
        }
        guard n > math.count else { return }
        let from = math.count
        math.append(ratios: (from ..< n).map(ratio))
        for i in from ..< n {
            let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
            a.frame = math.frames[i]
            attrs.append(a)
        }
    }

    override var collectionViewContentSize: CGSize {
        CGSize(width: collectionView?.bounds.width ?? 0, height: max(CGFloat(math.height), headerHeight))
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        var out = math.visible(minY: Double(rect.minY), maxY: Double(rect.maxY)).compactMap { i -> UICollectionViewLayoutAttributes? in
            attrs.indices.contains(i) && attrs[i].frame.intersects(rect) ? attrs[i] : nil
        }
        if headerHeight > 0, rect.minY < headerHeight,
           let h = layoutAttributesForSupplementaryView(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0)) {
            out.append(h)
        }
        return out
    }

    override func layoutAttributesForItem(at ip: IndexPath) -> UICollectionViewLayoutAttributes? {
        attrs.indices.contains(ip.item) ? attrs[ip.item] : nil
    }

    override func layoutAttributesForSupplementaryView(ofKind kind: String, at ip: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard headerHeight > 0 else { return nil }
        let a = UICollectionViewLayoutAttributes(forSupplementaryViewOfKind: kind, with: ip)
        a.frame = CGRect(x: 0, y: 0, width: collectionView?.bounds.width ?? 0, height: headerHeight)
        return a
    }

    override func shouldInvalidateLayout(forBoundsChange b: CGRect) -> Bool { b.width != collectionView?.bounds.width }

    func frame(_ i: Int) -> CGRect? { attrs.indices.contains(i) ? attrs[i].frame : nil }
}

/// A small round badge (▶, ✓) drawn with a layer background: no clipping, no off-screen pass.
@MainActor
private func badge(_ text: String, size: CGFloat, font: UIFont, color: UIColor) -> UILabel {
    let l = UILabel()
    l.text = text
    l.font = font
    l.textColor = .white
    l.textAlignment = .center
    l.backgroundColor = .clear
    l.layer.backgroundColor = color.cgColor
    l.layer.cornerRadius = size / 2
    l.isHidden = true
    return l
}

final class PinCell: UICollectionViewCell {
    let picture = UIImageView()
    private let play = badge("▶", size: 26, font: .systemFont(ofSize: 13), color: UIColor(white: 0, alpha: 0.5))
    private let shade = UIView()
    private let tick = badge("✓", size: 28, font: .systemFont(ofSize: 16, weight: .bold), color: Style.accent)
    private var task: Task<Void, Never>?
    private var pin: Pin?
    private(set) var sharp = false

    /// Whether this grid is in multi-select mode (so a tap selects instead of opening). Drives the overlay.
    var selectable = false { didSet { refreshSelection() } }
    /// Ticked in multi-select (driven by the grid's own id set, so a pick survives paging).
    var chosen = false { didSet { refreshSelection() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        // the pin's colour shows, rounded, until its picture arrives (a layer colour, no clipping)
        contentView.layer.cornerRadius = 16
        picture.contentMode = .scaleToFill            // the bitmap is already the tile's exact size
        picture.isOpaque = true
        contentView.addSubview(picture)
        picture.addSubview(play)
        shade.layer.backgroundColor = UIColor(white: 0, alpha: 0.35).cgColor
        shade.layer.cornerRadius = 16
        shade.isHidden = true
        shade.isUserInteractionEnabled = false
        contentView.addSubview(shade)
        contentView.addSubview(tick)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refreshSelection() {
        let on = selectable && chosen
        shade.isHidden = !on
        tick.isHidden = !on
        accessibilityTraits = on ? [.button, .selected] : .button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = contentView.bounds
        picture.frame = b
        play.frame = CGRect(x: 8, y: b.height - 34, width: 26, height: 26)
        shade.frame = b
        tick.frame = CGRect(x: b.width - 36, y: 8, width: 28, height: 28)
    }

    static func request(_ p: Pin, size: CGSize, sharp: Bool) -> PictureRequest? {
        guard let pic = p.gridPicture(sharp: sharp), size.width > 0 else { return nil }
        return .tile(pic.url, size: size, corner: 16, scale: UIScreen.main.scale)
    }

    /// Shows the pin. A picture already in memory appears in this same frame; otherwise it loads in the background.
    func show(_ p: Pin, size: CGSize, sharp wantSharp: Bool) {
        task?.cancel()
        pin = p
        contentView.layer.backgroundColor = p.placeholder.cgColor
        play.isHidden = !p.isVideo
        accessibilityLabel = (p.isVideo ? "Video. " : "") + (p.title.isEmpty ? "Pin" : p.title)
        // a sharp copy already in memory always wins, even mid-fling
        if let r = PinCell.request(p, size: size, sharp: true), let img = Pictures.shared.cached(r) {
            picture.image = img; sharp = true; return
        }
        sharp = false
        picture.image = nil
        load(p, size: size, sharp: wantSharp)
    }

    /// Swap a small picture for the sharp one (when scrolling settles).
    func upgrade(size: CGSize) {
        guard let p = pin, !sharp, p.gridPicture(sharp: true)?.url != p.gridPicture(sharp: false)?.url || picture.image == nil else { return }
        load(p, size: size, sharp: true)
    }

    private func load(_ p: Pin, size: CGSize, sharp want: Bool) {
        guard let r = PinCell.request(p, size: size, sharp: want) else { return }
        if let img = Pictures.shared.cached(r) { picture.image = img; sharp = want; return }
        let id = p.id
        task?.cancel()
        task = Task { [weak self] in
            guard let img = await Pictures.shared.load(r), !Task.isCancelled, let self, self.pin?.id == id else { return }
            self.picture.image = img
            self.sharp = want
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        task = nil
        pin = nil
        picture.image = nil
        play.isHidden = true
        selectable = false
        chosen = false
    }
}

class GridVC: UICollectionViewController {
    typealias Fetch = (_ bookmark: String?) async throws -> Page<Pin>

    private let fetch: Fetch
    private(set) var pins: [Pin] = []
    private var ids = Set<String>()
    private var bookmark: String?
    private var more = true
    private var loading: Task<Void, Never>?
    private var generation = 0
    /// Pages in a row that brought no new pins; after a few, stop asking.
    private var empty = 0
    private var prefetching: [String: Task<Void, Never>] = [:]
    private let note = UILabel()
    private let layout = Masonry()
    /// Pins to show straight away while the first page loads (the home feed kept from last time).
    var seed: (() async -> [Pin])?
    private var showingSeed = false

    /// An optional band above the grid (the pin's own picture and details), measured for the current width.
    var headerView: (UIView & GridHeader)?
    /// When set, long-pressing a pin here offers to remove it (your board feeds and saved pins). The label is
    /// how "remove" reads in this grid ("Remove from board" / "Unsave").
    var pinEditLabel: String?
    /// Whether the long-press menu also offers moving the pin to another board (board feeds).
    var pinEditAllowsMove = false

    // scroll speed, for small-while-flinging / sharp-when-settled pictures
    private var lastY: CGFloat = 0
    private var lastT: CFTimeInterval = 0
    private var flinging = false

    // multi-select
    private var selecting = false
    private var savedRight: [UIBarButtonItem]?
    private var savedLeft: UIBarButtonItem?
    private var savedTitle: String?
    private var bulkMoveItem: UIBarButtonItem?
    private var bulkRemoveItem: UIBarButtonItem?
    private var bulkSaveItem: UIBarButtonItem?
    private var bulkBoardItem: UIBarButtonItem?
    private var selectAllItem: UIBarButtonItem?
    private var bulkSaver: BoardArchive?
    private var chosenIDs = Set<String>()

    init(_ title: String, fetch: @escaping Fetch) {
        self.fetch = fetch
        super.init(collectionViewLayout: layout)
        self.title = title
        navigationItem.backButtonDisplayMode = .minimal
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        layout.ratio = { [weak self] i in
            guard let s = self, s.pins.indices.contains(i) else { return 1 }
            return s.pins[i].ratio
        }
        collectionView.backgroundColor = .black
        collectionView.indicatorStyle = .white
        collectionView.alwaysBounceVertical = true
        collectionView.register(PinCell.self, forCellWithReuseIdentifier: "p")
        collectionView.prefetchDataSource = self
        collectionView.isPrefetchingEnabled = true
        if headerView != nil {
            collectionView.register(HeaderHost.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "h")
        }
        note.textColor = Style.dim
        note.font = .systemFont(ofSize: 15)
        note.numberOfLines = 0
        note.textAlignment = .center
        collectionView.backgroundView = note
        let r = UIRefreshControl()
        r.tintColor = .gray
        r.addTarget(self, action: #selector(reload), for: .valueChanged)
        collectionView.refreshControl = r
        if let seed {
            Task { [weak self] in
                let cached = await seed()
                guard let self, self.pins.isEmpty, !cached.isEmpty else { return }
                self.replace(with: cached)
                self.showingSeed = true
                Diag.homeFromCache = true
                Diag.markFirstPins()
            }
        }
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if selecting { navigationController?.setToolbarHidden(false, animated: animated) }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if selecting { navigationController?.setToolbarHidden(true, animated: false) }
    }

    @objc func reload() {
        generation += 1
        loading?.cancel()
        loading = nil
        bookmark = nil
        more = true
        empty = 0
        cancelPrefetches()
        load(first: true)
    }

    private func load(first: Bool) {
        guard more, loading == nil else { return }
        if pins.isEmpty { note.text = "Loading…" }
        let gen = generation
        let bm = first ? nil : bookmark
        loading = Task { [weak self] in
            let result: Result<Page<Pin>, Error>
            do { result = .success(try await self?.fetch(bm) ?? Page(items: [], next: nil)) } catch { result = .failure(error) }
            guard let self, gen == self.generation, !Task.isCancelled else { return }
            self.loading = nil
            self.collectionView.refreshControl?.endRefreshing()
            switch result {
            case .success(let page):
                if first {
                    self.replace(with: page.items)
                    self.showingSeed = false
                } else {
                    self.append(page.items)
                }
                self.bookmark = page.next
                self.more = page.next != nil && self.empty < 3
                self.note.text = self.pins.isEmpty ? (self.more ? "Loading…" : "Nothing here.") : nil
                if !self.pins.isEmpty { Diag.markFirstPins() }
                if self.selecting { self.updateSelectionUI() }
                self.keepAhead()
            case .failure(let e):
                if e is CancellationError { return }
                self.more = false
                if self.pins.isEmpty { self.note.text = describe(e) } else if first { self.flash(describe(e)) }
            }
        }
    }

    /// First page (or a pull to refresh): replace everything.
    private func replace(with list: [Pin]) {
        var seen = Set<String>()
        pins = list.filter { seen.insert($0.id).inserted }
        ids = seen
        empty = pins.isEmpty ? 1 : 0
        layout.reset()
        collectionView.reloadData()
    }

    /// A further page: insert only the new pins, leaving the ones on screen untouched.
    private func append(_ list: [Pin]) {
        let fresh = list.filter { ids.insert($0.id).inserted }
        empty = fresh.isEmpty ? empty + 1 : 0
        guard !fresh.isEmpty else { return }
        let start = pins.count
        pins += fresh
        let paths = (start ..< pins.count).map { IndexPath(item: $0, section: 0) }
        UIView.performWithoutAnimation {
            collectionView.performBatchUpdates { collectionView.insertItems(at: paths) }
        }
    }

    /// Keep about three screens of pins below what you can see, so the end never comes into view.
    private func keepAhead() {
        let cv = collectionView!
        let remaining = cv.contentSize.height - (cv.contentOffset.y + cv.bounds.height)
        if more, loading == nil, remaining < cv.bounds.height * 3 { load(first: false) }
    }

    override func scrollViewDidScroll(_ s: UIScrollView) {
        keepAhead()
        let now = CACurrentMediaTime()
        let dt = now - lastT
        if dt > 0.01 {
            let speed = abs(s.contentOffset.y - lastY) / CGFloat(dt)
            if speed > 2600 { flinging = true } else if flinging, speed < 900 { flinging = false; upgradeVisible() }
            lastY = s.contentOffset.y
            lastT = now
        }
    }

    override func scrollViewDidEndDecelerating(_ s: UIScrollView) { flinging = false; upgradeVisible() }
    override func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate d: Bool) { if !d { flinging = false; upgradeVisible() } }

    private func upgradeVisible() {
        for case let c as PinCell in collectionView.visibleCells where !c.sharp {
            guard let ip = collectionView.indexPath(for: c), let f = layout.frame(ip.item) else { continue }
            c.upgrade(size: f.size)
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard let h = headerView, collectionView.bounds.width > 0 else { return }
        let want = h.height(for: collectionView.bounds.width)
        if abs(layout.headerHeight - want) > 0.5 {
            layout.headerHeight = want
            layout.invalidateLayout()
        }
    }

    override func collectionView(_ cv: UICollectionView, viewForSupplementaryElementOfKind kind: String, at ip: IndexPath) -> UICollectionReusableView {
        let v = cv.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "h", for: ip) as! HeaderHost
        if let h = headerView { v.host(h) }
        return v
    }

    override func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { pins.count }

    override func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "p", for: ip) as! PinCell
        c.selectable = selecting
        c.chosen = selecting && chosenIDs.contains(pins[ip.item].id)
        c.show(pins[ip.item], size: layout.frame(ip.item)?.size ?? CGSize(width: 150, height: 150), sharp: !flinging)
        return c
    }

    override func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        guard pins.indices.contains(ip.item) else { return }
        if selecting {
            cv.deselectItem(at: ip, animated: false)
            let id = pins[ip.item].id
            if chosenIDs.contains(id) { chosenIDs.remove(id) } else { chosenIDs.insert(id) }
            (cv.cellForItem(at: ip) as? PinCell)?.chosen = chosenIDs.contains(id)
            updateSelectionUI()
            return
        }
        navigationController?.pushViewController(PinVC(pins[ip.item]), animated: true)
    }

    // MARK: long-press menu

    override func collectionView(_ cv: UICollectionView, contextMenuConfigurationForItemAt ip: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard pins.indices.contains(ip.item) else { return nil }
        let pin = pins[ip.item]
        let removeLabel = pinEditLabel
        let allowsMove = pinEditAllowsMove
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            var items: [UIAction] = []
            items.append(UIAction(title: pin.isVideo ? "Save video to Photos" : "Save to Photos", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                guard let self else { return }
                PhotoSaver.save(pin, from: self)
            })
            if Account.isSignedIn {
                items.append(UIAction(title: "Save to board…", image: UIImage(systemName: "rectangle.stack.badge.plus")) { _ in self?.saveToBoard(pin) })
            }
            items.append(UIAction(title: "Select", image: UIImage(systemName: "checkmark.circle")) { _ in self?.beginSelecting(with: pin) })
            if allowsMove {
                items.append(UIAction(title: "Move to another board…", image: UIImage(systemName: "folder")) { _ in self?.movePin(pin) })
            }
            if let removeLabel {
                items.append(UIAction(title: removeLabel, image: UIImage(systemName: "trash"), attributes: .destructive) { _ in self?.removePin(pin, label: removeLabel) })
            }
            return UIMenu(title: "", children: items)
        }
    }

    private func removePin(_ pin: Pin, label: String) {
        let a = UIAlertController(title: "\(label)?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: label, style: .destructive) { [weak self] _ in
            Task { [weak self] in
                do { try await API.deletePin(pin.id); self?.drop(pin) } catch { self?.flash("Couldn't remove — \(describe(error))") }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func movePin(_ pin: Pin) {
        let picker = BoardPickerVC(title: "Move to a board") { [weak self] board in
            guard let board else { return }
            Task { [weak self] in
                do { try await API.movePin(pin.id, to: board.id); self?.drop(pin); self?.flash("Moved to \(board.name).") }
                catch { self?.flash("Couldn't move — \(describe(error))") }
            }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    private func saveToBoard(_ pin: Pin) {
        let picker = BoardPickerVC(title: "Save to a board") { [weak self] board in
            guard let board else { return }
            Task { [weak self] in
                do { try await API.save(pin.id, to: board.id); self?.flash("Saved to \(board.name).") }
                catch { self?.flash("Couldn't save — \(describe(error))") }
            }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    /// Takes a pin out of the grid after it's unsaved or moved away.
    private func drop(_ pin: Pin) {
        guard let idx = pins.firstIndex(where: { $0.id == pin.id }) else { return }
        pins.remove(at: idx)
        ids.remove(pin.id)
        chosenIDs.remove(pin.id)
        note.text = pins.isEmpty ? "Nothing here." : nil
        layout.reset()
        collectionView.performBatchUpdates { collectionView.deleteItems(at: [IndexPath(item: idx, section: 0)]) }
    }

    // MARK: multi-select

    private func beginSelecting(with pin: Pin) {
        guard !selecting else { return }
        selecting = true
        savedRight = navigationItem.rightBarButtonItems
        savedLeft = navigationItem.leftBarButtonItem
        savedTitle = title
        chosenIDs = [pin.id]
        navigationItem.rightBarButtonItems = [UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(endSelecting))]
        let all = UIBarButtonItem(title: "Select all", style: .plain, target: self, action: #selector(toggleSelectAll))
        selectAllItem = all
        navigationItem.leftBarButtonItem = all
        func flex() -> UIBarButtonItem { UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil) }
        var bar: [UIBarButtonItem] = [flex()]
        if pinEditLabel != nil {
            let remove = UIBarButtonItem(image: UIImage(systemName: "trash"), style: .plain, target: self, action: #selector(bulkUnsave))
            remove.tintColor = Style.accent
            bulkRemoveItem = remove
            bar += [remove, flex()]
        }
        let save = UIBarButtonItem(title: "Save to Photos", style: .plain, target: self, action: #selector(bulkSave))
        save.tintColor = Style.accent
        bulkSaveItem = save
        bar += [save, flex()]
        if Account.isSignedIn {
            let board = UIBarButtonItem(title: "Save to board", style: .plain, target: self, action: #selector(bulkSaveToBoard))
            board.tintColor = Style.accent
            bulkBoardItem = board
            bar += [board, flex()]
        }
        if pinEditLabel != nil, pinEditAllowsMove {
            let move = UIBarButtonItem(image: UIImage(systemName: "folder"), style: .plain, target: self, action: #selector(bulkMove))
            move.tintColor = Style.accent
            bulkMoveItem = move
            bar += [move, flex()]
        }
        toolbarItems = bar
        navigationController?.setToolbarHidden(false, animated: true)
        refreshVisibleSelection()
        updateSelectionUI()
    }

    @objc private func endSelecting() {
        selecting = false
        chosenIDs.removeAll()
        navigationItem.rightBarButtonItems = savedRight
        navigationItem.leftBarButtonItem = savedLeft
        title = savedTitle
        toolbarItems = nil
        navigationController?.setToolbarHidden(true, animated: true)
        bulkMoveItem = nil; bulkRemoveItem = nil; bulkSaveItem = nil; bulkBoardItem = nil; selectAllItem = nil
        refreshVisibleSelection()
    }

    /// Updates the ticks on the cells on screen (no reload, so pictures stay put).
    private func refreshVisibleSelection() {
        for case let c as PinCell in collectionView.visibleCells {
            guard let ip = collectionView.indexPath(for: c), pins.indices.contains(ip.item) else { continue }
            c.selectable = selecting
            c.chosen = selecting && chosenIDs.contains(pins[ip.item].id)
        }
    }

    private func updateSelectionUI() {
        let n = chosenIDs.count
        title = n == 0 ? "Select pins" : "\(n) selected"
        for item in [bulkMoveItem, bulkRemoveItem, bulkSaveItem, bulkBoardItem] { item?.isEnabled = n > 0 }
        let allChosen = !pins.isEmpty && pins.allSatisfy { chosenIDs.contains($0.id) }
        selectAllItem?.title = allChosen ? "Select none" : "Select all"
    }

    private func selectedPins() -> [Pin] { pins.filter { chosenIDs.contains($0.id) } }

    @objc private func toggleSelectAll() {
        let allChosen = !pins.isEmpty && pins.allSatisfy { chosenIDs.contains($0.id) }
        if allChosen { chosenIDs.removeAll() } else { chosenIDs.formUnion(pins.map(\.id)) }
        refreshVisibleSelection()
        updateSelectionUI()
    }

    @objc private func bulkUnsave() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let label = pinEditLabel ?? "Remove"
        let a = UIAlertController(title: "\(label) \(chosen.count) pin\(chosen.count == 1 ? "" : "s")?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: label, style: .destructive) { [weak self] _ in
            self?.runBulk(chosen, verb: "removed", dropsPins: true) { try await API.deletePin($0.id) }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.popoverPresentationController?.barButtonItem = bulkRemoveItem
        present(a, animated: true)
    }

    @objc private func bulkMove() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let picker = BoardPickerVC(title: "Move \(chosen.count) to…") { [weak self] board in
            guard let board else { return }
            self?.runBulk(chosen, verb: "moved", dropsPins: true) { try await API.movePin($0.id, to: board.id) }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    @objc private func bulkSaveToBoard() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let picker = BoardPickerVC(title: "Save \(chosen.count) to…") { [weak self] board in
            guard let board else { return }
            self?.runBulk(chosen, verb: "saved to \(board.name)", dropsPins: false) { try await API.save($0.id, to: board.id) }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    /// Saves the selected pins to Photos with the same fast batched engine as a whole-board download.
    @objc private func bulkSave() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let a = UIAlertController(title: "Saving \(chosen.count) to Photos", message: "Preparing…", preferredStyle: .alert)
        var stopped = false
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { [weak self] _ in stopped = true; self?.bulkSaver?.cancel() })
        present(a, animated: true)
        let arch = BoardArchive(pins: chosen, progress: { [weak a] msg in a?.message = msg }, done: { [weak self, weak a] summary in
            self?.bulkSaver = nil
            guard let self else { return }
            let show: () -> Void = { self.endSelecting(); self.flash(summary) }
            if stopped { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: show) } else { a?.dismiss(animated: true) { show() } }
        })
        bulkSaver = arch
        arch.start()
    }

    /// One at a time (gentle on Pinterest), with a Stop button; pins that leave this grid are dropped as they go.
    private func runBulk(_ chosen: [Pin], verb: String, dropsPins: Bool, action: @escaping (Pin) async throws -> Void) {
        let progress = UIAlertController(title: "Working…", message: "0 of \(chosen.count)", preferredStyle: .alert)
        let job = Task { [weak self] in
            var ok = 0, fail = 0
            for (i, pin) in chosen.enumerated() {
                if Task.isCancelled { break }
                progress.message = "\(i + 1) of \(chosen.count)"
                do { try await action(pin); ok += 1; if dropsPins { self?.drop(pin) } } catch { fail += 1 }
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            let msg = "\(ok) \(verb)." + (fail > 0 ? " \(fail) couldn’t be done." : "")
            let finish = { self?.endSelecting(); self?.flash(msg) }
            if progress.presentingViewController != nil { progress.dismiss(animated: true, completion: finish) } else { finish() }
        }
        progress.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in job.cancel() })
        present(progress, animated: true)
    }

    private func cancelPrefetches() {
        prefetching.values.forEach { $0.cancel() }
        prefetching.removeAll()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        cancelPrefetches()
        Pictures.shared.forget()
    }
}

extension GridVC: UICollectionViewDataSourcePrefetching {
    /// Fetch and decode the pictures for tiles about to scroll on, at exactly the size the tile will ask for.
    func collectionView(_ cv: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let depth = Adapt.prefetchDepth
        for ip in indexPaths.prefix(depth) where pins.indices.contains(ip.item) {
            let p = pins[ip.item]
            guard prefetching[p.id] == nil, let f = layout.frame(ip.item),
                  let r = PinCell.request(p, size: f.size, sharp: !flinging) else { continue }
            let id = p.id
            prefetching[id] = Task { [weak self] in
                _ = await Pictures.shared.load(r)
                self?.prefetching[id] = nil
            }
        }
    }

    /// Scrolled away before it was needed: stop, so it doesn't crowd out the tiles on screen.
    func collectionView(_ cv: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for ip in indexPaths where pins.indices.contains(ip.item) {
            let id = pins[ip.item].id
            prefetching[id]?.cancel()
            prefetching[id] = nil
        }
    }
}

/// A header view for the grid knows how tall it needs to be at a given width.
protocol GridHeader: AnyObject {
    func height(for width: CGFloat) -> CGFloat
}

/// Holds the grid's header view and keeps it filling the header band.
final class HeaderHost: UICollectionReusableView {
    private weak var inner: UIView?

    func host(_ v: UIView) {
        guard inner !== v else { setNeedsLayout(); return }
        inner?.removeFromSuperview()
        addSubview(v)
        inner = v
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        inner?.frame = bounds
    }
}
