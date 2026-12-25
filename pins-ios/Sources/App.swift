// yrs. pins: Pinterest for iPhone, light. Native UIKit, no libraries, no ads, no tracking.
// Signed in, the main screen is your own home feed; signed out, it's search. The first request leaves
// before any screen is built, pictures are decoded off the main thread at the size they're shown, and
// last time's home page is on screen at once.

import BackgroundTasks
import CoreSpotlight
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = Diag.launched     // start the launch clock now (it's read later for "first pins")
        registerRefresh()     // must happen before launching ends
        KeptFiles.warm()      // your saves, notes and hidden pins are read in the background
        Warm.start()          // home page 1 and the picture connection start now, in parallel with building the UI
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = .black
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar

        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = .black
        w.overrideUserInterfaceStyle = .dark
        w.tintColor = .white
        w.rootViewController = Screen.root()
        w.makeKeyAndVisible()
        window = w
        // signing in or out swaps the whole root between the tab bar and the welcome screen
        NotificationCenter.default.addObserver(self, selector: #selector(accountChanged), name: Account.changed, object: nil)
        // the sign-in cookies may already be there from last time
        Task { await Account.refresh() }
        Pictures.shared.trimDisk()
        FrameMeter.shared.start()
        demo()
        // opened from a Home Screen quick action: handled here, so iOS mustn't call performActionFor as well
        if let item = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            DispatchQueue.main.async { [weak self] in _ = self?.handle(item) }
            return false
        }
        return true
    }

    // MARK: Home Screen quick actions (press and hold the icon)

    func applicationWillResignActive(_ application: UIApplication) {
        PrivacyCover.show(on: window)      // the private section never shows in the app switcher
        updateQuickActions()
    }

    func applicationDidBecomeActive(_ application: UIApplication) { PrivacyCover.hide() }

    private func updateQuickActions() {
        var items = [UIApplicationShortcutItem(type: "search", localizedTitle: "Search", localizedSubtitle: nil,
                                               icon: UIApplicationShortcutIcon(systemImageName: "magnifyingglass"))]
        if let q = Recents.items.first {
            items.append(UIApplicationShortcutItem(type: "recent", localizedTitle: q, localizedSubtitle: "Search again",
                                                   icon: UIApplicationShortcutIcon(systemImageName: "clock.arrow.circlepath"), userInfo: ["q": q as NSString]))
        }
        if Account.isSignedIn {
            items.append(UIApplicationShortcutItem(type: "boards", localizedTitle: "Your boards", localizedSubtitle: nil,
                                                   icon: UIApplicationShortcutIcon(systemImageName: "square.grid.2x2")))
            if let b = LastBoard.current {
                items.append(UIApplicationShortcutItem(type: "board", localizedTitle: b.name, localizedSubtitle: "Last board you saved to",
                                                       icon: UIApplicationShortcutIcon(systemImageName: "pin"), userInfo: ["id": b.id as NSString]))
            }
        }
        UIApplication.shared.shortcutItems = items
    }

    func application(_ application: UIApplication, performActionFor item: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        completionHandler(handle(item))
    }

    private func handle(_ item: UIApplicationShortcutItem) -> Bool {
        let tabs = window?.rootViewController as? MainTabs
        switch item.type {
        case "search", "recent":
            let q = item.userInfo?["q"] as? String
            if let tabs, let nav = tabs.go(to: 1), let s = nav.viewControllers.first as? SearchVC {
                if let q { s.loadViewIfNeeded(); s.run(q) } else { s.focus() }
            } else if let nav = topNav() {
                nav.popToRootViewController(animated: false)
                if let q { nav.pushViewController(Screen.search(q), animated: false) }
            }
            return true
        case "boards":
            _ = tabs?.go(to: 2)
            return tabs != nil
        case "board":
            guard let tabs, let nav = tabs.go(to: 2), let b = LastBoard.current else { return false }
            nav.pushViewController(BoardsVC.feed(b), animated: false)
            return true
        default: return false
        }
    }

    // MARK: Spotlight (pins you've saved show up in iPhone search)

    func application(_ application: UIApplication, continue activity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        guard activity.activityType == CSSearchableItemActionType,
              let key = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              let pin = Saved.pin(forKey: key), let nav = topNav() else { return false }
        nav.pushViewController(PinPager([pin], index: 0), animated: false)
        return true
    }

    // MARK: background refresh (home feed ready before you open the app)

    private static let refreshID = "com.yrs.pins.refresh"

    private func registerRefresh() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: AppDelegate.refreshID, using: .main) { task in
            AppDelegate.scheduleRefresh()
            let job = Task { @MainActor in
                let ok = (try? await Warm.freshHome()) != nil
                task.setTaskCompleted(success: ok)
            }
            task.expirationHandler = { job.cancel() }
        }
    }

    private static func scheduleRefresh() {
        let r = BGAppRefreshTaskRequest(identifier: refreshID)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 3 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }

    @objc private func accountChanged() {
        guard let w = window else { return }
        let root = Screen.root()
        UIView.transition(with: w, duration: 0.25, options: .transitionCrossDissolve) { w.rootViewController = root }
    }

    /// The navigation stack currently on screen (the selected tab, or the welcome stack).
    private func topNav() -> UINavigationController? {
        if let tabs = window?.rootViewController as? UITabBarController { return tabs.selectedViewController as? UINavigationController }
        return window?.rootViewController as? UINavigationController
    }

    /// Only for the screenshots taken with each build: `-demo search:cats` or `-demo pin:cats`.
    private func demo() {
        guard let d = UserDefaults.standard.string(forKey: "demo"), let colon = d.firstIndex(of: ":"), let nav = topNav() else { return }
        let kind = d[..<colon], arg = String(d[d.index(after: colon)...])
        switch kind {
        case "search": nav.pushViewController(Screen.search(arg), animated: false)
        case "pin", "video":
            Task {
                guard let page = try? await API.search(arg, scope: kind == "video" ? "videos" : "pins", nil) else { return }
                let list = kind == "video" ? page.items.filter(\.isVideo) : page.items
                if let p = list.first(where: { !$0.title.isEmpty }) ?? list.first { nav.pushViewController(PinPager([p], index: 0), animated: false) }
            }
        case "gallery":
            // a multi-photo pin (its photos fetched when the search reply leaves them out)
            Task {
                guard let page = try? await API.search(arg, nil) else { return }
                var pick = page.items.first(where: \.isGallery)
                if pick == nil, let p = page.items.first(where: \.needsSlides), let full = try? await API.pin(p.id) { pick = p.withSlides(of: full) }
                let galleries = page.items.filter(\.isGallery).count, partial = page.items.filter(\.needsSlides).count
                if let p = pick ?? page.items.first {
                    nav.pushViewController(PinPager([p], index: 0), animated: false)
                    // for the screenshot: what the reply held, so a missing counter can be told apart from a bug
                    Toast.show("demo: \(p.slides.count) photos · \(galleries) multi-photo pins, \(partial) partial, of \(page.items.count)", actions: [], hold: 30)
                }
            }
        case "settings": nav.pushViewController(SettingsVC(), animated: false)
        case "private":
            // the simulator has no passcode, so this shows the lock screen and its "set a passcode" note
            let p = UINavigationController(rootViewController: PrivateVC())
            p.modalPresentationStyle = .fullScreen
            nav.present(p, animated: false)
        case "focus":
            Task {
                guard let page = try? await API.search(arg, nil), !page.items.isEmpty else { return }
                nav.present(FocusVC(page.items, start: 0), animated: false)
            }
        case "diag":
            nav.pushViewController(Screen.search(arg), animated: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { nav.pushViewController(DiagnosticsVC(), animated: false) }
        default: break
        }
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        PrivateGate.lock()                 // leaving the app locks the private section
        updateQuickActions()
        KeptFiles.flushAll()  // notes, stars and saves written before iOS may end the app
        if Account.isSignedIn { AppDelegate.scheduleRefresh() }
        if !Player.shared.pipActive { Player.shared.pause() }
        Pictures.shared.forget()
        malloc_zone_pressure_relief(nil, 0)
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) { Pictures.shared.forget() }
}
