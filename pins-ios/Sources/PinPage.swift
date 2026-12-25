// One pin, and the pins around it. Swipe sideways for the next pin from the grid you came from (a multi-photo
// pin's photos come first), swipe down from the top to close, double-tap the picture to save it to your last
// board. The picture zooms out of its tile when the pin opens. Below it: the pin's palette (tap a colour to
// copy it), your private note and stars, which of your boards it's in, and more like it.

import AVKit
import UIKit

// MARK: - the pager

/// Pin pages side by side. Only the page on screen and its neighbours exist; a neighbour loads its "More like
/// this" only once you swipe to it.
final class PinPager: UIPageViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    private let pins: [Pin]
    private let start: Int
    private let slides: [String: Int]

    init(_ pins: [Pin], index: Int, slides: [String: Int] = [:]) {
        self.pins = pins
        self.start = min(max(0, index), max(0, pins.count - 1))
        self.slides = slides
        super.init(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 12])
        navigationItem.backButtonDisplayMode = .minimal
    }

    required init?(coder: NSCoder) { fatalError() }

    var current: PinVC? { viewControllers?.first as? PinVC }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard !pins.isEmpty else { return }
        dataSource = pins.count > 1 ? self : nil
        delegate = self
        let first = page(start)
        setViewControllers([first], direction: .forward, animated: false)
        mirror()
    }

    private var scroller: UIScrollView? { view.subviews.first { $0 is UIScrollView } as? UIScrollView }
    private var edgeLinked = false

    /// Off while a page is in select mode, so the selection and its toolbar stay with that page.
    func setSwiping(_ on: Bool) { scroller?.isScrollEnabled = on }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // a swipe from the left edge goes back, rather than to the previous pin
        if !edgeLinked, let pop = navigationController?.interactivePopGestureRecognizer, let s = scroller {
            s.panGestureRecognizer.require(toFail: pop)
            edgeLinked = true
        }
    }

    private func page(_ i: Int) -> PinVC {
        let v = PinVC(pins[i], slide: slides[pins[i].id] ?? 0)
        v.index = i
        v.deferFirstLoad = true
        return v
    }

    func pageViewController(_ p: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
        guard let v = vc as? PinVC, v.index > 0 else { return nil }
        return page(v.index - 1)
    }

    func pageViewController(_ p: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
        guard let v = vc as? PinVC, v.index + 1 < pins.count else { return nil }
        return page(v.index + 1)
    }

    func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        if completed { previousViewControllers.forEach { ($0 as? GridVC)?.endSelectingIfNeeded() } }
        mirror()
        if completed { UIAccessibility.post(notification: .screenChanged, argument: current?.title) }
    }

    /// The bar shows the page on screen (a neighbour being built may have set it).
    private func mirror() {
        guard let v = current else { return }
        v.loadViewIfNeeded()
        navigationItem.title = v.title
        v.refreshBar()
    }

    /// Where the picture will sit on the page (for the zoom from the tile).
    func heroTarget(in container: UIView) -> CGRect {
        let w = container.bounds.width
        var top = view.window?.safeAreaInsets.top ?? 20
        if let bar = navigationController?.navigationBar { top = bar.convert(bar.bounds, to: container).maxY }
        let pin = pins[start]
        return CGRect(x: 12, y: top + 12, width: w - 24, height: PinHeader.pictureHeight(pin, width: w))
    }

    override func accessibilityPerformEscape() -> Bool {
        navigationController?.popViewController(animated: true)
        return true
    }
}

// MARK: - the zoom from a tile into the pin

@MainActor
final class Hero: NSObject, UINavigationControllerDelegate, UIViewControllerAnimatedTransitioning {
    static let shared = Hero()
    private var image: UIImage?
    private var from: CGRect = .zero
    private var corner: CGFloat = 16
    /// The tile's picture, shown in the pin's header until the sharp one arrives.
    private(set) var handoff: UIImage?

    private var handoffID = ""

    func prepare(image: UIImage, from view: UIView, corner: CGFloat, pin id: String) {
        self.image = image
        handoff = image
        handoffID = id
        from = view.convert(view.bounds, to: nil)
        self.corner = corner
    }

    func takeHandoff(for id: String) -> UIImage? {
        defer { handoff = nil }
        return handoffID == id ? handoff : nil
    }

    func navigationController(_ nav: UINavigationController, animationControllerFor op: UINavigationController.Operation,
                              from: UIViewController, to: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        // only pushes into a pin zoom; going back keeps the system's swipe-from-the-edge
        guard op == .push, image != nil, to is PinPager, !Feel.reducedMotion else { image = nil; return nil }
        return self
    }

    func transitionDuration(using ctx: UIViewControllerContextTransitioning?) -> TimeInterval { 0.38 }

    func animateTransition(using ctx: UIViewControllerContextTransitioning) {
        let c = ctx.containerView
        guard let toV = ctx.view(forKey: .to), let toVC = ctx.viewController(forKey: .to) else { ctx.completeTransition(true); return }
        toV.frame = ctx.finalFrame(for: toVC)
        c.addSubview(toV)
        guard let img = image, let pager = toVC as? PinPager else { ctx.completeTransition(true); return }
        image = nil
        toV.layoutIfNeeded()
        toV.alpha = 0
        let fromV = ctx.view(forKey: .from)
        let snap = UIImageView(image: img)
        snap.contentMode = .scaleAspectFill
        snap.clipsToBounds = true
        snap.layer.cornerRadius = corner
        snap.layer.cornerCurve = .continuous
        snap.frame = c.convert(from, from: nil)
        c.addSubview(snap)
        let target = pager.heroTarget(in: c)
        UIView.animate(withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: []) {
            snap.frame = target
            snap.layer.cornerRadius = 20
            fromV?.alpha = 0
        } completion: { _ in
            toV.alpha = 1
            fromV?.alpha = 1
            UIView.animate(withDuration: 0.12, animations: { snap.alpha = 0 }) { _ in snap.removeFromSuperview() }
            ctx.completeTransition(!ctx.transitionWasCancelled)
        }
    }
}

// MARK: - one pin

/// A pin: its picture (or its photos, or its video, playing right there) and details sit in the header, and
/// similar pins fill the grid below.
final class PinVC: GridVC, UIGestureRecognizerDelegate {
    let pin: Pin
    private let head: PinHeader
    var index = 0
    private lazy var closePan = UIPanGestureRecognizer(target: self, action: #selector(dragDown(_:)))
    private let more = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), menu: nil)

    init(_ p: Pin, slide: Int = 0) {
        pin = p
        head = PinHeader(p, slide: slide)
        let query = !p.title.isEmpty ? p.title : (!p.board.isEmpty ? p.board : p.about)
        super.init(p.user.isEmpty ? "Pin" : p.user) { bm in try await PinVC.moreLikeThis(p, query: query, bm) }
        headerView = head
        showsViewMenu = false
        head.onPicture = { [weak self] in self?.openPicture() }
        head.onUser = { [weak self] in self?.openUser() }
        head.onFullScreen = { [weak self] in if let self { Player.shared.fullScreen(from: self) } }
        head.onDoubleTap = { [weak self] point, view in
            guard let self else { return }
            PinActions.saveToLast(self.pin, from: self, at: point, in: view)
        }
        head.onNote = { [weak self] in self?.editNote() }
        head.onLink = { [weak self] in if let u = self?.pin.linkURL { UIApplication.shared.open(u) } }
        head.onResize = { [weak self] in self?.view.setNeedsLayout() }
        head.onCopied = { [weak self] hex in self?.flash("Copied \(hex)") }
        head.onSlide = { [weak self] in self?.rebuildMenu() }     // the ⋯ menu acts on the photo on screen
    }

    /// Related pins for the grid, tagged in the bookmark ("R:" related, "S:" search) so paging stays on whichever
    /// answered. Search is used when related has nothing (signed-out pins with new-style ids, or an error).
    private static func moreLikeThis(_ p: Pin, query: String, _ bookmark: String?) async throws -> Page<Pin> {
        func tag(_ page: Page<Pin>, _ t: String) -> Page<Pin> {
            Page(items: page.items.filter { $0.id != p.id }, next: page.next.map { t + $0 })
        }
        func search(_ bm: String?) async throws -> Page<Pin> {
            if query.trimmingCharacters(in: .whitespaces).isEmpty { return Page(items: [], next: nil) }
            return tag(try await API.search(query, bm), "S:")
        }
        if let bm = bookmark {
            if bm.hasPrefix("S:") { return try await search(String(bm.dropFirst(2))) }
            return tag(try await API.related(p, bm.hasPrefix("R:") ? String(bm.dropFirst(2)) : bm), "R:")
        }
        if let page = try? await API.related(p, nil), page.items.contains(where: { $0.id != p.id }) { return tag(page, "R:") }
        return try await search(nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        more.accessibilityLabel = "More"
        extraBarItems = [more]
        super.viewDidLoad()
        rebuildMenu()
        closePan.delegate = self
        collectionView.addGestureRecognizer(closePan)
        collectionView.panGestureRecognizer.require(toFail: closePan)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        rebuildMenu()
        head.refreshInfo()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Player.shared.onError = { [weak self] msg in self?.flash(msg) }
        if pin.isVideo, !head.isPlaying { head.startVideo(autoplay: !Adapt.lean) }
    }

    // stopped only once the page has really gone (a sideways swipe that's let go of doesn't restart the video)
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if pin.isVideo, presentedViewController == nil, !Player.shared.pipActive { head.stopVideo() }
    }

    override func accessibilityPerformEscape() -> Bool {
        navigationController?.popViewController(animated: true)
        return true
    }

    /// The ⋯ menu: the same as a long-press in the grid, plus opening the link or Pinterest.
    private func rebuildMenu() {
        var extra: [UIMenuElement] = []
        if let link = pin.linkURL {
            extra.append(UIAction(title: "Open link", image: UIImage(systemName: "safari")) { _ in UIApplication.shared.open(link) })
        }
        if let page = pin.page {
            extra.append(UIAction(title: "Open in Pinterest", image: UIImage(systemName: "arrow.up.forward.app")) { _ in UIApplication.shared.open(page) })
        }
        extra.append(UIAction(title: Notes.get(pin).isEmpty ? "Add a private note" : "Edit note", image: UIImage(systemName: "note.text")) { [weak self] _ in
            self?.editNote()
        })
        more.menu = PinActions.menu(for: pin, slide: head.slide, in: self, openMore: nil, extra: extra)
    }

    private func editNote() {
        var n = Notes.get(pin)
        let a = UIAlertController(title: "Private note", message: "Only on this iPhone. Smart boards and Find in your saves search it.", preferredStyle: .alert)
        a.addTextField { tf in tf.text = n.text; tf.placeholder = "Why you saved it, sizes, a recipe tweak…"; tf.autocapitalizationType = .sentences }
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let self else { return }
            n.text = (a?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            Notes.set(self.pin, n)
            self.head.refreshInfo()
            self.rebuildMenu()
        })
        if !n.text.isEmpty {
            a.addAction(UIAlertAction(title: "Delete note", style: .destructive) { [weak self] _ in
                guard let self else { return }
                n.text = ""
                Notes.set(self.pin, n)
                self.head.refreshInfo()
                self.rebuildMenu()
            })
        }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func openPicture() {
        if pin.isVideo { Player.shared.toggle(); return }
        let imgs = pin.viewerURLs
        if !imgs.isEmpty { present(ViewerVC(imgs, start: head.slide), animated: true) }
    }

    private func openUser() {
        let name = pin.user
        guard !name.isEmpty else { return }
        navigationController?.pushViewController(GridVC("@" + name) { bm in try await API.user(name, bm) }, animated: true)
    }

    // MARK: swipe down to close

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === closePan else { return true }
        guard (navigationController?.viewControllers.count ?? 0) > 1 else { return false }
        let v = closePan.velocity(in: view)
        let atTop = collectionView.contentOffset.y <= -collectionView.adjustedContentInset.top + 1
        return atTop && v.y > 0 && abs(v.y) > abs(v.x) * 1.3
    }

    @objc private func dragDown(_ g: UIPanGestureRecognizer) {
        let host: UIViewController = (parent as? PinPager) ?? self
        guard let v = host.view else { return }
        let space = v.superview ?? v                    // measured outside the view that shrinks, so the drag stays steady
        let dy = max(0, g.translation(in: space).y)
        let h = max(space.bounds.height, 1)
        switch g.state {
        case .changed:
            let s = 1 - min(dy / h, 0.4) * 0.5
            v.transform = CGAffineTransform(translationX: 0, y: dy * 0.6).scaledBy(x: s, y: s)
            v.alpha = 1 - min(dy / 600, 0.45)
        case .ended, .cancelled, .failed:
            let vy = g.velocity(in: space).y
            if g.state == .ended, dy + vy * 0.15 > 120 || vy > 800 {
                UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
                    v.transform = CGAffineTransform(translationX: 0, y: dy * 0.6 + 160).scaledBy(x: 0.6, y: 0.6)
                    v.alpha = 0
                } completion: { [weak self] _ in
                    self?.navigationController?.popViewController(animated: false)
                    v.transform = .identity
                    v.alpha = 1
                }
            } else {
                Feel.fling(velocity: abs(vy) / max(dy, 1)) {
                    v.transform = .identity
                    v.alpha = 1
                }
            }
        default: break
        }
    }
}

// MARK: - the header

/// The picture (or the photos, or the playing video) and details shown above the similar-pins grid.
final class PinHeader: UIView, GridHeader {
    private let pin: Pin
    private let stage = Stage()
    private let picture = UIImageView()
    private var carousel: Carousel?
    private var video: InlineVideoView?
    private let expand = UIButton(type: .system)
    private let mute = UIButton(type: .system)
    private let pipButton = UIButton(type: .system)
    private var pip: AVPictureInPictureController?
    private let stack = UIStackView()
    private let connections = UILabel()
    private let source = UIButton(type: .system)
    private let swatches = UIStackView()
    private var palette: [UInt32] = []
    private let stars = UIStackView()
    private let noteButton = UIButton(type: .system)
    private let noteText = UILabel()
    private var shownPictureFor = -1
    private var pictureTask: Task<Void, Never>?
    private var paletteDone = false
    private let startSlide: Int

    var onPicture: (() -> Void)?
    var onUser: (() -> Void)?
    var onFullScreen: (() -> Void)?
    var onDoubleTap: ((CGPoint, UIView) -> Void)?
    var onNote: (() -> Void)?
    var onLink: (() -> Void)?
    var onResize: (() -> Void)?
    var onCopied: ((String) -> Void)?
    var onSlide: (() -> Void)?
    private var cachedHeight: (width: CGFloat, height: CGFloat)?

    var slide: Int { carousel?.page ?? 0 }

    static func ratio(_ p: Pin) -> CGFloat { CGFloat(min(max(p.detailPicture?.ratio ?? p.ratio, 0.4), 2.0)) }
    static func pictureHeight(_ p: Pin, width: CGFloat) -> CGFloat { ceil((width - 24) * ratio(p)) }

    init(_ p: Pin, slide: Int = 0) {
        pin = p
        startSlide = slide
        super.init(frame: .zero)
        stage.backgroundColor = p.placeholder
        stage.layer.cornerRadius = 20
        stage.layer.cornerCurve = .continuous
        stage.clipsToBounds = true                       // one view, not scrolling with dozens: fine
        addSubview(stage)
        picture.contentMode = .scaleAspectFit
        picture.image = Hero.shared.takeHandoff(for: p.id)
        stage.addSubview(picture)
        let dbl = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        dbl.numberOfTapsRequired = 2
        let one = UITapGestureRecognizer(target: self, action: #selector(tapPicture))
        one.require(toFail: dbl)
        stage.addGestureRecognizer(dbl)
        stage.addGestureRecognizer(one)
        stage.isAccessibilityElement = !p.isVideo          // a video's buttons stay reachable
        stage.accessibilityLabel = p.isVideo ? "Video" : (p.isGallery ? "Photos" : "Picture")
        stage.accessibilityHint = p.isVideo ? "Double-tap to pause or play." : "Double-tap to view full screen."
        if p.isGallery {
            let c = Carousel()
            c.tap.isEnabled = false                      // the stage's own taps (single opens, double saves)
            c.onPage = { [weak self] i in
                guard let self else { return }
                self.stage.accessibilityValue = "Photo \(i + 1) of \(self.pin.slides.count)"
                self.onSlide?()
            }
            stage.addSubview(c)
            carousel = c
            stage.accessibilityTraits = .adjustable
            stage.onStep = { [weak self] d in
                guard let self, let c = self.carousel else { return }
                c.go(c.page + d, animated: false)
                self.stage.accessibilityValue = "Photo \(c.page + 1) of \(self.pin.slides.count)"
            }
            stage.accessibilityValue = "Photo \(slide + 1) of \(p.slides.count)"
        }
        if p.isVideo {
            let v = InlineVideoView()
            v.isUserInteractionEnabled = false
            stage.addSubview(v)
            video = v
            func round(_ b: UIButton, _ icon: String, _ label: String, _ action: Selector) {
                b.setImage(UIImage(systemName: icon), for: .normal)
                b.tintColor = .white
                b.layer.backgroundColor = UIColor(white: 0, alpha: 0.5).cgColor
                b.layer.cornerRadius = 18
                b.accessibilityLabel = label
                b.addTarget(self, action: action, for: .touchUpInside)
                stage.addSubview(b)
            }
            round(expand, "arrow.up.left.and.arrow.down.right", "Full screen", #selector(tapExpand))
            round(mute, Prefs.startMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", "Sound", #selector(tapMute))
            if AVPictureInPictureController.isPictureInPictureSupported() {
                round(pipButton, "pip.enter", "Picture in picture", #selector(tapPip))
            }
        }
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .fill
        addSubview(stack)

        if !p.title.isEmpty { stack.addArrangedSubview(label(p.title, .systemFont(ofSize: 20, weight: .semibold), .white)) }
        if !p.user.isEmpty {
            stack.addArrangedSubview(textButton("@\(p.user)", #selector(tapUser), size: 14, color: UIColor(white: 0.62, alpha: 1)))
        }
        if !p.domain.isEmpty {
            source.setTitle("\(p.domain)  ↗", for: .normal)
            source.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            source.contentHorizontalAlignment = .leading
            source.tintColor = Style.text
            source.accessibilityLabel = "Open \(p.domain)"
            source.addTarget(self, action: #selector(tapLink), for: .touchUpInside)
            stack.addArrangedSubview(source)
        }
        connections.font = .systemFont(ofSize: 13)
        connections.textColor = UIColor(white: 0.62, alpha: 1)
        connections.numberOfLines = 2
        stack.addArrangedSubview(connections)

        // palette: five swatches (reserved now, filled once the picture is read, so the height never jumps)
        swatches.axis = .horizontal
        swatches.spacing = 10
        swatches.alignment = .center
        for i in 0 ..< 5 {
            let b = UIButton(type: .custom)
            b.tag = i
            b.layer.cornerRadius = 15
            b.layer.borderWidth = 1
            b.layer.borderColor = UIColor(white: 1, alpha: 0.12).cgColor
            b.layer.backgroundColor = Style.faint.cgColor
            b.widthAnchor.constraint(equalToConstant: 30).isActive = true
            b.heightAnchor.constraint(equalToConstant: 30).isActive = true
            b.isAccessibilityElement = false
            b.addTarget(self, action: #selector(tapSwatch(_:)), for: .touchUpInside)
            swatches.addArrangedSubview(b)
        }
        swatches.addArrangedSubview(UIView())
        if !p.isVideo { stack.addArrangedSubview(swatches) }

        // stars and a private note
        stars.axis = .horizontal
        stars.spacing = 2
        stars.alignment = .center
        for i in 1 ... 5 {
            let b = UIButton(type: .system)
            b.tag = i
            b.titleLabel?.font = .systemFont(ofSize: 22)
            b.widthAnchor.constraint(equalToConstant: 36).isActive = true
            b.heightAnchor.constraint(equalToConstant: 44).isActive = true
            b.accessibilityLabel = "\(i) star\(i == 1 ? "" : "s")"
            b.addTarget(self, action: #selector(tapStar(_:)), for: .touchUpInside)
            stars.addArrangedSubview(b)
        }
        noteButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        noteButton.tintColor = Style.text
        noteButton.addTarget(self, action: #selector(tapNote), for: .touchUpInside)
        let spacer = UIView()
        let row = UIStackView(arrangedSubviews: [stars, spacer, noteButton])
        row.axis = .horizontal
        row.alignment = .center
        stack.addArrangedSubview(row)
        noteText.font = .italicSystemFont(ofSize: 14)
        noteText.textColor = Style.text
        noteText.numberOfLines = 0
        stack.addArrangedSubview(noteText)

        let more = label("More like this", .systemFont(ofSize: 18, weight: .bold), .white)
        stack.setCustomSpacing(22, after: noteText)
        stack.addArrangedSubview(more)
        refreshInfo()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func label(_ t: String, _ f: UIFont, _ c: UIColor) -> UILabel {
        let l = UILabel(); l.text = t; l.font = f; l.textColor = c; l.numberOfLines = 0; return l
    }

    private func textButton(_ t: String, _ a: Selector, size: CGFloat, color: UIColor) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(t, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: size)
        b.titleLabel?.numberOfLines = 1
        b.contentHorizontalAlignment = .leading
        b.tintColor = color
        b.addTarget(self, action: a, for: .touchUpInside)
        return b
    }

    /// Notes, stars and "In your boards" (they change while you're here).
    func refreshInfo() {
        let n = Notes.get(pin)
        for case let b as UIButton in stars.arrangedSubviews {
            let on = b.tag <= n.stars
            b.setTitle(on ? "★" : "☆", for: .normal)
            b.tintColor = on ? UIColor(red: 1, green: 0.8, blue: 0.25, alpha: 1) : UIColor(white: 0.5, alpha: 1)
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        noteButton.setTitle(n.text.isEmpty ? "＋ Private note" : "Edit note", for: .normal)
        noteText.text = n.text.isEmpty ? nil : "“\(n.text)”"
        noteText.isHidden = n.text.isEmpty
        let boards = Saved.boards(for: pin)
        connections.text = boards.isEmpty ? nil : "In your boards: " + boards.prefix(4).joined(separator: ", ")
        connections.isHidden = boards.isEmpty
        cachedHeight = nil
        onResize?()
    }

    private func stackHeight(_ w: CGFloat) -> CGFloat {
        stack.systemLayoutSizeFitting(CGSize(width: w - 32, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
    }

    /// Asked on every layout pass (each scroll frame), so it's worked out once per width.
    func height(for width: CGFloat) -> CGFloat {
        if let c = cachedHeight, c.width == width { return c.height }
        let h = 12 + PinHeader.pictureHeight(pin, width: width) + 18 + stackHeight(width) + 18
        cachedHeight = (width, h)
        return h
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let ph = PinHeader.pictureHeight(pin, width: w)
        stage.frame = CGRect(x: 12, y: 12, width: w - 24, height: ph)
        picture.frame = stage.bounds
        video?.frame = stage.bounds
        if let c = carousel {
            c.frame = stage.bounds
            if c.urls.isEmpty, stage.bounds.width > 0 { c.show(pin.slides, page: startSlide, corner: 20) }
        }
        expand.frame = CGRect(x: stage.bounds.width - 48, y: ph - 48, width: 36, height: 36)
        mute.frame = CGRect(x: 12, y: ph - 48, width: 36, height: 36)
        pipButton.frame = CGRect(x: 12, y: 12, width: 36, height: 36)
        stack.frame = CGRect(x: 16, y: 12 + ph + 18, width: w - 32, height: height(for: w) - 12 - ph - 36)
        loadPicture(w)
    }

    private func loadPicture(_ w: CGFloat) {
        let pts = w - 24
        guard Int(pts) != shownPictureFor, pts > 0, let pic = pin.detailPicture else { return }
        shownPictureFor = Int(pts)
        let ratio = PinHeader.ratio(pin)
        let r = PictureRequest.fit(pic.url, maxPoints: max(pts, pts * ratio), scale: UIScreen.main.scale)
        // the grid's tile is usually in memory already: show it at once, then the sharp copy
        if let small = pin.gridPicture(sharp: true) ?? pin.gridPicture(sharp: false) {
            let quick = PictureRequest.fit(small.url, maxPoints: max(pts, pts * ratio), scale: UIScreen.main.scale)
            if let img = Pictures.shared.cached(quick) { picture.image = img }
        }
        if let img = Pictures.shared.cached(r) { shown(img); return }
        pictureTask?.cancel()
        pictureTask = Task { [weak self] in
            guard let img = await Pictures.shared.load(r), let self else { return }
            self.shown(img)
        }
    }

    private func shown(_ img: UIImage) {
        picture.image = img
        video?.poster.image = img
        guard !paletteDone, !pin.isVideo, let cg = img.cgImage else { return }
        paletteDone = true
        let source = Sent(value: cg)
        Task { [weak self] in
            let colours = await Task.detached(priority: .utility) { Palette.extract(Looks.pixels(source.value, side: 40), k: 5) }.value
            self?.showPalette(colours)
        }
    }

    private func showPalette(_ colours: [UInt32]) {
        palette = colours
        for case let b as UIButton in swatches.arrangedSubviews {
            guard colours.indices.contains(b.tag) else { b.isHidden = true; continue }
            let (r, g, bl) = Colour.rgb(colours[b.tag])
            b.layer.backgroundColor = UIColor(red: r, green: g, blue: bl, alpha: 1).cgColor
            b.isAccessibilityElement = true
            b.accessibilityLabel = "Colour \(Colour.hex(colours[b.tag])). Copy"
            if !Feel.reducedMotion {
                b.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                UIView.animate(withDuration: 0.35, delay: Double(b.tag) * 0.04, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: []) {
                    b.transform = .identity
                }
            }
        }
    }

    // MARK: video

    func startVideo(autoplay: Bool) {
        guard let v = video else { return }
        v.poster.image = picture.image
        let px = Int(stage.bounds.width * UIScreen.main.scale)
        Player.shared.play(pin, widthPx: px, autoplay: autoplay)
        v.attach(Player.shared.player)
        Player.shared.surface = v
        if pip == nil, AVPictureInPictureController.isPictureInPictureSupported() {
            let c = AVPictureInPictureController(playerLayer: v.playerLayer)
            c?.delegate = PipWatch.shared                // outlives this page, so the end of PiP is always noticed
            c?.canStartPictureInPictureAutomaticallyFromInline = true
            pip = c
        }
        mute.setImage(UIImage(systemName: Player.shared.player.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"), for: .normal)
    }

    var isPlaying: Bool { Player.shared.pinID == pin.id && Player.shared.player.timeControlStatus != .paused }

    func stopVideo() {
        video?.detach()
        if Player.shared.pinID == pin.id { Player.shared.stop() }
    }

    @objc private func tapPip() {
        guard let p = pip else { return }
        if p.isPictureInPictureActive { p.stopPictureInPicture() } else { p.startPictureInPicture() }
    }

    @objc private func tapMute() {
        Player.shared.player.isMuted.toggle()
        mute.setImage(UIImage(systemName: Player.shared.player.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"), for: .normal)
    }

    // MARK: taps

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) { onDoubleTap?(g.location(in: self), self) }
    @objc private func tapPicture() { onPicture?() }
    @objc private func tapUser() { onUser?() }
    @objc private func tapExpand() { onFullScreen?() }
    @objc private func tapLink() { onLink?() }
    @objc private func tapNote() { onNote?() }

    @objc private func tapSwatch(_ b: UIButton) {
        guard palette.indices.contains(b.tag) else { return }
        let hex = Colour.hex(palette[b.tag])
        UIPasteboard.general.string = hex
        Feel.tick()
        onCopied?(hex)
    }

    @objc private func tapStar(_ b: UIButton) {
        var n = Notes.get(pin)
        n.stars = n.stars == b.tag ? 0 : b.tag
        Notes.set(pin, n)
        Feel.tick()
        refreshInfo()
        if !Feel.reducedMotion {
            b.transform = CGAffineTransform(scaleX: 1.3, y: 1.3)
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 0, options: []) { b.transform = .identity }
        }
    }

}

/// The picture's frame; with VoiceOver, swiping up or down on it moves through a multi-photo pin's photos.
final class Stage: UIView {
    var onStep: ((Int) -> Void)?
    override func accessibilityIncrement() { onStep?(1) }
    override func accessibilityDecrement() { onStep?(-1) }
}

/// Notices picture in picture starting and ending, whichever pin page started it (and after that page is gone).
/// AVKit calls it on the main thread; the hop to the main queue keeps the player's state on the main actor.
final class PipWatch: NSObject, AVPictureInPictureControllerDelegate {
    static let shared = PipWatch()

    // marked as soon as it starts: going to the Home Screen starts it, and the app mustn't pause the video then
    func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) {
        let hold = Sent(value: c)
        DispatchQueue.main.async {
            Player.shared.pipActive = true
            Player.shared.pipHold = hold.value
        }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) { ended() }

    func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) { ended() }

    private func ended() {
        DispatchQueue.main.async {
            Player.shared.pipActive = false
            Player.shared.pipHold = nil
            // closed while its pin page is gone (or the app is in the background): nothing should keep playing
            if UIApplication.shared.applicationState != .active || !Player.shared.onScreen { Player.shared.pause() }
        }
    }
}
