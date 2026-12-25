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

/// Two to four columns; each pin goes under the shorter one. Incremental: appending pins only places the new ones.
final class Masonry: UICollectionViewLayout {
    var ratio: (Int) -> Double = { _ in 1 }
    /// A full-width band above the grid (the pin's own picture and details, on a pin screen).
    var headerHeight: CGFloat = 0 { didSet { if headerHeight != oldValue { rebuild = true } } }
    /// 2, 3 or 4 (pinch the grid, or Grid size in the ⋯ menu).
    var columns = 2 { didSet { if columns != oldValue { rebuild = true } } }
    static let gap: CGFloat = 10
    var gap: CGFloat { columns > 2 ? 6 : Masonry.gap }

    private var math = MasonryMath(width: 0)
    private var attrs: [UICollectionViewLayoutAttributes] = []
    private var rebuild = true

    func reset() { rebuild = true; invalidateLayout() }

    override func prepare() {
        guard let cv = collectionView else { return }
        let n = cv.numberOfSections > 0 ? cv.numberOfItems(inSection: 0) : 0
        let w = Double(cv.bounds.width)
        if rebuild || w != math.width || n < math.count {
            let top = Double(headerHeight) + (headerHeight > 0 ? Double(gap) : 0)
            math = MasonryMath(width: w, gap: Double(gap), columns: columns, top: top)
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
    private var carousel: Carousel?
    private let play = badge("▶", size: 26, font: .systemFont(ofSize: 13), color: UIColor(white: 0, alpha: 0.5))
    private let shade = UIView()
    private let tick = badge("✓", size: 28, font: .systemFont(ofSize: 16, weight: .bold), color: Style.accent)
    /// A small red dot: you've already saved this picture.
    private let savedDot = UIView()
    private var task: Task<Void, Never>?
    private(set) var pin: Pin?
    private(set) var sharp = false
    private var nudgeTimer: Timer?

    /// Whether this grid is in multi-select mode (so a tap selects instead of opening). Drives the overlay.
    var selectable = false { didSet { refreshSelection() } }
    /// Ticked in multi-select (driven by the grid's own id set, so a pick survives paging).
    var chosen = false { didSet { refreshSelection(animate: chosen && !oldValue) } }

    /// Tapping a multi-photo tile (the carousel takes the tap, so the grid is told here).
    var onTap: (() -> Void)?
    /// The photo you swiped to, remembered by the grid so it survives scrolling away and back.
    var onSlide: ((Int) -> Void)?
    /// Off while the grid uses its own double-tap recogniser (Settings › Double-tap to save in the grid).
    var carouselTaps = true { didSet { carousel?.tap.isEnabled = carouselTaps } }

    static let corner: CGFloat = 16

    override init(frame: CGRect) {
        super.init(frame: frame)
        // the pin's colour shows, rounded, until its picture arrives (a layer colour, no clipping)
        contentView.layer.cornerRadius = PinCell.corner
        contentView.layer.cornerCurve = .continuous
        picture.contentMode = .scaleToFill            // the bitmap is already the tile's exact size
        picture.isOpaque = true
        contentView.addSubview(picture)
        picture.addSubview(play)
        savedDot.layer.backgroundColor = Style.accent.cgColor
        savedDot.layer.cornerRadius = 5
        savedDot.layer.borderWidth = 1.5
        savedDot.layer.borderColor = UIColor.black.cgColor
        savedDot.isHidden = true
        savedDot.isUserInteractionEnabled = false
        contentView.addSubview(savedDot)
        shade.layer.backgroundColor = UIColor(white: 0, alpha: 0.35).cgColor
        shade.layer.cornerRadius = PinCell.corner
        shade.layer.cornerCurve = .continuous
        shade.isHidden = true
        shade.isUserInteractionEnabled = false
        contentView.addSubview(shade)
        contentView.addSubview(tick)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refreshSelection(animate: Bool = false) {
        let on = selectable && chosen
        shade.isHidden = !on
        tick.isHidden = !on
        var t: UIAccessibilityTraits = .button
        if on { t.insert(.selected) }
        if pin?.isGallery == true { t.insert(.adjustable) }
        accessibilityTraits = t
        if on, animate, !Feel.reducedMotion {
            tick.transform = CGAffineTransform(scaleX: 0.4, y: 0.4)
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: []) { self.tick.transform = .identity }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = contentView.bounds
        picture.frame = b
        carousel?.frame = b
        play.frame = CGRect(x: 8, y: b.height - 34, width: 26, height: 26)
        shade.frame = b
        tick.frame = CGRect(x: b.width - 36, y: 8, width: 28, height: 28)
        savedDot.frame = CGRect(x: 8, y: 8, width: 10, height: 10)
    }

    static func request(_ p: Pin, size: CGSize, sharp: Bool) -> PictureRequest? {
        guard let pic = p.gridPicture(sharp: sharp), size.width > 0 else { return nil }
        return .tile(pic.url, size: size, corner: corner, scale: UIScreen.main.scale)
    }

    /// The picture on screen right now (for the zoom into the pin page).
    var heroImage: UIImage? { carousel?.isHidden == false ? (carousel?.currentImage ?? picture.image) : picture.image }
    var slide: Int { carousel?.isHidden == false ? (carousel?.page ?? 0) : 0 }

    /// Shows the pin. A picture already in memory appears in this same frame; otherwise it loads in the background
    /// and fades in over the pin's own colour.
    func show(_ p: Pin, size: CGSize, sharp wantSharp: Bool, slide: Int = 0, saved: Bool = false) {
        task?.cancel()
        pin = p
        contentView.layer.backgroundColor = p.placeholder.cgColor
        play.isHidden = !p.isVideo
        savedDot.isHidden = !saved
        var label = (p.isVideo ? "Video. " : "") + (p.title.isEmpty ? "Pin" : p.title)
        if p.isGallery { label += ". \(p.slides.count) photos, swipe up or down to change" }
        if saved { label += ". Saved" }
        accessibilityLabel = label
        refreshSelection()
        if p.isGallery {
            let c = carousel ?? makeCarousel()
            c.isHidden = false
            picture.isHidden = true
            picture.image = nil
            c.frame = CGRect(origin: .zero, size: size)
            c.show(p.thumbs, page: slide, corner: PinCell.corner)
            sharp = true
            accessibilityValue = "Photo \(c.page + 1) of \(p.slides.count)"
            scheduleNudge(for: p.id)
            return
        }
        carousel?.isHidden = true
        carousel?.clear()
        picture.isHidden = false
        accessibilityValue = nil
        // a sharp copy already in memory always wins, even mid-fling
        if let r = PinCell.request(p, size: size, sharp: true), let img = Pictures.shared.cached(r) {
            picture.image = img; sharp = true; return
        }
        sharp = false
        picture.image = nil
        load(p, size: size, sharp: wantSharp)
    }

    private func makeCarousel() -> Carousel {
        let c = Carousel()
        c.isAccessibilityElement = false
        c.tap.isEnabled = carouselTaps
        c.onTap = { [weak self] in self?.onTap?() }
        c.onPage = { [weak self] i in
            guard let self, let p = self.pin else { return }
            self.accessibilityValue = "Photo \(i + 1) of \(p.slides.count)"
            self.onSlide?(i)
        }
        contentView.insertSubview(c, aboveSubview: picture)
        carousel = c
        return c
    }

    /// Once ever, a multi-photo tile that stays on screen slides a little to show it can be swiped.
    private func scheduleNudge(for id: String) {
        nudgeTimer?.invalidate()
        guard !Prefs.nudged else { return }
        nudgeTimer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.pin?.id == id, self.window != nil, !Prefs.nudged else { return }
                Prefs.nudged = true
                self.carousel?.nudge()
            }
        }
    }

    override func accessibilityIncrement() { carousel?.go((carousel?.page ?? 0) + 1, animated: false) }
    override func accessibilityDecrement() { carousel?.go((carousel?.page ?? 0) - 1, animated: false) }

    /// Swap a small picture for the sharp one (when scrolling settles).
    func upgrade(size: CGSize) {
        guard let p = pin, !p.isGallery, !sharp, p.gridPicture(sharp: true)?.url != p.gridPicture(sharp: false)?.url || picture.image == nil else { return }
        load(p, size: size, sharp: true)
    }

    private func load(_ p: Pin, size: CGSize, sharp want: Bool) {
        guard let r = PinCell.request(p, size: size, sharp: want) else { return }
        if let img = Pictures.shared.cached(r) { picture.image = img; sharp = want; return }
        let id = p.id
        let fade = picture.image == nil
        task?.cancel()
        task = Task { [weak self] in
            guard let img = await Pictures.shared.load(r), !Task.isCancelled, let self, self.pin?.id == id else { return }
            if fade, self.window != nil {
                // colour first, then the picture fades in (only when it arrives after the tile is on screen)
                UIView.transition(with: self.picture, duration: 0.18, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                    self.picture.image = img
                }
            } else {
                self.picture.image = img
            }
            self.sharp = want
        }
    }

    /// Pressed tiles shrink a touch, like a real button.
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue, !Feel.reducedMotion else { return }
            let t: CGAffineTransform = isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            UIView.animate(withDuration: isHighlighted ? 0.1 : 0.25, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) { self.contentView.transform = t }
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        task = nil
        nudgeTimer?.invalidate()
        nudgeTimer = nil
        pin = nil
        picture.image = nil
        play.isHidden = true
        savedDot.isHidden = true
        carousel?.clear()
        carousel?.isHidden = true
        contentView.transform = .identity
        onTap = nil
        onSlide = nil
        accessibilityCustomActions = nil
        selectable = false
        chosen = false
    }
}

/// The big, peekable picture shown when you long-press a tile.
final class PinPreviewVC: UIViewController {
    private let pin: Pin
    private let slide: Int
    private let image = UIImageView()
    private let caption = UILabel()
    private var task: Task<Void, Never>?

    init(_ p: Pin, slide: Int) {
        pin = p
        self.slide = slide
        super.init(nibName: nil, bundle: nil)
        let w = min(UIScreen.main.bounds.width - 40, 420)
        let hasTitle = !p.title.isEmpty || !p.domain.isEmpty
        let h = min(w * CGFloat(p.ratio) + (hasTitle ? 52 : 0), UIScreen.main.bounds.height * 0.7)
        preferredContentSize = CGSize(width: w, height: h)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = pin.placeholder
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        view.addSubview(image)
        let title = pin.title.isEmpty ? pin.domain : pin.title
        caption.text = title
        caption.font = .systemFont(ofSize: 13, weight: .semibold)
        caption.textColor = .white
        caption.numberOfLines = 2
        caption.backgroundColor = UIColor(white: 0.08, alpha: 1)
        caption.isHidden = title.isEmpty
        view.addSubview(caption)
        let url = pin.isGallery && pin.thumbs.indices.contains(slide) ? pin.thumbs[slide] : pin.gridPicture(sharp: true)?.url
        if let u = url, let img = Pictures.shared.cached(PictureRequest.fit(u, maxPoints: 700, scale: UIScreen.main.scale)) {
            image.image = img
        }
        let big = pin.isGallery && pin.slides.indices.contains(slide) ? pin.slides[slide] : pin.detailPicture?.url
        if let b = big {
            let r = PictureRequest.fit(b, maxPoints: 700, scale: UIScreen.main.scale)
            if let img = Pictures.shared.cached(r) { image.image = img } else {
                task = Task { [weak self] in
                    guard let img = await Pictures.shared.load(r), let self else { return }
                    self.image.image = img
                }
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        let ch: CGFloat = caption.isHidden ? 0 : 52
        image.frame = CGRect(x: 0, y: 0, width: b.width, height: b.height - ch)
        caption.frame = CGRect(x: 0, y: b.height - ch, width: b.width, height: ch)
        caption.frame = caption.frame.insetBy(dx: 12, dy: 0)
        view.backgroundColor = caption.isHidden ? pin.placeholder : UIColor(white: 0.08, alpha: 1)
    }

    deinit { task?.cancel() }
}

class GridVC: UICollectionViewController {
    typealias Fetch = (_ bookmark: String?) async throws -> Page<Pin>

    enum Sort: CaseIterable {
        case newest, oldest, colour
        var title: String { self == .newest ? "Newest" : self == .oldest ? "Oldest" : "Colour (rainbow)" }
    }

    private let fetch: Fetch
    /// Everything loaded (no duplicates), in Pinterest's order.
    private var all: [Pin] = []
    /// What's shown: `all`, filtered (hidden, muted, clean-feed switches, shape, colour) and sorted.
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
    let layout = Masonry()
    /// Pins to show straight away while the first page loads (the home feed kept from last time).
    var seed: (() async -> [Pin])?
    private var showingSeed = false
    /// The fresh first page, held while you're scrolled down in last time's pins (the "↑ New pins" pill).
    private var pending: Page<Pin>?
    private let pill = UIButton(type: .system)

    /// An optional band above the grid (the pin's own picture and details), measured for the current width.
    var headerView: (UIView & GridHeader)?
    /// When set, long-pressing a pin here offers to remove it (your board feeds and saved pins). The label is
    /// how "remove" reads in this grid ("Remove from board" / "Unsave").
    var pinEditLabel: String?
    /// Whether the long-press menu also offers moving the pin to another board (board feeds).
    var pinEditAllowsMove = false
    /// Every page that arrives (your boards use it to remember what you've saved).
    var onPage: (([Pin]) -> Void)?
    /// Offer Sort (Newest · Oldest · Colour) in the view menu (boards and your saves).
    var allowsSort = false
    /// Show the view menu (sort, shape, colour, grid size, Focus mode) in the bar.
    var showsViewMenu = true
    /// More bar buttons, after the view menu.
    var extraBarItems: [UIBarButtonItem] = []
    /// Leave out pins that mention these words ("cake -chocolate" searches).
    var query: SearchQuery?
    /// Wait until the screen is on view before loading (pin pages next to the one you're on).
    var deferFirstLoad = false
    private var loadedOnce = false

    private var sort: Sort = .newest
    private var narrow = FeedFilter()
    private var slideFor: [String: Int] = [:]
    private var fetchingSlides = Set<String>()
    private var viewItem: UIBarButtonItem?
    private var singleTap: UITapGestureRecognizer?
    private var doubleTap: UITapGestureRecognizer?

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
    private var bulkMixItem: UIBarButtonItem?
    private var selectAllItem: UIBarButtonItem?
    private var bulkSaver: BoardArchive?
    private var chosenIDs = Set<String>()

    /// The bar that's on screen: a pin page shows its pager's bar, not its own.
    var bar: UINavigationItem { barOwner.navigationItem }

    /// The screen whose bar and toolbar are on show: a pin page's pager, or the search screen holding this grid.
    /// (A navigation controller only shows its top screen's toolbar items.)
    var barOwner: UIViewController {
        if let p = parent, p is UIPageViewController || p is ScopedSearchVC { return p }
        return self
    }

    init(_ title: String, fetch: @escaping Fetch) {
        self.fetch = fetch
        super.init(collectionViewLayout: layout)
        self.title = title
        navigationItem.backButtonDisplayMode = .minimal
    }

    required init?(coder: NSCoder) { fatalError() }

    /// A grid of pins already in hand (results worked out on the phone).
    static func local(_ title: String, _ list: [Pin]) -> GridVC {
        GridVC(title) { bm in bm == nil ? Page(items: list, next: nil) : Page(items: [], next: nil) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        layout.columns = Prefs.columns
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
        collectionView.dragDelegate = self
        collectionView.dragInteractionEnabled = true      // long-press and drag a pin into Messages, Notes, Photos…
        if headerView != nil {
            collectionView.register(HeaderHost.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "h")
        }
        note.textColor = Style.dim
        note.font = .systemFont(ofSize: 15)
        note.numberOfLines = 0
        note.textAlignment = .center
        collectionView.backgroundView = note
        if headerView == nil {
            let r = UIRefreshControl()
            r.tintColor = .gray
            r.addTarget(self, action: #selector(reload), for: .valueChanged)
            collectionView.refreshControl = r
        }
        collectionView.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:))))
        pill.setTitle("↑  New pins", for: .normal)
        pill.titleLabel?.font = .systemFont(ofSize: 14, weight: .bold)
        pill.setTitleColor(.white, for: .normal)
        pill.backgroundColor = Style.accent
        pill.layer.cornerRadius = 18
        pill.layer.cornerCurve = .continuous
        pill.isHidden = true
        pill.accessibilityLabel = "New pins. Show them."
        pill.addTarget(self, action: #selector(showPending), for: .touchUpInside)
        collectionView.addSubview(pill)
        configureTaps()
        refreshBar()
        NotificationCenter.default.addObserver(self, selector: #selector(filtersChanged), name: Hidden.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(prefsChanged), name: Prefs.changed, object: nil)
        if let seed {
            Task { [weak self] in
                let cached = await seed()
                guard let self, self.all.isEmpty, !cached.isEmpty else { return }
                self.replace(with: cached)
                self.showingSeed = true
                Diag.homeFromCache = true
                Diag.markFirstPins()
            }
        }
        if !deferFirstLoad { loadedOnce = true; reload() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if selecting { navigationController?.setToolbarHidden(false, animated: animated) }
        if !loadedOnce { loadedOnce = true; reload() }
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
        pending = nil
        pill.isHidden = true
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
                self.onPage?(page.items)
                if first {
                    let cv = self.collectionView!
                    if self.showingSeed, cv.contentOffset.y > cv.bounds.height * 0.5, !page.items.isEmpty {
                        // you're reading last time's pins: don't swap them under your finger
                        self.pending = page
                        self.showPill()
                    } else {
                        self.replace(with: page.items)
                        self.showingSeed = false
                    }
                } else {
                    self.append(page.items)
                }
                self.bookmark = page.next
                self.more = page.next != nil && self.empty < 3
                self.note.text = self.pins.isEmpty ? (self.more && !self.all.isEmpty ? "Everything here is hidden by your filters." : (self.more ? "Loading…" : "Nothing here.")) : nil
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

    // MARK: what's shown

    private var filter: FeedFilter {
        var f = Hidden.filter
        f.shape = narrow.shape
        f.family = narrow.family
        f.query = query
        return f
    }

    private func arranged(_ list: [Pin]) -> [Pin] {
        let f = filter
        let kept = list.filter(f.allows)
        switch sort {
        case .newest: return kept
        case .oldest: return kept.reversed()
        case .colour: return Colour.sortedByColour(kept)
        }
    }

    /// First page (or a pull to refresh): replace everything.
    private func replace(with list: [Pin]) {
        var seen = Set<String>()
        all = list.filter { seen.insert($0.id).inserted }
        ids = seen
        empty = all.isEmpty ? 1 : 0
        pins = arranged(all)
        layout.reset()
        collectionView.reloadData()
    }

    /// A further page: insert only the new pins, leaving the ones on screen untouched.
    private func append(_ list: [Pin]) {
        let fresh = list.filter { ids.insert($0.id).inserted }
        empty = fresh.isEmpty ? empty + 1 : 0
        guard !fresh.isEmpty else { return }
        all += fresh
        guard sort == .newest else { refilter(); return }
        let shown = fresh.filter(filter.allows)
        guard !shown.isEmpty else { return }
        let start = pins.count
        pins += shown
        let paths = (start ..< pins.count).map { IndexPath(item: $0, section: 0) }
        UIView.performWithoutAnimation {
            collectionView.performBatchUpdates { collectionView.insertItems(at: paths) }
        }
    }

    /// Filters changed: if pins only went away (you hid one), they fade out and the rest close up; otherwise reload.
    private func refilter() {
        let next = arranged(all)
        let nextIDs = Set(next.map(\.id))
        let gone = pins.indices.filter { !nextIDs.contains(pins[$0].id) }
        let isRemovalOnly = next.count == pins.count - gone.count && next.map(\.id) == pins.filter { nextIDs.contains($0.id) }.map(\.id)
        if isRemovalOnly, !gone.isEmpty, gone.count < 20, view.window != nil {
            pins = next
            layout.reset()
            collectionView.performBatchUpdates { collectionView.deleteItems(at: gone.map { IndexPath(item: $0, section: 0) }) }
        } else if next.map(\.id) != pins.map(\.id) {
            pins = next
            layout.reset()
            collectionView.reloadData()
        }
        if pins.isEmpty, !all.isEmpty { note.text = "Everything here is hidden by your filters." } else if !pins.isEmpty { note.text = nil }
    }

    @objc private func filtersChanged() { refilter() }

    @objc private func prefsChanged() {
        configureTaps()
        if layout.columns != Prefs.columns {
            layout.columns = Prefs.columns
            Feel.tick()
            UIView.transition(with: collectionView, duration: 0.22, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                self.layout.reset()
                self.collectionView.reloadData()
            }
            refreshBar()
        }
        refilter()
    }

    /// Keep about three screens of pins below what you can see, so the end never comes into view.
    private func keepAhead() {
        let cv = collectionView!
        let remaining = cv.contentSize.height - (cv.contentOffset.y + cv.bounds.height)
        if more, loading == nil, remaining < cv.bounds.height * 3 { load(first: false) }
    }

    /// Loads every page (up to 1,500 pins) — for sorting a whole board — then calls `then`.
    private func loadAll(then: @escaping () -> Void) {
        guard more else { then(); return }
        flash("Loading every pin…")
        loading?.cancel()
        loading = nil
        let gen = generation
        let fetch = self.fetch
        // holds the screen only between pages, so leaving it ends the loop and frees it
        loading = Task { [weak self] in
            var bm = self?.bookmark
            @MainActor func goOn() -> Bool {
                guard let s = self else { return false }
                return s.more && s.all.count < 1500 && !Task.isCancelled && gen == s.generation
            }
            while goOn() {
                let next = bm
                guard let page = try? await fetch(next) else { break }
                guard let s = self, gen == s.generation else { return }
                let fresh = page.items.filter { s.ids.insert($0.id).inserted }
                s.all += fresh
                s.onPage?(page.items)
                bm = page.next
                s.bookmark = bm
                s.more = bm != nil && !page.items.isEmpty
            }
            guard let s = self, gen == s.generation, !Task.isCancelled else { return }
            s.loading = nil
            then()
        }
    }

    private func setSort(_ s: Sort) {
        sort = s
        refreshBar()
        if s == .newest { refilter(); return }
        loadAll { [weak self] in self?.refilter(); self?.scrollToTop(animated: false) }
    }

    // MARK: the bar: view menu (sort, shape, colour, grid size, Focus mode)

    private func swatch(_ c: UInt32) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18))
        let (red, g, b) = Colour.rgb(c)
        return r.image { ctx in
            UIColor(red: red, green: g, blue: b, alpha: 1).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 1, y: 1, width: 16, height: 16))
        }.withRenderingMode(.alwaysOriginal)
    }

    private func viewMenu() -> UIMenu {
        var groups: [UIMenuElement] = []
        if allowsSort {
            groups.append(UIMenu(title: "Sort", image: UIImage(systemName: "arrow.up.arrow.down"), children: Sort.allCases.map { m in
                UIAction(title: m.title, state: sort == m ? .on : .off) { [weak self] _ in self?.setSort(m) }
            }))
        }
        groups.append(UIMenu(title: "Shape", image: UIImage(systemName: "rectangle.portrait"), children: Shape.allCases.map { s in
            UIAction(title: s.title, state: narrow.shape == s ? .on : .off) { [weak self] _ in
                self?.narrow.shape = s; self?.refreshBar(); self?.refilter()
            }
        }))
        var colours: [UIMenuElement] = [UIAction(title: "Any colour", state: narrow.family == nil ? .on : .off) { [weak self] _ in
            self?.narrow.family = nil; self?.refreshBar(); self?.refilter()
        }]
        colours += Colour.Family.allCases.map { f in
            UIAction(title: f.title, image: swatch(f.sample), state: narrow.family == f ? .on : .off) { [weak self] _ in
                self?.narrow.family = f; self?.refreshBar(); self?.refilter()
            }
        }
        groups.append(UIMenu(title: "Colour", image: UIImage(systemName: "paintpalette"), children: colours))
        groups.append(UIMenu(title: "Grid size", image: UIImage(systemName: "square.grid.2x2"), children: (2 ... 4).map { n in
            UIAction(title: "\(n) columns", state: layout.columns == n ? .on : .off) { _ in Prefs.columns = n }
        }))
        groups.append(UIAction(title: "Focus mode", image: UIImage(systemName: "play.rectangle")) { [weak self] _ in
            guard let self, !self.pins.isEmpty else { return }
            self.present(FocusVC(self.pins, start: 0), animated: true)
        })
        return UIMenu(title: "", children: groups)
    }

    func refreshBar() {
        guard !selecting else { return }
        // a pin page being built beside the one on screen mustn't take over the pager's bar
        if let pager = parent as? UIPageViewController, pager.viewControllers?.first !== self { return }
        var items: [UIBarButtonItem] = []
        if showsViewMenu {
            let narrowed = narrow.shape != .any || narrow.family != nil || sort != .newest
            let icon = narrowed ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
            let item = viewItem ?? UIBarButtonItem(image: nil, menu: nil)
            item.image = UIImage(systemName: icon)
            item.menu = viewMenu()
            item.accessibilityLabel = "View options"
            viewItem = item
            items.append(item)
        }
        items += extraBarItems
        bar.rightBarButtonItems = items.isEmpty ? nil : items
    }

    // MARK: scrolling

    override func scrollViewDidScroll(_ s: UIScrollView) {
        keepAhead()
        pill.frame = CGRect(x: (s.bounds.width - 132) / 2, y: s.contentOffset.y + s.adjustedContentInset.top + 12, width: 132, height: 36)
        if pending != nil, s.contentOffset.y <= -s.adjustedContentInset.top + 40 { showPending() }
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
        guard !Adapt.lean else { return }          // Saver mode keeps the small pictures
        for case let c as PinCell in collectionView.visibleCells where !c.sharp {
            guard let ip = collectionView.indexPath(for: c), let f = layout.frame(ip.item) else { continue }
            c.upgrade(size: f.size)
        }
    }

    func scrollToTop(animated: Bool) {
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: animated)
    }

    /// Tapping the tab you're already on: back to the top, or (already at the top) refresh.
    func scrollToTopOrRefresh() {
        let cv = collectionView!
        if cv.contentOffset.y > -cv.adjustedContentInset.top + 4 {
            scrollToTop(animated: true)
        } else if let r = cv.refreshControl, !r.isRefreshing {
            r.beginRefreshing()
            cv.setContentOffset(CGPoint(x: 0, y: -cv.adjustedContentInset.top - r.bounds.height), animated: true)
            reload()
        }
    }

    private func showPill() {
        pill.isHidden = false
        pill.alpha = 0
        pill.transform = CGAffineTransform(translationX: 0, y: -10)
        Feel.settle { self.pill.alpha = 1; self.pill.transform = .identity }
        collectionView.bringSubviewToFront(pill)
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !self.pill.isHidden else { return }
            UIView.animate(withDuration: 0.25, animations: { self.pill.alpha = 0 }) { _ in self.pill.isHidden = true }
        }
    }

    @objc private func showPending() {
        guard let page = pending else { return }
        pending = nil
        pill.isHidden = true
        showingSeed = false
        replace(with: page.items)
        bookmark = page.next
        scrollToTop(animated: false)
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

    // MARK: tiles

    override func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { pins.count }

    override func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "p", for: ip) as! PinCell
        let p = pins[ip.item]
        c.selectable = selecting
        c.chosen = selecting && chosenIDs.contains(p.id)
        c.carouselTaps = !Prefs.gridDoubleTap
        c.show(p, size: layout.frame(ip.item)?.size ?? CGSize(width: 150, height: 150), sharp: !flinging && !Adapt.lean,
               slide: slideFor[p.id] ?? 0, saved: Saved.contains(p))
        let id = p.id
        c.onSlide = { [weak self] i in self?.slideFor[id] = i }
        c.onTap = { [weak self, weak c] in
            guard let self, let c, let ip = self.collectionView.indexPath(for: c) else { return }
            self.tapItem(ip)
        }
        c.accessibilityCustomActions = accessibilityActions(p)
        fillSlides(p)
        return c
    }

    /// A multi-photo pin whose feed entry left pages out: look it up once and fill them in.
    private func fillSlides(_ p: Pin) {
        guard p.needsSlides, !fetchingSlides.contains(p.id) else { return }
        fetchingSlides.insert(p.id)
        Diag.slidesMissing += 1
        Task { [weak self] in
            guard let detail = try? await API.pin(p.id), detail.slides.count > p.slides.count, let self else { return }
            Diag.slidesFetched += 1
            let full = p.withSlides(of: detail)
            if let i = self.all.firstIndex(where: { $0.id == p.id }) { self.all[i] = full }
            guard let j = self.pins.firstIndex(where: { $0.id == p.id }) else { return }
            self.pins[j] = full
            let ip = IndexPath(item: j, section: 0)
            if let c = self.collectionView.cellForItem(at: ip) as? PinCell, let f = self.layout.frame(j) {
                c.show(full, size: f.size, sharp: true, slide: self.slideFor[full.id] ?? 0, saved: Saved.contains(full))
            }
        }
    }

    override func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        cv.deselectItem(at: ip, animated: false)
        tapItem(ip)
    }

    /// A tap: tick it in multi-select, otherwise open the pin (on the photo you were looking at).
    private func tapItem(_ ip: IndexPath) {
        guard pins.indices.contains(ip.item) else { return }
        if selecting {
            let id = pins[ip.item].id
            if chosenIDs.contains(id) { chosenIDs.remove(id) } else { chosenIDs.insert(id) }
            (collectionView.cellForItem(at: ip) as? PinCell)?.chosen = chosenIDs.contains(id)
            Feel.tick()
            updateSelectionUI()
            return
        }
        open(ip.item, cell: collectionView.cellForItem(at: ip) as? PinCell)
    }

    /// Opens pin `i` in a pager over this grid's pins (swipe sideways for the next one), zooming from its tile.
    func open(_ i: Int, cell: PinCell?) {
        guard pins.indices.contains(i) else { return }
        let pager = PinPager(pins, index: i, slides: slideFor)
        if let c = cell, let img = c.heroImage {
            Hero.shared.prepare(image: img, from: c.contentView, corner: PinCell.corner, pin: pins[i].id)
        }
        navigationController?.pushViewController(pager, animated: true)
    }

    /// The double-tap-in-the-grid setting: taps wait a moment to see if a second one comes.
    private func configureTaps() {
        let on = Prefs.gridDoubleTap
        if on, doubleTap == nil {
            let d = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
            d.numberOfTapsRequired = 2
            let s = UITapGestureRecognizer(target: self, action: #selector(singleTapped(_:)))
            s.require(toFail: d)
            collectionView.addGestureRecognizer(d)
            collectionView.addGestureRecognizer(s)
            doubleTap = d
            singleTap = s
            collectionView.allowsSelection = false
        } else if !on, let d = doubleTap {
            collectionView.removeGestureRecognizer(d)
            if let s = singleTap { collectionView.removeGestureRecognizer(s) }
            doubleTap = nil
            singleTap = nil
            collectionView.allowsSelection = true
        }
        for case let c as PinCell in collectionView.visibleCells { c.carouselTaps = !on }
    }

    @objc private func singleTapped(_ g: UITapGestureRecognizer) {
        guard let ip = collectionView.indexPathForItem(at: g.location(in: collectionView)) else { return }
        tapItem(ip)
    }

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) {
        let pt = g.location(in: collectionView)
        guard !selecting, let ip = collectionView.indexPathForItem(at: pt), pins.indices.contains(ip.item) else { return }
        PinActions.saveToLast(pins[ip.item], from: self, at: pt, in: collectionView)
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard g.state == .ended else { return }
        let n = layout.columns
        let next = g.scale > 1.15 ? n - 1 : (g.scale < 0.87 ? n + 1 : n)
        if next != n, (2 ... 4).contains(next) { Prefs.columns = next }
    }

    // MARK: VoiceOver

    private func accessibilityActions(_ p: Pin) -> [UIAccessibilityCustomAction] {
        var a: [UIAccessibilityCustomAction] = []
        if Account.isSignedIn {
            if let b = LastBoard.current {
                a.append(UIAccessibilityCustomAction(name: "Save to \(b.name)") { [weak self] _ in
                    guard let self else { return false }
                    PinActions.save(p, to: b, from: self); return true
                })
            }
            a.append(UIAccessibilityCustomAction(name: "Save to board") { [weak self] _ in
                guard let self else { return false }
                PinActions.pickBoard(p, from: self); return true
            })
        }
        a.append(UIAccessibilityCustomAction(name: "Save to Photos") { [weak self] _ in
            guard let self else { return false }
            PhotoSaver.save(p, from: self); return true
        })
        a.append(UIAccessibilityCustomAction(name: "Share") { [weak self] _ in
            guard let self else { return false }
            PinActions.share(p, from: self); return true
        })
        a.append(UIAccessibilityCustomAction(name: "Not for me") { [weak self] _ in
            guard let self else { return false }
            PinActions.hide(p, from: self); return true
        })
        a.append(UIAccessibilityCustomAction(name: "Select") { [weak self] _ in
            self?.beginSelecting(with: p); return true
        })
        return a
    }

    // MARK: long-press: a big preview and the menu

    override func collectionView(_ cv: UICollectionView, contextMenuConfigurationForItemAt ip: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard !selecting, pins.indices.contains(ip.item) else { return nil }
        let pin = pins[ip.item]
        let slide = slideFor[pin.id] ?? 0
        let removeLabel = pinEditLabel
        let allowsMove = pinEditAllowsMove
        return UIContextMenuConfiguration(identifier: pin.id as NSString, previewProvider: { PinPreviewVC(pin, slide: slide) }) { [weak self] _ in
            guard let self else { return nil }
            var extra: [UIMenuElement] = [
                UIAction(title: "Select", image: UIImage(systemName: "checkmark.circle")) { [weak self] _ in self?.beginSelecting(with: pin) },
            ]
            if self.pins.count > 1 {
                extra.append(UIAction(title: "Focus mode from here", image: UIImage(systemName: "play.rectangle")) { [weak self] _ in
                    guard let self, let i = self.pins.firstIndex(where: { $0.id == pin.id }) else { return }
                    self.present(FocusVC(self.pins, start: i), animated: true)
                })
            }
            if allowsMove {
                extra.append(UIAction(title: "Move to another board…", image: UIImage(systemName: "folder")) { [weak self] _ in self?.movePin(pin) })
            }
            if let removeLabel {
                extra.append(UIAction(title: removeLabel, image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.removePin(pin, label: removeLabel) })
            }
            return PinActions.menu(for: pin, slide: slide, in: self, openMore: { [weak self] in
                self?.navigationController?.pushViewController(PinPager([pin], index: 0, slides: [pin.id: slide]), animated: true)
            }, extra: extra)
        }
    }

    /// Tapping the preview opens the pin.
    override func collectionView(_ cv: UICollectionView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionCommitAnimating) {
        guard let id = configuration.identifier as? NSString else { return }
        animator.addCompletion { [weak self] in
            guard let self, let i = self.pins.firstIndex(where: { $0.id == id as String }) else { return }
            self.open(i, cell: nil)
        }
    }

    private func removePin(_ pin: Pin, label: String) {
        let a = UIAlertController(title: "\(label)?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: label, style: .destructive) { [weak self] _ in
            Task { [weak self] in
                do { try await API.deletePin(pin.id); Saved.forget(pin); self?.drop(pin) } catch { self?.flash("Couldn't remove — \(describe(error))") }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func movePin(_ pin: Pin) {
        let picker = BoardPickerVC(title: "Move to a board") { [weak self] board in
            guard let board else { return }
            Task { [weak self] in
                do { try await API.movePin(pin.id, to: board.id); Saved.record([pin], board: board.name, boardID: board.id); self?.drop(pin); self?.flash("Moved to \(board.name).") }
                catch { self?.flash("Couldn't move — \(describe(error))") }
            }
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    /// Takes a pin out of the grid after it's unsaved or moved away.
    func drop(_ pin: Pin) {
        all.removeAll { $0.id == pin.id }
        ids.remove(pin.id)
        chosenIDs.remove(pin.id)
        guard let idx = pins.firstIndex(where: { $0.id == pin.id }) else { return }
        pins.remove(at: idx)
        note.text = pins.isEmpty ? "Nothing here." : nil
        layout.reset()
        collectionView.performBatchUpdates { collectionView.deleteItems(at: [IndexPath(item: idx, section: 0)]) }
    }

    // MARK: multi-select

    private func beginSelecting(with pin: Pin) {
        guard !selecting else { return }
        selecting = true
        savedRight = bar.rightBarButtonItems
        savedLeft = bar.leftBarButtonItem
        savedTitle = bar.title ?? title
        chosenIDs = [pin.id]
        bar.rightBarButtonItems = [UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(endSelecting))]
        let all = UIBarButtonItem(title: "Select all", style: .plain, target: self, action: #selector(toggleSelectAll))
        selectAllItem = all
        bar.leftBarButtonItem = all
        func flex() -> UIBarButtonItem { UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil) }
        var bar: [UIBarButtonItem] = [flex()]
        if pinEditLabel != nil {
            let remove = UIBarButtonItem(image: UIImage(systemName: "trash"), style: .plain, target: self, action: #selector(bulkUnsave))
            remove.tintColor = Style.accent
            remove.accessibilityLabel = pinEditLabel
            bulkRemoveItem = remove
            bar += [remove, flex()]
        }
        let save = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.down"), style: .plain, target: self, action: #selector(bulkSave))
        save.tintColor = Style.accent
        save.accessibilityLabel = "Save to Photos"
        bulkSaveItem = save
        bar += [save, flex()]
        if Account.isSignedIn {
            let board = UIBarButtonItem(image: UIImage(systemName: "rectangle.stack.badge.plus"), style: .plain, target: self, action: #selector(bulkSaveToBoard))
            board.tintColor = Style.accent
            board.accessibilityLabel = "Save to board"
            bulkBoardItem = board
            bar += [board, flex()]
        }
        let mix = UIBarButtonItem(image: UIImage(systemName: "sparkles"), style: .plain, target: self, action: #selector(bulkMix))
        mix.tintColor = Style.accent
        mix.accessibilityLabel = "More like these"
        bulkMixItem = mix
        bar += [mix, flex()]
        if pinEditLabel != nil, pinEditAllowsMove {
            let move = UIBarButtonItem(image: UIImage(systemName: "folder"), style: .plain, target: self, action: #selector(bulkMove))
            move.tintColor = Style.accent
            move.accessibilityLabel = "Move to another board"
            bulkMoveItem = move
            bar += [move, flex()]
        }
        barOwner.toolbarItems = bar
        (parent as? PinPager)?.setSwiping(false)          // the selection belongs to this page
        navigationController?.setToolbarHidden(false, animated: true)
        refreshVisibleSelection()
        updateSelectionUI()
    }

    /// Leaves select mode, if it's on (when the screen holding this grid switches it out).
    func endSelectingIfNeeded() { if selecting { endSelecting() } }

    @objc private func endSelecting() {
        selecting = false
        (parent as? PinPager)?.setSwiping(true)
        chosenIDs.removeAll()
        bar.rightBarButtonItems = savedRight
        bar.leftBarButtonItem = savedLeft
        bar.title = savedTitle
        barOwner.toolbarItems = nil
        navigationController?.setToolbarHidden(true, animated: true)
        bulkMoveItem = nil; bulkRemoveItem = nil; bulkSaveItem = nil; bulkBoardItem = nil; bulkMixItem = nil; selectAllItem = nil
        refreshVisibleSelection()
        refreshBar()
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
        bar.title = n == 0 ? "Select pins" : "\(n) selected"
        for item in [bulkMoveItem, bulkRemoveItem, bulkSaveItem, bulkBoardItem] { item?.isEnabled = n > 0 }
        bulkMixItem?.isEnabled = n >= 2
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

    @objc private func bulkMix() {
        let chosen = selectedPins()
        guard chosen.count >= 2 else { return }
        endSelecting()
        PinActions.moreLikeThese(chosen, from: self)
    }

    @objc private func bulkUnsave() {
        let chosen = selectedPins()
        guard !chosen.isEmpty else { return }
        let label = pinEditLabel ?? "Remove"
        let a = UIAlertController(title: "\(label) \(chosen.count) pin\(chosen.count == 1 ? "" : "s")?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: label, style: .destructive) { [weak self] _ in
            self?.runBulk(chosen, verb: "removed", dropsPins: true) { p in try await API.deletePin(p.id); await MainActor.run { Saved.forget(p) } }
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
            LastBoard.set(board)
            self?.runBulk(chosen, verb: "saved to \(board.name)", dropsPins: false) { p in
                let newID = try await API.save(p.id, to: board.id)
                let mine = newID.map { p.withID($0, boardID: board.id) } ?? p
                await MainActor.run { Saved.record([mine], board: board.name, boardID: board.id) }
            }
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

extension GridVC: UICollectionViewDragDelegate {
    /// Drag a pin out to another app: the full picture is fetched only when it's dropped.
    func collectionView(_ cv: UICollectionView, itemsForBeginning session: UIDragSession, at ip: IndexPath) -> [UIDragItem] {
        guard !selecting, pins.indices.contains(ip.item) else { return [] }
        let pin = pins[ip.item]
        guard let url = pin.detailPicture?.url ?? pin.gridPicture(sharp: true)?.url else { return [] }
        let provider = NSItemProvider()
        provider.registerObject(ofClass: UIImage.self, visibility: .all) { done in
            Task.detached {
                let img = await Pictures.shared.load(PictureRequest.fit(url, maxPoints: 1600, scale: 1))
                done(img, img == nil ? CocoaError(.fileReadUnknown) : nil)
            }
            return nil
        }
        provider.suggestedName = pin.title.isEmpty ? "Pin" : pin.title
        let item = UIDragItem(itemProvider: provider)
        item.localObject = pin.id
        return [item]
    }

    func collectionView(_ cv: UICollectionView, dragPreviewParametersForItemAt ip: IndexPath) -> UIDragPreviewParameters? {
        guard let c = cv.cellForItem(at: ip) else { return nil }
        let p = UIDragPreviewParameters()
        p.visiblePath = UIBezierPath(roundedRect: c.bounds, cornerRadius: PinCell.corner)
        p.backgroundColor = .clear
        return p
    }
}

extension GridVC: UICollectionViewDataSourcePrefetching {
    /// Fetch and decode the pictures for tiles about to scroll on, at exactly the size the tile will ask for.
    func collectionView(_ cv: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let depth = Adapt.prefetchDepth
        for ip in indexPaths.prefix(depth) where pins.indices.contains(ip.item) {
            let p = pins[ip.item]
            guard prefetching[p.id] == nil, let f = layout.frame(ip.item) else { continue }
            let first = p.isGallery ? p.thumbs.first.map { PictureRequest.tile($0, size: f.size, corner: PinCell.corner, scale: UIScreen.main.scale) } : nil
            guard let r = first ?? PinCell.request(p, size: f.size, sharp: !flinging && !Adapt.lean) else { continue }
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
