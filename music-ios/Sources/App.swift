// Pearl for iPhone. Apple's own building blocks and nothing else. Based on Lotus by dn0ne (GPL-3.0).
import UIKit

@main
final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private let root = Root()

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = .black
        w.overrideUserInterfaceStyle = .dark
        w.tintColor = .white
        w.rootViewController = root
        w.makeKeyAndVisible()
        window = w
        Front.wake { Player.shared.front() }
        Doctor.heal { Front.wake { Player.shared.front(); Front.knockUp() } }
        Doctor.hopeless { [root] in root.say("Widgets are switched off on this iPhone. See Settings") }
        #if DEMO
        if Demo.start(root) { return true }
        #endif
        if Settings.lookOnOpen || Library.shared.tracks.isEmpty { Library.shared.scan() }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in App.locked = Date() }, "com.apple.springboard.lockcomplete" as CFString, nil, .deliverImmediately)
        return true
    }

    // ---------- coming and going ----------

    private static var locked = Date.distantPast
    private var away = false, errand = UIBackgroundTaskIdentifier.invalid

    func applicationDidEnterBackground(_ a: UIApplication) {
        away = true
        root.sleep()
        root.hide()
        Art.forget()
        Front.rest(Player.shared.current)
        // the lily opens the app when you come back to it, not when the screen was only off
        errand = a.beginBackgroundTask { [weak self] in self?.finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if a.applicationState == .background, Date().timeIntervalSince(App.locked) < 3 { self?.away = false; self?.root.unhide() }
            malloc_zone_pressure_relief(nil, 0)
            self?.finish()
        }
    }
    private func finish() { UIApplication.shared.endBackgroundTask(errand); errand = .invalid }

    func applicationWillEnterForeground(_ a: UIApplication) {
        if away { root.lily(fresh: false) } else { root.unhide() }
        away = false
        root.wake()
        Front.wake { Player.shared.front() }
        if Settings.lookOnOpen { Library.shared.scan() }
    }
    func applicationDidReceiveMemoryWarning(_ a: UIApplication) { Art.forget() }

    /// A song opened from Files or another app plays right away.
    func application(_ a: UIApplication, open u: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        Library.shared.take(u) { [weak self] t in
            Player.shared.play(t, from: Library.shared.tracks.contains(t) ? Library.shared.tracks : [t])
            self?.root.deck.go(1)
        }
        return true
    }
}

/// The one screen: the pages, the player over them, then menus, then the song alone, then the lily.
final class Root: UIViewController, UIGestureRecognizerDelegate {
    private(set) var pages: [Page] = []
    private let library = UIView()
    private(set) var deck: Deck!, panels: Panels!
    private let toast = Toast()
    private(set) var only: Alone?
    private var clock: Timer?

    /// The status bar's height, the same while it is hidden.
    private(set) var topInset: CGFloat = 20
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersStatusBarHidden: Bool { only != nil }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        _ = Library.shared
        library.frame = view.bounds; library.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(library)
        deck = Deck(self); panels = Panels(self)
        let home = HomePage(self)
        pages = [home]; library.addSubview(home)
        for v in [deck, panels] as [UIView] { v.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(v) }
        let g = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(edge(_:))); g.edges = .left; g.delegate = self
        view.addGestureRecognizer(g)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: Player.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(trouble), name: Player.trouble, object: nil)
        deck.changed(); changed()
        lily(fresh: true)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let t = view.safeAreaInsets.top
        if only == nil, t > 0, t != topInset { topInset = t; pages.forEach { $0.setNeedsLayout() }; deck.setNeedsLayout() }
        pages.forEach { if $0.frame.size != library.bounds.size { $0.frame = library.bounds } }
    }

    // ---------- pages ----------

    func go(_ p: Page) {
        let old = pages.last!
        guard type(of: old) != type(of: p) else { return }
        pages.append(p)
        slide(old, p, 1)
        p.arrived()
    }
    @discardableResult func back() -> Bool {
        guard pages.count > 1 else { return false }
        let old = pages.removeLast()
        old.endEditing(true)
        slide(old, pages.last!, -1)
        pages.last!.arrived()
        return true
    }
    private func slide(_ old: Page, _ new: Page, _ way: CGFloat) {
        let w = library.bounds.width
        new.frame = library.bounds; new.isHidden = false; new.alpha = 0
        new.transform = CGAffineTransform(translationX: way * w / 5, y: 0)
        library.addSubview(new)
        old.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.14) { old.alpha = 0 }
        UIView.animate(withDuration: 0.22, delay: 0.04, options: .allowUserInteraction) { new.alpha = 1 }
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0, options: .allowUserInteraction, animations: {
            new.transform = .identity
            old.transform = CGAffineTransform(translationX: -way * w / 8, y: 0)
        }) { _ in
            old.isUserInteractionEnabled = true
            old.transform = .identity
            if self.pages.last !== old { old.removeFromSuperview() }
        }
    }
    @objc private func edge(_ g: UIScreenEdgePanGestureRecognizer) {
        guard g.state == .ended, g.translation(in: view).x > 50 || g.velocity(in: view).x > 400 else { return }
        if panels.up { panels.hide() } else if deck.isOpen { deck.back() } else { back() }
    }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { only == nil && (panels.up || (deck.isOpen ? deck.layered : pages.count > 1)) }

    /// The library steps back a little as the player rises over it.
    func stepBack(_ f: CGFloat) {
        library.transform = f == 0 ? .identity : CGAffineTransform(scaleX: 1 - 0.03 * f, y: 1 - 0.03 * f)
        library.isHidden = f >= 1
    }

    // ---------- the moment, only while someone is looking ----------

    /// Decides whether anything on screen moves with the song, and how often. Nothing to show: no clock at all.
    func beat() {
        let awake = UIApplication.shared.applicationState != .background
        let pace: TimeInterval? = !awake || !Player.shared.isPlaying ? nil : only?.pace ?? deck?.pace
        guard let p = pace else { clock?.invalidate(); clock = nil; return }
        if let c = clock, c.isValid, abs(c.timeInterval - p) < 0.002 { return }
        clock?.invalidate()
        let c = Timer(timeInterval: p, repeats: true) { [weak self] _ in if let o = self?.only { o.tick() } else { self?.deck.tick() } }
        c.tolerance = p / 5
        RunLoop.main.add(c, forMode: .common)
        clock = c
    }
    func sleep() { clock?.invalidate(); clock = nil; Player.shared.unheard(); Melted.forget() }
    func wake() {
        only?.tick(); deck.tick()
        DispatchQueue.main.async { if let o = self.only { o.woke() } else { self.deck.woke() }; self.beat() }
    }

    private var tinted: Track?
    @objc private func changed() { beat(); if tinted != Player.shared.current { tint() } }
    func tint() {
        let t = Player.shared.current
        tinted = t
        Art.accent(t) { [weak self] c in
            guard self?.tinted == t, c != Ink.accent else { return }
            Ink.accent = c
            NotificationCenter.default.post(name: Ink.accentChanged, object: nil)
        }
    }
    @objc private func trouble() { say("That song can’t be played") }

    // ---------- over everything ----------

    func say(_ t: String) {
        if let o = only { toast.say(t, in: o.stage, bottom: o.mode == .focus ? 0 : 4) }
        else { toast.say(t, in: view, bottom: view.safeAreaInsets.bottom + (deck.isOpen ? 120 : deck.stripRoom + 8)) }
    }

    func alone(_ m: Alone.Mode?) {
        if let m = m {
            guard only == nil else { return }
            let o = Alone(self, m)
            only = o
            deck.light()
            o.frame = view.bounds
            view.addSubview(o)
            o.alpha = 0
            UIView.animate(withDuration: m == .focus ? 0.24 : 0.42) { o.alpha = 1; self.setNeedsStatusBarAppearanceUpdate() }
        } else if let o = only {
            only = nil
            o.end()
            UIView.animate(withDuration: 0.26, animations: { o.alpha = 0; self.setNeedsStatusBarAppearanceUpdate() }) { _ in o.removeFromSuperview() }
            deck.tick(); deck.light()
        }
        beat()
    }

    /// The lily that opens the app, every time it is opened. A touch sends it off early.
    func lily(fresh: Bool) {
        #if DEMO
        if Demo.quick { return }
        #endif
        let l: Lily
        if let w = waiting { l = w; waiting = nil } else {
            view.subviews.filter { $0 is Lily }.forEach { $0.removeFromSuperview() }
            l = Lily(fresh)
            l.frame = view.bounds
            view.addSubview(l)
        }
        l.bloom()
    }
    private var waiting: Lily?
    /// The app leaves the screen. iOS takes a photo of it now and shows that photo while the app opens again, so the lily is already
    /// on it: the way back begins with the lily, not with a flash of the songs.
    func hide() {
        #if DEMO
        if Demo.quick { return }
        #endif
        view.subviews.filter { $0 is Lily }.forEach { $0.removeFromSuperview() }
        let l = Lily(false)
        l.frame = view.bounds; view.addSubview(l); l.layoutIfNeeded()
        waiting = l
    }
    /// Only the screen was off: what was there is there again.
    func unhide() { waiting?.removeFromSuperview(); waiting = nil }
}

/// The lily opens a little, turns a little, and dissolves. Every step is worked out from the time since the first picture that was
/// really shown: a slow start can't swallow the beginning, and nothing that speeds up or slows down the phone's own animations
/// can pull the flower and the black apart.
final class Lily: UIView {
    private let flower = UIImageView(), fresh: Bool
    private var link: CADisplayLink?, begun = 0.0, seen = 0, left = 0.0, quick = false
    /// Opened once and kept while it may be needed: it is the first thing to be seen.
    private static var picture: UIImage? = Bundle.main.path(forResource: "lily", ofType: "png").flatMap(UIImage.init(contentsOfFile:)).flatMap { $0.preparingThumbnail(of: CGSize(width: 780, height: 780)) ?? $0 }
    init(_ fresh: Bool) {
        self.fresh = fresh
        super.init(frame: .zero)
        backgroundColor = .black; autoresizingMask = [.flexibleWidth, .flexibleHeight]
        flower.image = Lily.picture; flower.contentMode = .scaleAspectFit
        flower.bounds = CGRect(x: 0, y: 0, width: 288, height: 288)       // as large as in iOS's own opening picture: one goes over into the other
        addSubview(flower)
        pose(0)
        accessibilityElementsHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); flower.center = CGPoint(x: bounds.midX, y: bounds.midY) }

    func bloom() {
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }
    @objc private func step(_ l: CADisplayLink) {
        // the first pictures of a fresh start take the longest; the lily waits for them, then moves smoothly
        seen += 1
        if seen < (fresh ? 4 : 2) { return }
        let now = l.targetTimestamp
        if begun == 0 { begun = now }
        let t = now - begun
        if left == 0, t >= 1.1 || quick { left = now }
        pose(t)
        guard left > 0 else { return }
        // the flower goes a little ahead of the black, so no song shows through it
        let out = now - left
        let f = clamp(1 - CGFloat(out / (quick ? 0.10 : 0.28)))
        flower.alpha = f * f * (3 - 2 * f)
        let k = clamp(CGFloat((out - (quick ? 0.06 : 0.20)) / (quick ? 0.14 : 0.36)))
        alpha = 1 - k * k * (3 - 2 * k)
        if k >= 1 { link?.invalidate(); link = nil; removeFromSuperview() }
    }
    /// Quick at first, then ever slower.
    private func pose(_ t: Double) {
        let k = CGFloat(1 - pow(1 - min(t / 1.6, 1), 3.4)), from: CGFloat = fresh ? 1 : 0.92, big = from + (1.35 - from) * k
        flower.transform = CGAffineTransform(rotationAngle: .pi / 18 * k).scaledBy(x: big, y: big)
    }
    override func willMove(toWindow w: UIWindow?) { if w == nil { link?.invalidate(); link = nil } }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { if begun > 0 { quick = true } }
}
