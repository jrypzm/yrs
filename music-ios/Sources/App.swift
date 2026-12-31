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
        Sight.watch { Front.lit() }
        Front.wake { Player.shared.front() }
        Front.renew { Front.wake { Player.shared.front(); Front.knockUp() } }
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
        Front.rest(Player.shared.current)
        // the lily opens the app when you come back to it, not when the screen was only off
        errand = a.beginBackgroundTask { [weak self] in self?.finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if a.applicationState == .background {
                // whoever only looks at something else for a moment finds everything as it was; while nothing plays iOS wants the memory sooner
                if Date().timeIntervalSince(App.locked) < 3 { self?.away = false; self?.root.unhide() }
                else if Player.shared.isPlaying { self?.root.shed(after: 180) } else { self?.root.shed() }
            }
            malloc_zone_pressure_relief(nil, 0)
            self?.finish()
        }
    }
    private func finish() { UIApplication.shared.endBackgroundTask(errand); errand = .invalid }

    func applicationWillEnterForeground(_ a: UIApplication) {
        if !away { root.unhide() }
        away = false
        Player.shared.catchUp()
        root.wake()
        Front.back()
        if Settings.lookOnOpen { Library.shared.glance() }
    }
    func applicationDidBecomeActive(_ a: UIApplication) { root.bloom() }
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
        NotificationCenter.default.addObserver(self, selector: #selector(jumped), name: Player.moved, object: nil)
        deck.changed(); changed()
        hide()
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
        // in step with the seconds of the song, so that the line and the clock beside it change in one go
        let c = Timer(fire: Date(timeIntervalSinceNow: p - Player.shared.position.truncatingRemainder(dividingBy: p) + 0.02), interval: p, repeats: true) { [weak self] _ in if let o = self?.only { o.tick() } else { self?.deck.tick() } }
        c.tolerance = p / 5
        RunLoop.main.add(c, forMode: .common)
        clock = c
    }
    /// Another place in the song: its seconds begin somewhere else.
    @objc private func jumped() { clock?.invalidate(); clock = nil; beat() }
    func sleep() { clock?.invalidate(); clock = nil }
    func wake() {
        soon?.invalidate(); soon = nil
        only?.tick(); deck.tick()
        DispatchQueue.main.async { self.deck.woke(); self.only?.woke(); self.beat() }
    }

    private var tinted: Track?
    @objc private func changed() { jumped(); if tinted != Player.shared.current { tint() } }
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

    private weak var lily: Lily?
    /// Black over everything, with the lily waiting in it. iOS takes its photo of the app now, and shows it while the app opens again.
    func hide() {
        #if DEMO
        if Demo.quick { return }
        #endif
        lily?.removeFromSuperview()
        let l = Lily()
        l.frame = view.bounds; view.addSubview(l); l.layoutIfNeeded()
        lily = l
    }
    /// The app has the screen: now the lily may begin. A touch sends it off early.
    func bloom() { if let l = lily, !l.blooming { l.bloom() } }
    /// Only the screen was off: what was there is there again.
    func unhide() { if let l = lily, !l.blooming { l.removeFromSuperview() } }
    /// Nobody will look for a while.
    private var soon: Timer?
    func shed(after s: TimeInterval) {
        soon?.invalidate()
        soon = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.shed(); malloc_zone_pressure_relief(nil, 0) }
        soon?.tolerance = 60
    }
    func shed() { deck.shed(); only?.shed(); Melted.forget(); Art.forget() }
}

/// The flower itself, on its own black. It is a picture made of dots, so each of its dots is one dot of the screen (or two, or three,
/// where the screen is that much finer): then every one of them is sharp.
enum Flower {
    static let dots = CGSize(width: 611, height: 651)
    static func size(_ room: CGSize) -> CGSize {
        let k = UIScreen.main.scale, w = room.width * k, h = room.height * k
        let n = max(1, min((w * 0.74 / dots.width).rounded(), (w * 0.88 / dots.width).rounded(.down), (h * 0.56 / dots.height).rounded(.down)))
        return CGSize(width: dots.width * n / k, height: dots.height * n / k)
    }
    static func picture(_ n: String) -> UIImage? { Bundle.main.path(forResource: n, ofType: "png").flatMap(UIImage.init(contentsOfFile:)) }
    static func view() -> UIImageView {
        let v = UIImageView(image: picture("lily"))
        v.contentMode = .scaleToFill; v.layer.magnificationFilter = .nearest; v.layer.minificationFilter = .linear; v.isOpaque = true
        return v
    }
    /// The nearest place where its dots and the screen's are the same.
    static func dot(_ v: CGFloat) -> CGFloat { (v * UIScreen.main.scale).rounded() / UIScreen.main.scale }
}

/// The lily that opens the app: it comes out of black, growing and turning a little, quick at first, then ever slower, and rests upright
/// with every dot of it exactly on the dots of the screen. Then it is gone. iOS stretches its own picture of an app out of the icon
/// while it opens, so that picture is only black, and the one lily there is begins when iOS has finished.
final class Lily: UIView {
    private let flower = Flower.view()
    private var link: CADisplayLink?, clock = 0.0, last = 0.0, seen = 0, left = -1.0, quick = false
    init() {
        super.init(frame: .zero)
        backgroundColor = .black; autoresizingMask = [.flexibleWidth, .flexibleHeight]
        flower.alpha = 0
        addSubview(flower)
        accessibilityElementsHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let s = Flower.size(bounds.size)
        flower.bounds.size = s
        flower.center = CGPoint(x: Flower.dot((bounds.width - s.width) / 2) + s.width / 2, y: Flower.dot((bounds.height - s.height) / 2) + s.height / 2)
        if last == 0 { pose(0) }
    }
    private func pose(_ t: Double) {
        let k = CGFloat(1 - pow(1 - min(max(t / 1.3, 0), 1), 3.4))
        flower.transform = k > 0.9995 ? .identity : CGAffineTransform(rotationAngle: -.pi / 18 * (1 - k)).scaledBy(x: 0.74 + 0.26 * k, y: 0.74 + 0.26 * k)
    }

    var blooming: Bool { link != nil }
    func bloom() {
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }
    private static func soft(_ v: Double) -> CGFloat { let t = CGFloat(min(max(v, 0), 1)); return t * t * (3 - 2 * t) }
    /// Its own clock begins with the first picture that was really shown, and stands still while the phone is too busy to show the next one:
    /// so a slow start can't swallow a part of it.
    @objc private func step(_ l: CADisplayLink) {
        seen += 1
        if seen < 4 { return }
        let now = l.targetTimestamp
        if last > 0 { clock += min(now - last, 1.0 / 30) }
        last = now
        let t = clock
        pose(t)
        if left < 0, t >= 1.2 || (quick && t > 0) { left = t }
        let here = Lily.soft(t / 0.30)
        guard left >= 0 else { flower.alpha = here; return }
        // the flower goes a little ahead of the black, so no song shows through it
        let out = t - left
        flower.alpha = here * (1 - Lily.soft(out / (quick ? 0.10 : 0.28)))
        let k = Lily.soft((out - (quick ? 0.06 : 0.20)) / (quick ? 0.14 : 0.36))
        alpha = 1 - k
        if k >= 1 { link?.invalidate(); link = nil; removeFromSuperview() }
    }
    override func willMove(toWindow w: UIWindow?) { if w == nil { link?.invalidate(); link = nil } }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { quick = true }
}
