// The two-column grid of pins. Each picture is fetched at the width of its column, and only
// the cells on screen hold pictures; more pins are fetched when you near the end.

import UIKit

/// Two columns; each pin goes under the shorter one.
final class Masonry: UICollectionViewLayout {
    var height: (Int, CGFloat) -> CGFloat = { _, w in w }
    /// A full-width band above the grid (the pin's own picture and details, on a pin screen).
    var headerHeight: CGFloat = 0
    private var frames: [CGRect] = []
    private var header: CGRect = .zero
    private var total: CGFloat = 0
    static let gap: CGFloat = 10

    override func prepare() {
        guard let cv = collectionView else { return }
        let n = cv.numberOfItems(inSection: 0)
        let g = Masonry.gap
        let w = floor((cv.bounds.width - g * 3) / 2)
        header = CGRect(x: 0, y: 0, width: cv.bounds.width, height: headerHeight)
        let top = headerHeight + (headerHeight > 0 ? g : 0)
        var col: [CGFloat] = [top + g, top + g]
        frames = (0 ..< n).map { i in
            let c = col[0] <= col[1] ? 0 : 1
            let h = height(i, w)
            let f = CGRect(x: g + CGFloat(c) * (w + g), y: col[c], width: w, height: h)
            col[c] += h + g
            return f
        }
        total = max(max(col[0], col[1]), top)
    }

    override var collectionViewContentSize: CGSize { CGSize(width: collectionView?.bounds.width ?? 0, height: total) }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        var out = frames.enumerated().compactMap { i, f -> UICollectionViewLayoutAttributes? in
            guard f.intersects(rect) else { return nil }
            let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
            a.frame = f
            return a
        }
        if headerHeight > 0, header.intersects(rect), let h = layoutAttributesForSupplementaryView(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0)) {
            out.append(h)
        }
        return out
    }

    override func layoutAttributesForItem(at ip: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard frames.indices.contains(ip.item) else { return nil }
        let a = UICollectionViewLayoutAttributes(forCellWith: ip)
        a.frame = frames[ip.item]
        return a
    }

    override func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard headerHeight > 0 else { return nil }
        let a = UICollectionViewLayoutAttributes(forSupplementaryViewOfKind: elementKind, with: indexPath)
        a.frame = header
        return a
    }

    override func shouldInvalidateLayout(forBoundsChange b: CGRect) -> Bool { b.width != collectionView?.bounds.width }
}

final class PinCell: UICollectionViewCell {
    let picture = UIImageView()
    private let play = UILabel()
    private let shade = UIView()
    private let tick = UILabel()
    private var task: URLSessionDataTask?
    private var url: URL?

    /// Whether this grid is in multi-select mode (so a tap selects instead of opening). Drives the overlay.
    var selectable = false { didSet { refreshSelection() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.layer.cornerRadius = 16
        // Rounded + clipped corners force the GPU into an offscreen pass every single frame while
        // scrolling. The picture is static once loaded, so rasterize it: the rounded result is computed
        // once and cached as a bitmap, and scrolling just composites it. This is the corner-radius jank fix.
        picture.layer.shouldRasterize = true
        picture.layer.rasterizationScale = UIScreen.main.scale
        contentView.addSubview(picture)
        play.text = "▶"
        play.font = .systemFont(ofSize: 13)
        play.textColor = .white
        play.textAlignment = .center
        play.backgroundColor = UIColor(white: 0, alpha: 0.5)
        play.layer.cornerRadius = 13
        play.clipsToBounds = true
        play.isHidden = true
        picture.addSubview(play)
        shade.backgroundColor = UIColor(white: 0, alpha: 0.35)
        shade.layer.cornerRadius = 16
        shade.isHidden = true
        shade.isUserInteractionEnabled = false
        contentView.addSubview(shade)
        tick.text = "✓"
        tick.font = .systemFont(ofSize: 16, weight: .bold)
        tick.textColor = .white
        tick.textAlignment = .center
        tick.backgroundColor = Style.accent
        tick.layer.cornerRadius = 14
        tick.clipsToBounds = true
        tick.isHidden = true
        contentView.addSubview(tick)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Ticked in multi-select. Driven by the grid's own id set (not UICollectionView's transient
    /// selection), so a pick survives the reloadData that paging does — keep selecting as the grid grows.
    var chosen = false { didSet { refreshSelection() } }

    private func refreshSelection() {
        let on = selectable && chosen
        shade.isHidden = !on
        tick.isHidden = !on
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        picture.frame = contentView.bounds
        play.frame = CGRect(x: 8, y: contentView.bounds.height - 34, width: 26, height: 26)
        shade.frame = contentView.bounds
        tick.frame = CGRect(x: contentView.bounds.width - 36, y: 8, width: 28, height: 28)
    }

    func show(_ p: Pin, width: CGFloat) {
        task?.cancel()
        picture.image = nil
        picture.backgroundColor = p.color
        play.isHidden = !p.isVideo          // a ▶ marks video and idea-pin cells
        // grid thumbnails use Pinterest's small 236-wide picture: a quarter of the memory of the bigger
        // size and much faster. Falls back to an idea/video cover. The full picture loads when you open a pin.
        guard let (u, _) = p.gridImage("236x") else { return }
        url = u
        // grid thumbnails come from Pinterest's small 236-wide source, so decode at the device's RAM
        // budget (the same value the prefetcher uses, so a prefetched picture is exactly the one the cell wants).
        task = Images.load(u, px: Images.ramCapPx) { [weak self] img in
            guard let s = self, s.url == u else { return }
            s.picture.image = img
        }
        setNeedsLayout()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        task = nil
        url = nil
        picture.image = nil
        play.isHidden = true
        selectable = false
        chosen = false
        refreshSelection()
    }
}

class GridVC: UICollectionViewController {
    typealias Fetch = (_ bookmark: String?, _ done: @escaping (Result<([Pin], String?), APIError>) -> Void) -> Void

    private let fetch: Fetch
    private var pins: [Pin] = []
    private var bookmark: String?
    private var more = true
    private var loading = false
    private var generation = 0
    /// Pages in a row that brought no pins; after a few, stop asking.
    private var empty = 0
    /// Pictures being fetched ahead of the scroll, so cells are ready — already in memory — before they appear.
    private var prefetching: [IndexPath: URLSessionDataTask] = [:]
    private let note = UILabel()
    private let layout = Masonry()
    /// An optional band above the grid (the pin's own picture and details). Its height is measured
    /// from its own contents for the current width.
    var headerView: (UIView & GridHeader)?
    /// When set, long-pressing a pin here offers to remove it — only your own board feeds and saved
    /// pins set this. The label is how "remove" reads in this grid ("Remove from board" / "Unsave").
    var pinEditLabel: String?
    /// Whether the long-press menu also offers moving the pin to another board (board feeds).
    var pinEditAllowsMove = false

    /// Multi-select mode (entered from a pin's "Select" long-press action): tap pins to tick them, then
    /// Unsave or Move them all at once.
    private var selecting = false
    private var savedRight: UIBarButtonItem?
    private var savedTitle: String?
    private var bulkMoveItem: UIBarButtonItem?
    private var bulkRemoveItem: UIBarButtonItem?
    private var bulkSaveItem: UIBarButtonItem?
    private var bulkBoardItem: UIBarButtonItem?
    private var selectAllItem: UIBarButtonItem?
    private var savedLeft: UIBarButtonItem?
    private var bulkSaver: BoardArchive?
    /// Multi-select tracks chosen pins by id (not the collection view's transient selection), so a pick
    /// survives the reloadData that paging does — select as many as you like across the whole grid, no cap.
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
        layout.height = { [weak self] i, w in
            guard let p = self?.pins[i] else { return w }
            let ratio = min(max(p.gridImage("236x")?.1 ?? 1, 0.5), 2.2)
            return ceil(w * ratio)
        }
        collectionView.backgroundColor = .black
        collectionView.indicatorStyle = .white
        collectionView.alwaysBounceVertical = true
        collectionView.register(PinCell.self, forCellWithReuseIdentifier: "p")
        collectionView.prefetchDataSource = self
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
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if selecting { navigationController?.setToolbarHidden(false, animated: animated) }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if selecting { navigationController?.setToolbarHidden(true, animated: false) }   // don't leave it on the next screen
    }

    @objc func reload() {
        generation += 1
        bookmark = nil
        more = true
        loading = false
        empty = 0
        prefetching.values.forEach { $0.cancel() }   // the old pins' index paths no longer mean anything
        prefetching.removeAll()
        load(first: true)
    }

    private func load(first: Bool) {
        guard more, !loading else { return }
        loading = true
        if pins.isEmpty { note.text = "Loading…" }
        let gen = generation
        fetch(first ? nil : bookmark) { [weak self] r in
            guard let s = self, gen == s.generation else { return }
            s.loading = false
            s.collectionView.refreshControl?.endRefreshing()
            switch r {
            case .success(let (new, bm)):
                if first { s.pins = new } else { s.pins += new }
                s.empty = new.isEmpty ? s.empty + 1 : 0
                s.bookmark = bm
                s.more = bm != nil && s.empty < 3
                s.note.text = s.pins.isEmpty ? (s.more ? "Loading…" : "Nothing here.") : nil
                s.collectionView.reloadData()
                s.collectionView.layoutIfNeeded()
                s.fillScreen()
                if s.selecting { s.updateSelectionUI() }   // keep the "Select all" label right as pages arrive
            case .failure(let e):
                if first { s.pins = []; s.collectionView.reloadData() }
                s.more = false
                s.note.text = s.pins.isEmpty ? e.description : nil
            }
        }
    }

    /// Pinterest's first page can be short: keep going until the screen is full.
    private func fillScreen() {
        if more, collectionView.contentSize.height < collectionView.bounds.height * 1.5 { load(first: false) }
    }

    override func scrollViewDidScroll(_ s: UIScrollView) {
        if s.contentOffset.y + s.bounds.height * 2 > s.contentSize.height { load(first: false) }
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
        c.show(pins[ip.item], width: layout.layoutAttributesForItem(at: ip)?.frame.width ?? 150)
        return c
    }

    override func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        guard pins.indices.contains(ip.item) else { return }
        if selecting {
            cv.deselectItem(at: ip, animated: false)       // we track our own selection, so it survives paging
            let id = pins[ip.item].id
            if chosenIDs.contains(id) { chosenIDs.remove(id) } else { chosenIDs.insert(id) }
            (cv.cellForItem(at: ip) as? PinCell)?.chosen = chosenIDs.contains(id)
            updateSelectionUI()
            return
        }
        navigationController?.pushViewController(PinVC(pins[ip.item]), animated: true)
    }

    override func collectionView(_ cv: UICollectionView, didDeselectItemAt ip: IndexPath) {
        if selecting { updateSelectionUI() }
    }

    // MARK: editing your own pins — only when pinEditLabel is set (a board feed, or your saved pins)

    override func collectionView(_ cv: UICollectionView, contextMenuConfigurationForItemAt ip: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard pins.indices.contains(ip.item) else { return nil }
        let pin = pins[ip.item]
        let removeLabel = pinEditLabel
        let allowsMove = pinEditAllowsMove
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            var items: [UIAction] = []
            // Quick save straight from the grid — no need to open the pin first. Works on every grid.
            items.append(UIAction(title: pin.isVideo ? "Save video to Photos" : "Save to Photos", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                guard let self = self else { return }
                PhotoSaver.save(pin, from: self)
            })
            if Account.isSignedIn {
                items.append(UIAction(title: "Save to board…", image: UIImage(systemName: "rectangle.stack.badge.plus")) { _ in self?.saveToBoard(pin) })
            }
            items.append(UIAction(title: "Select", image: UIImage(systemName: "checkmark.circle")) { _ in self?.beginSelecting(with: pin) })
            if allowsMove {
                items.append(UIAction(title: "Move to another board…", image: UIImage(systemName: "folder")) { _ in self?.movePin(pin) })
            }
            if let removeLabel = removeLabel {
                items.append(UIAction(title: removeLabel, image: UIImage(systemName: "trash"), attributes: .destructive) { _ in self?.removePin(pin, label: removeLabel) })
            }
            return UIMenu(title: "", children: items)
        }
    }

    private func removePin(_ pin: Pin, label: String) {
        let a = UIAlertController(title: "\(label)?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: label, style: .destructive) { [weak self] _ in
            Pinterest.deletePin(pinID: pin.id) { err in
                guard let self = self else { return }
                if let err = err { self.toast("Couldn't remove — \(err)") } else { self.drop(pin) }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func movePin(_ pin: Pin) {
        let picker = BoardPickerVC(title: "Move to a board") { [weak self] board in
            guard let self = self, let board = board else { return }
            Pinterest.movePin(pinID: pin.id, toBoardID: board.id) { err in
                if let err = err { self.toast("Couldn't move — \(err)") }
                else { self.drop(pin); self.toast("Moved to \(board.name).") }
            }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    /// Repin onto a board you pick — a quick "Save to board" straight from the grid.
    private func saveToBoard(_ pin: Pin) {
        let picker = BoardPickerVC(title: "Save to a board") { [weak self] board in
            guard let self = self, let board = board else { return }
            Pinterest.save(pinID: pin.id, boardID: board.id) { err in
                self.toast(err == nil ? "Saved to \(board.name)." : "Couldn't save — \(err!)")
            }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    /// Drop a pin from the grid after it's unsaved or moved away, and update the empty note.
    private func drop(_ pin: Pin) {
        guard let idx = pins.firstIndex(where: { $0.id == pin.id }) else { return }
        pins.remove(at: idx)
        note.text = pins.isEmpty ? "Nothing here." : nil
        collectionView.reloadData()
    }

    private func toast(_ t: String) {
        let a = UIAlertController(title: t, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default))
        present(a, animated: true)
    }

    // MARK: bulk select — enter from a pin's long-press "Select", then act on many at once

    private func beginSelecting(with pin: Pin) {
        guard !selecting else { return }
        selecting = true
        savedRight = navigationItem.rightBarButtonItem
        savedLeft = navigationItem.leftBarButtonItem
        savedTitle = title
        chosenIDs = [pin.id]                            // start on the long-pressed pin; add as many as you like
        // The top bar carries only Done + Select all; the bulk actions live in a bottom toolbar, so a long
        // "147 selected" title can never crowd Save to board / Save to Photos off the edge (the old bug).
        navigationItem.rightBarButtonItems = [UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(endSelecting))]
        let all = UIBarButtonItem(title: "Select all", style: .plain, target: self, action: #selector(toggleSelectAll))
        selectAllItem = all
        navigationItem.leftBarButtonItem = all
        // Bottom toolbar: the bulk actions, evenly spread with room to breathe.
        func flex() -> UIBarButtonItem { UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil) }
        var bar: [UIBarButtonItem] = [flex()]
        if pinEditLabel != nil {                        // your own board feed / saved pins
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
        collectionView.reloadData()   // so visible cells pick up selectable + the tick
        updateSelectionUI()
    }

    @objc private func endSelecting() {
        selecting = false
        chosenIDs.removeAll()
        navigationItem.rightBarButtonItems = savedRight.map { [$0] }
        navigationItem.leftBarButtonItem = savedLeft       // bring the back button back
        title = savedTitle
        toolbarItems = nil
        navigationController?.setToolbarHidden(true, animated: true)
        bulkMoveItem = nil
        bulkRemoveItem = nil
        bulkSaveItem = nil
        bulkBoardItem = nil
        selectAllItem = nil
        collectionView.reloadData()
    }

    private func updateSelectionUI() {
        let n = chosenIDs.count
        title = n == 0 ? "Select pins" : "\(n) selected"
        bulkMoveItem?.isEnabled = n > 0
        bulkRemoveItem?.isEnabled = n > 0
        bulkSaveItem?.isEnabled = n > 0
        bulkBoardItem?.isEnabled = n > 0
        let allChosen = !pins.isEmpty && pins.allSatisfy { chosenIDs.contains($0.id) }
        selectAllItem?.title = allChosen ? "Select none" : "Select all"
    }

    private func selectedPins() -> [Pin] {
        pins.filter { chosenIDs.contains($0.id) }          // in grid order, however far you've scrolled
    }

    @objc private func bulkUnsave() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let label = pinEditLabel ?? "Remove"
        let a = UIAlertController(title: "\(label) \(chosen.count) pin\(chosen.count == 1 ? "" : "s")?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: label, style: .destructive) { [weak self] _ in
            self?.runBulk(chosen, verb: "removed") { pin, done in Pinterest.deletePin(pinID: pin.id, done: done) }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.popoverPresentationController?.barButtonItem = bulkRemoveItem
        present(a, animated: true)
    }

    @objc private func bulkMove() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let picker = BoardPickerVC(title: "Move \(chosen.count) to…") { [weak self] board in
            guard let self = self, let board = board else { return }
            self.runBulk(chosen, verb: "moved") { pin, done in Pinterest.movePin(pinID: pin.id, toBoardID: board.id, done: done) }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    /// Save the selected pins to Photos — the same fast parallel + batched engine as a whole-board download.
    @objc private func bulkSave() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let a = UIAlertController(title: "Saving \(chosen.count) to Photos", message: "Preparing…", preferredStyle: .alert)
        var stopped = false
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { [weak self] _ in stopped = true; self?.bulkSaver?.cancel() })
        present(a, animated: true)
        let arch = BoardArchive(pins: chosen, progress: { [weak a] msg in a?.message = msg }, done: { [weak self, weak a] summary in
            self?.bulkSaver = nil
            guard let self = self else { return }
            let show: () -> Void = { self.endSelecting(); self.toast(summary) }
            if stopped { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: show) }
            else { a?.dismiss(animated: true) { show() } }
        })
        bulkSaver = arch
        arch.start()
    }

    /// Select every pin loaded so far (or clear them, if all are already selected). Scrolling loads more,
    /// which you can keep adding — there's no limit.
    @objc private func toggleSelectAll() {
        let allChosen = !pins.isEmpty && pins.allSatisfy { chosenIDs.contains($0.id) }
        if allChosen { chosenIDs.removeAll() } else { for p in pins { chosenIDs.insert(p.id) } }
        for case let c as PinCell in collectionView.visibleCells {
            if let ip = collectionView.indexPath(for: c), pins.indices.contains(ip.item) {
                c.chosen = chosenIDs.contains(pins[ip.item].id)
            }
        }
        updateSelectionUI()
    }

    /// Save the selected pins onto a board you pick. They stay in this grid (it's a repin, not a move).
    @objc private func bulkSaveToBoard() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let picker = BoardPickerVC(title: "Save \(chosen.count) to…") { [weak self] board in
            guard let self = self, let board = board else { return }
            self.runBulkSave(chosen, toBoard: board)
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    private func runBulkSave(_ chosen: [Pin], toBoard board: Board) {
        let progress = UIAlertController(title: "Saving to \(board.name)", message: "0 of \(chosen.count)", preferredStyle: .alert)
        var stopped = false
        progress.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in stopped = true })
        present(progress, animated: true)
        var i = 0, ok = 0, fail = 0
        func done() {
            self.endSelecting()
            self.toast("Saved \(ok) to \(board.name)." + (fail > 0 ? " \(fail) couldn’t be saved." : ""))
        }
        func step() {
            if stopped { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { done() }; return }   // Stop already closed the sheet
            guard i < chosen.count else { progress.dismiss(animated: true) { done() }; return }
            let pin = chosen[i]; i += 1
            progress.message = "\(i) of \(chosen.count)"
            Pinterest.save(pinID: pin.id, boardID: board.id) { err in
                if err == nil { ok += 1 } else { fail += 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { step() }
            }
        }
        step()
    }

    /// Run a one-at-a-time action over the chosen pins (gentle on Pinterest), dropping each as it succeeds.
    private func runBulk(_ chosen: [Pin], verb: String, action: @escaping (Pin, @escaping (String?) -> Void) -> Void) {
        let progress = UIAlertController(title: "Working…", message: "0 of \(chosen.count)", preferredStyle: .alert)
        present(progress, animated: true)
        var i = 0, ok = 0, fail = 0
        func step() {
            guard i < chosen.count else {
                progress.dismiss(animated: true) { [weak self] in
                    self?.endSelecting()
                    self?.toast("\(ok) \(verb)." + (fail > 0 ? " \(fail) couldn’t be done." : ""))
                }
                return
            }
            let pin = chosen[i]; i += 1
            progress.message = "\(i) of \(chosen.count)"
            action(pin) { [weak self] err in
                if err == nil { ok += 1; self?.drop(pin) } else { fail += 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { step() }
            }
        }
        step()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        Images.forget()
    }
}

extension GridVC: UICollectionViewDataSourcePrefetching {
    /// Download and decode the pictures for cells about to scroll on, so they're already in memory by the
    /// time they appear — this is what turns "watch each tile pop in" into "it's just there". Uses the same
    /// per-cell size as the visible cell, so the warmed picture is the one the cell will ask for.
    func collectionView(_ cv: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        for ip in indexPaths where prefetching[ip] == nil && pins.indices.contains(ip.item) {
            guard let (u, _) = pins[ip.item].gridImage("236x") else { continue }
            prefetching[ip] = Images.load(u, px: Images.ramCapPx) { [weak self] _ in self?.prefetching[ip] = nil }
        }
    }

    /// Scrolled away before it was needed: stop the fetch so it doesn't crowd out the cells that are visible.
    func collectionView(_ cv: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for ip in indexPaths { prefetching[ip]?.cancel(); prefetching[ip] = nil }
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
