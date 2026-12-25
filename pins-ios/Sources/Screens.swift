// The screens: the home feed (main), welcome and sign-in, search, one pin, and pictures full screen.

import AVKit
import UIKit
import WebKit

// MARK: - home, search, welcome, sign-in

@MainActor
enum Screen {
    /// Search results with a scope switcher — Pins · Boards · People · Videos.
    static func search(_ q: String) -> UIViewController {
        Recents.add(q)
        return ScopedSearchVC(q)
    }

    /// The app's root: signed in, a tab bar (Home · Search · Boards · You); signed out, the welcome screen.
    static func root() -> UIViewController {
        if Account.isSignedIn { return MainTabs() }
        let nav = UINavigationController(rootViewController: WelcomeVC())
        nav.delegate = Hero.shared
        return nav
    }
}

/// The bottom tab bar — Home · Search · Boards · You — each its own navigation stack. If Pinterest stops
/// accepting your sign-in, a slim banner above the tabs offers a fresh one (nothing signs you out silently).
final class MainTabs: UITabBarController, UITabBarControllerDelegate {
    private let banner = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        viewControllers = [
            tab(HomeFeedVC(), "Home", "house.fill"),
            tab(SearchVC(), "Search", "magnifyingglass"),
            tab(BoardsVC(), "Boards", "square.grid.2x2.fill"),
            tab(ProfileVC(), "You", "person.crop.circle"),
        ] + (Prefs.privateSection ? [privateTab] : [])
        NotificationCenter.default.addObserver(self, selector: #selector(prefsChanged), name: Prefs.changed, object: nil)
        let a = UITabBarAppearance()
        a.configureWithOpaqueBackground()
        a.backgroundColor = .black
        tabBar.standardAppearance = a
        tabBar.scrollEdgeAppearance = a
        tabBar.tintColor = Style.accent
        tabBar.unselectedItemTintColor = Style.dim

        banner.setTitle("Your Pinterest sign-in expired. Tap to sign in again.", for: .normal)
        banner.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        banner.titleLabel?.numberOfLines = 2
        banner.titleLabel?.textAlignment = .center
        banner.setTitleColor(.white, for: .normal)
        banner.backgroundColor = Style.accent
        banner.isHidden = !Account.expired
        banner.addTarget(self, action: #selector(signInAgain), for: .touchUpInside)
        view.addSubview(banner)
        NotificationCenter.default.addObserver(self, selector: #selector(expiryChanged), name: Account.expiryChanged, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        banner.frame = CGRect(x: 0, y: tabBar.frame.minY - 44, width: view.bounds.width, height: 44)
        view.bringSubviewToFront(banner)
    }

    @objc private func expiryChanged() { banner.isHidden = !Account.expired }

    @objc private func signInAgain() {
        let nav = UINavigationController(rootViewController: LoginVC())
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }

    private func tab(_ vc: UIViewController, _ title: String, _ icon: String) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.delegate = Hero.shared
        n.tabBarItem = UITabBarItem(title: title, image: UIImage(systemName: icon), tag: 0)
        return n
    }

    private lazy var privateTab: UINavigationController = tab(PrivateVC(), "Private", "lock.fill")

    /// The private tab comes and goes with its switch in Settings.
    @objc private func prefsChanged() {
        guard var vcs = viewControllers else { return }
        let has = vcs.contains { $0 === privateTab }
        if Prefs.privateSection, !has { vcs.append(privateTab); setViewControllers(vcs, animated: false) }
        if !Prefs.privateSection, has {
            PrivateGate.lock()
            vcs.removeAll { $0 === privateTab }
            setViewControllers(vcs, animated: false)
        }
    }

    /// Tapping the tab you're on: back to its first screen, then to the top, then refresh.
    func tabBarController(_ t: UITabBarController, shouldSelect vc: UIViewController) -> Bool {
        // leaving the private tab locks it
        if selectedViewController === privateTab, vc !== privateTab { PrivateGate.lock() }
        guard vc === selectedViewController, let nav = vc as? UINavigationController else { return true }
        if nav.viewControllers.count > 1 { return true }            // the system pops to the root
        if let g = nav.viewControllers.first as? GridVC { g.scrollToTopOrRefresh() }
        else if let s = nav.viewControllers.first as? SearchVC { s.focus() }
        else if let b = nav.viewControllers.first as? BoardsVC { b.scrollToTop() }
        return true
    }

    /// For Home Screen quick actions.
    func go(to index: Int) -> UINavigationController? {
        guard let vcs = viewControllers, vcs.indices.contains(index) else { return nil }
        selectedIndex = index
        let nav = vcs[index] as? UINavigationController
        nav?.popToRootViewController(animated: false)
        return nav
    }
}

/// Signed in: your own Pinterest home feed, the main screen. It opens with last time's first page while the
/// fresh one (already requested at launch) arrives.
final class HomeFeedVC: GridVC {
    init() {
        super.init("Home") { bm in
            if let bm { return try await API.home(bm) }
            return try await Warm.freshHome()
        }
        seed = { await Warm.cachedHome() }
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// The "You" tab: your own pins, with Account (Diagnostics, Sign out) in the corner.
final class ProfileVC: GridVC {
    init() {
        super.init("You") { bm in try await API.myPins(bm) }
        allowsSort = true
        onPage = { Saved.record($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        let account = UIBarButtonItem(image: UIImage(systemName: "person.crop.circle"), style: .plain, target: self, action: #selector(account))
        account.accessibilityLabel = "Account"
        extraBarItems = [account]
        super.viewDidLoad()
        pinEditLabel = "Unsave"
        Task { [weak self] in
            if let n = await Account.whoami(), !n.isEmpty { self?.title = "@" + n }
        }
    }

    @objc private func account() {
        let a = UIAlertController(title: "Account", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "Settings", style: .default) { [weak self] _ in
            self?.navigationController?.pushViewController(SettingsVC(), animated: true)
        })
        a.addAction(UIAlertAction(title: "Find in your saves", style: .default) { [weak self] _ in
            self?.navigationController?.pushViewController(FindInSavesVC(), animated: true)
        })
        a.addAction(UIAlertAction(title: "Diagnostics", style: .default) { [weak self] _ in
            self?.navigationController?.pushViewController(DiagnosticsVC(), animated: true)
        })
        a.addAction(UIAlertAction(title: "Sign out", style: .destructive) { _ in Task { await Account.signOut() } })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItems?.last
        present(a, animated: true)
    }
}

/// What the app measured: request times, first pins, video start, scrolling smoothness.
final class DiagnosticsVC: UIViewController {
    private let text = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Diagnostics"
        view.backgroundColor = .black
        text.backgroundColor = .black
        text.textColor = Style.text
        text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        text.isEditable = false
        text.frame = view.bounds
        text.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(text)
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(share))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        text.text = Diag.report
    }

    @objc private func share() {
        let s = UIActivityViewController(activityItems: [Diag.report], applicationActivities: nil)
        s.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(s, animated: true)
    }
}

/// Signed out: a clean welcome with search and a sign-in button.
final class WelcomeVC: UIViewController, UISearchBarDelegate {
    private let bar = UISearchBar()
    private let title1 = UILabel()
    private let subtitle = UILabel()
    private let signIn = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.setNavigationBarHidden(true, animated: false)
        view.backgroundColor = .black
        title1.text = "pins."
        title1.font = .systemFont(ofSize: 52, weight: .bold)
        title1.textColor = .white
        title1.textAlignment = .center
        subtitle.text = "Find ideas. Save what you love."
        subtitle.font = .systemFont(ofSize: 16)
        subtitle.textColor = Style.dim
        subtitle.textAlignment = .center
        subtitle.numberOfLines = 0
        bar.placeholder = "Search Pinterest"
        bar.searchBarStyle = .minimal
        bar.barStyle = .black
        bar.autocorrectionType = .no
        bar.delegate = self
        signIn.setTitle("Sign in", for: .normal)
        signIn.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        signIn.setTitleColor(.white, for: .normal)
        signIn.backgroundColor = Style.accent
        signIn.layer.cornerRadius = 27
        signIn.addTarget(self, action: #selector(tapSignIn), for: .touchUpInside)
        [title1, subtitle, bar, signIn].forEach { view.addSubview($0) }
        let gear = UIButton(type: .system)
        gear.setImage(UIImage(systemName: "gearshape"), for: .normal)
        gear.tintColor = UIColor(white: 0.62, alpha: 1)
        gear.accessibilityLabel = "Settings"
        gear.tag = 11
        gear.addAction(UIAction { [weak self] _ in
            self?.present(UINavigationController(rootViewController: SettingsVC()), animated: true)
        }, for: .touchUpInside)
        view.addSubview(gear)
        let priv = UIButton(type: .system)
        priv.setImage(UIImage(systemName: "lock.fill"), for: .normal)
        priv.tintColor = UIColor(white: 0.62, alpha: 1)
        priv.accessibilityLabel = "Private"
        priv.tag = 12
        priv.isHidden = !Prefs.privateSection
        priv.addAction(UIAction { [weak self] _ in
            let nav = UINavigationController(rootViewController: PrivateVC())
            nav.delegate = Hero.shared
            nav.modalPresentationStyle = .fullScreen
            self?.present(nav, animated: true)
        }, for: .touchUpInside)
        view.addSubview(priv)
        NotificationCenter.default.addObserver(forName: Prefs.changed, object: nil, queue: .main) { [weak priv] _ in
            Task { @MainActor in priv?.isHidden = !Prefs.privateSection }
        }
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard)))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, cx = w / 2
        let mid = view.bounds.height * 0.34
        title1.frame = CGRect(x: 0, y: mid, width: w, height: 60)
        subtitle.frame = CGRect(x: 24, y: mid + 66, width: w - 48, height: 24)
        bar.frame = CGRect(x: 28, y: mid + 118, width: w - 56, height: 56)
        signIn.frame = CGRect(x: cx - 120, y: mid + 190, width: 240, height: 54)
        view.viewWithTag(11)?.frame = CGRect(x: w - 56, y: view.safeAreaInsets.top + 6, width: 44, height: 44)
        view.viewWithTag(12)?.frame = CGRect(x: w - 104, y: view.safeAreaInsets.top + 6, width: 44, height: 44)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    @objc private func dismissKeyboard() { bar.resignFirstResponder() }

    func searchBarSearchButtonClicked(_ b: UISearchBar) {
        let q = (b.text ?? "").trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        b.resignFirstResponder()
        navigationController?.pushViewController(Screen.search(q), animated: true)
    }

    @objc private func tapSignIn() {
        let nav = UINavigationController(rootViewController: LoginVC())
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }
}

/// The Search tab: a search bar over your recent searches (tap to run one, swipe to delete, typing filters them).
final class SearchVC: UIViewController, UISearchBarDelegate, UITableViewDataSource, UITableViewDelegate {
    private let bar = UISearchBar()
    private let table = UITableView(frame: .zero, style: .plain)
    private var rows: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Search"
        navigationItem.backButtonDisplayMode = .minimal
        view.backgroundColor = .black
        bar.placeholder = "Search Pinterest  (try: cake -chocolate)"
        bar.searchBarStyle = .minimal
        bar.barStyle = .black
        bar.autocorrectionType = .no
        bar.delegate = self
        view.addSubview(bar)
        table.backgroundColor = .black
        table.separatorColor = Style.faint
        table.keyboardDismissMode = .onDrag
        table.dataSource = self
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "r")
        view.addSubview(table)
        let gear = UIBarButtonItem(image: UIImage(systemName: "gearshape"), style: .plain, target: self, action: #selector(settings))
        gear.accessibilityLabel = "Settings"
        navigationItem.rightBarButtonItem = gear
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if rows.isEmpty { bar.becomeFirstResponder() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top + 8
        bar.frame = CGRect(x: 8, y: top, width: view.bounds.width - 16, height: 56)
        table.frame = CGRect(x: 0, y: top + 60, width: view.bounds.width, height: view.bounds.height - top - 60)
    }

    func focus() { bar.becomeFirstResponder() }

    /// Runs a search (from a Home Screen quick action, too).
    func run(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        bar.resignFirstResponder()
        navigationController?.pushViewController(Screen.search(t), animated: true)
    }

    private func refresh() {
        rows = Recents.matching(bar.text ?? "")
        table.reloadData()
    }

    @objc private func settings() { navigationController?.pushViewController(SettingsVC(), animated: true) }

    func searchBar(_ b: UISearchBar, textDidChange t: String) { refresh() }
    func searchBarSearchButtonClicked(_ b: UISearchBar) { run(b.text ?? "") }

    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { rows.count }

    func tableView(_ t: UITableView, viewForHeaderInSection s: Int) -> UIView? {
        guard !rows.isEmpty else { return nil }
        let v = UIView()
        let l = UILabel(frame: CGRect(x: 16, y: 8, width: 200, height: 24))
        l.text = "Recent"
        l.font = .systemFont(ofSize: 15, weight: .bold)
        l.textColor = .white
        v.addSubview(l)
        let clear = UIButton(type: .system)
        clear.setTitle("Clear", for: .normal)
        clear.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        clear.tintColor = UIColor(white: 0.62, alpha: 1)
        clear.frame = CGRect(x: t.bounds.width - 76, y: 4, width: 64, height: 32)
        clear.autoresizingMask = [.flexibleLeftMargin]
        clear.addAction(UIAction { [weak self] _ in Recents.clear(); self?.refresh() }, for: .touchUpInside)
        v.addSubview(clear)
        return v
    }

    func tableView(_ t: UITableView, heightForHeaderInSection s: Int) -> CGFloat { rows.isEmpty ? 0 : 40 }

    func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "r", for: ip)
        var cfg = c.defaultContentConfiguration()
        cfg.text = rows[ip.row]
        cfg.textProperties.color = Style.text
        cfg.image = UIImage(systemName: "clock.arrow.circlepath")
        cfg.imageProperties.tintColor = UIColor(white: 0.5, alpha: 1)
        c.contentConfiguration = cfg
        c.backgroundColor = .black
        return c
    }

    func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        run(rows[ip.row])
    }

    func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt ip: IndexPath) -> UISwipeActionsConfiguration? {
        let q = rows[ip.row]
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            Recents.remove(q)
            self?.refresh()
            done(true)
        }])
    }
}

/// Pinterest's own sign-in page. Your password goes only to Pinterest; this app keeps no copy. It notices the
/// moment you're signed in (it watches for the login cookie), so there's no hunting for a Done button.
final class LoginVC: UIViewController, WKNavigationDelegate {
    private var web: WKWebView?
    private var poll: Task<Void, Never>?
    private let hint = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sign in to Pinterest"
        view.backgroundColor = .black
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()
        let w = WKWebView(frame: .zero, configuration: c)
        w.navigationDelegate = self
        w.isOpaque = false
        w.backgroundColor = .black
        view.addSubview(w)
        web = w
        hint.text = "Sign in with your email and password."
        hint.font = .systemFont(ofSize: 13)
        hint.textColor = Style.dim
        hint.textAlignment = .center
        hint.backgroundColor = .black
        view.addSubview(hint)
        w.load(URLRequest(url: URL(string: "https://www.pinterest.com/login/")!))
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(done))
        poll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if await Account.refresh() { self?.finish(); return }
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top
        hint.frame = CGRect(x: 0, y: top, width: view.bounds.width, height: 30)
        web?.frame = CGRect(x: 0, y: top + 30, width: view.bounds.width, height: view.bounds.height - top - 30)
    }

    /// Only web pages open here; app links (and anything that isn't http/https) are blocked.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let scheme = action.request.url?.scheme?.lowercased() ?? ""
        decisionHandler(scheme == "https" || scheme == "http" || scheme == "about" ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { [weak self] in if await Account.refresh() { self?.finish() } }
    }

    @objc private func cancel() { poll?.cancel(); dismiss(animated: true) }

    @objc private func done() {
        Task { [weak self] in
            if await Account.refresh() { self?.finish(); return }
            let a = UIAlertController(title: "Not signed in yet", message: "Sign in on the page first.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            self?.present(a, animated: true)
        }
    }

    private func finish() {
        guard web != nil else { return }
        poll?.cancel()
        web?.navigationDelegate = nil
        web = nil
        UserDefaults.standard.removeObject(forKey: "username")
        dismiss(animated: true)
    }
}

// MARK: - boards

/// The "Boards" tab: a two-column grid of your boards, each a cover with its name and pin count.
final class BoardsVC: UICollectionViewController, UICollectionViewDelegateFlowLayout {
    private var boards: [Board] = []
    private var bookmark: String?
    private var more = true
    private var loading = false
    private var generation = 0
    private let note = UILabel()
    private var archive: BoardArchive?
    private var merger: BoardMerge?
    private var deduper: BoardDedup?

    init() {
        let l = UICollectionViewFlowLayout()
        l.minimumInteritemSpacing = 10
        l.minimumLineSpacing = 16
        l.sectionInset = UIEdgeInsets(top: 12, left: 12, bottom: 24, right: 12)
        super.init(collectionViewLayout: l)
        title = "Boards"
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        collectionView.backgroundColor = .black
        collectionView.indicatorStyle = .white
        collectionView.alwaysBounceVertical = true
        collectionView.register(BoardCard.self, forCellWithReuseIdentifier: "b")
        note.textColor = Style.dim
        note.font = .systemFont(ofSize: 15)
        note.numberOfLines = 0
        note.textAlignment = .center
        collectionView.backgroundView = note
        let r = UIRefreshControl()
        r.tintColor = .gray
        r.addTarget(self, action: #selector(reload), for: .valueChanged)
        collectionView.refreshControl = r
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(newBoard))
        let extras = UIBarButtonItem(image: UIImage(systemName: "sparkles"), menu: UIMenu(title: "", children: [
            UIAction(title: "Rediscover", image: UIImage(systemName: "rectangle.stack")) { [weak self] _ in self?.rediscover(nil) },
            UIAction(title: "Smart boards", image: UIImage(systemName: "wand.and.stars")) { [weak self] _ in
                self?.navigationController?.pushViewController(SmartBoardsVC(), animated: true)
            },
            UIAction(title: "Find in your saves", image: UIImage(systemName: "magnifyingglass")) { [weak self] _ in
                self?.navigationController?.pushViewController(FindInSavesVC(), animated: true)
            },
        ]))
        extras.accessibilityLabel = "Rediscover, smart boards and find"
        navigationItem.leftBarButtonItem = extras
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if boards.isEmpty, !loading { reload() } else { collectionView.reloadData() }
    }

    func scrollToTop() {
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: true)
    }

    /// Rediscover: your saves (or one board's pins), one card at a time.
    private func rediscover(_ b: Board?) {
        if let b {
            flash("Gathering “\(b.name)”…")
            Task { [weak self] in
                guard let pins = try? await BoardTools.allPins(b, cap: 200), let self else { return }
                self.navigationController?.pushViewController(RediscoverVC(pins), animated: true)
            }
            return
        }
        if Saved.count >= 10 { navigationController?.pushViewController(RediscoverVC(Saved.all), animated: true); return }
        flash("Gathering your saves…")
        Task { [weak self] in
            var bm: String?
            for _ in 0 ..< 3 {
                guard let page = try? await API.myPins(bm) else { break }
                Saved.record(page.items)
                bm = page.next
                if bm == nil { break }
            }
            self?.navigationController?.pushViewController(RediscoverVC(Saved.all), animated: true)
        }
    }

    @objc private func reload() {
        generation += 1
        bookmark = nil
        more = true
        loading = false
        load(first: true)
    }

    private func load(first: Bool) {
        guard more, !loading else { return }
        loading = true
        if boards.isEmpty { note.text = "Loading…" }
        let gen = generation
        let bm0 = first ? nil : bookmark
        Task { [weak self] in
            let r: Result<Page<Board>, Error>
            do { r = .success(try await API.boards(bm0)) } catch { r = .failure(error) }
            guard let s = self, gen == s.generation else { return }
            s.loading = false
            s.collectionView.refreshControl?.endRefreshing()
            switch r {
            case .success(let page):
                let bs = page.items, bm = page.next
                s.boards = PinnedBoards.order(first ? bs : s.boards + bs)
                s.bookmark = bm
                s.more = bm != nil && !bs.isEmpty
                s.note.text = s.boards.isEmpty ? "No boards yet." : nil
                s.collectionView.reloadData()
            case .failure(let e):
                if first { s.boards = []; s.collectionView.reloadData() }
                s.more = false
                s.note.text = s.boards.isEmpty ? describe(e) : nil
            }
        }
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let w = floor((cv.bounds.width - 12 * 2 - 10) / 2)
        return CGSize(width: w, height: w + 46)   // square cover + name + count
    }

    override func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { boards.count }

    override func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "b", for: ip) as! BoardCard
        c.show(boards[ip.item])
        return c
    }

    override func collectionView(_ cv: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt ip: IndexPath) {
        if more, !loading, ip.item >= boards.count - 4 { load(first: false) }
    }

    override func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        let b = boards[ip.item]
        navigationController?.pushViewController(BoardsVC.feed(b), animated: true)
    }

    /// One of your boards: its pins (kept offline if you asked, used when there's no connection), sortable by
    /// colour, with "More ideas" in the bar.
    static func feed(_ b: Board) -> GridVC {
        let feed = GridVC(b.name) { bm in
            do { return try await API.boardFeed(b.id, bm) } catch {
                if bm == nil, let kept = Offline.shared.pins(b.id) { return Page(items: kept, next: nil) }
                throw error
            }
        }
        feed.pinEditLabel = "Remove from board"      // long-press a pin to take it out of this board…
        feed.pinEditAllowsMove = true                // …or move it to another board
        feed.allowsSort = true
        feed.onPage = { Saved.record($0, board: b.name, boardID: b.id) }
        let ideas = UIBarButtonItem(image: UIImage(systemName: "lightbulb"), style: .plain, target: nil, action: nil)
        ideas.accessibilityLabel = "More ideas"
        ideas.primaryAction = UIAction(image: UIImage(systemName: "lightbulb")) { [weak feed] _ in
            feed?.navigationController?.pushViewController(GridVC("More ideas") { bm in try await API.boardMoreIdeas(b.id, bm) }, animated: true)
        }
        feed.extraBarItems = [ideas]
        return feed
    }

    // MARK: make / rename / delete your boards (＋ to create, long-press a board to edit it)

    @objc private func newBoard() {
        let a = UIAlertController(title: "New board", message: nil, preferredStyle: .alert)
        a.addTextField { tf in tf.placeholder = "Name"; tf.autocapitalizationType = .words; tf.returnKeyType = .done }
        let create: (Bool) -> Void = { [weak self, weak a] secret in
            let name = a?.textFields?.first?.text ?? ""
            Task { [weak self] in
                do { _ = try await API.createBoard(name, secret: secret); self?.reload() } catch { self?.say(describe(error)) }
            }
        }
        a.addAction(UIAlertAction(title: "Create", style: .default) { _ in create(false) })
        a.addAction(UIAlertAction(title: "Create secret", style: .default) { _ in create(true) })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    override func collectionView(_ cv: UICollectionView, contextMenuConfigurationForItemAt ip: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard boards.indices.contains(ip.item) else { return nil }
        let b = boards[ip.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            let kept = Offline.shared.isKept(b.id)
            let tools = UIMenu(title: "", options: .displayInline, children: [
                UIAction(title: PinnedBoards.contains(b) ? "Unpin from top" : "Pin to top", image: UIImage(systemName: PinnedBoards.contains(b) ? "pin.slash" : "pin")) { [weak self] _ in
                    PinnedBoards.toggle(b)
                    guard let self else { return }
                    self.boards = PinnedBoards.order(self.boards)
                    self.collectionView.reloadData()
                },
                UIAction(title: "Rediscover this board", image: UIImage(systemName: "rectangle.stack")) { [weak self] _ in self?.rediscover(b) },
                UIAction(title: kept ? "Stop keeping offline" : "Keep offline", image: UIImage(systemName: kept ? "icloud.slash" : "arrow.down.circle")) { [weak self] _ in
                    guard let self else { return }
                    BoardTools.keepOffline(b, from: self)
                },
                UIAction(title: "Find look-alikes", image: UIImage(systemName: "square.on.square")) { [weak self] _ in
                    guard let self else { return }
                    BoardTools.lookAlikes(b, from: self)
                },
                UIAction(title: "Suggested groups", image: UIImage(systemName: "rectangle.3.group")) { [weak self] _ in
                    guard let self else { return }
                    BoardTools.suggestedGroups(b, from: self)
                },
                UIAction(title: "Make a poster", image: UIImage(systemName: "photo.on.rectangle")) { [weak self] _ in
                    guard let self else { return }
                    BoardTools.poster(b, from: self)
                },
                UIAction(title: "Share as QR code", image: UIImage(systemName: "qrcode")) { [weak self] _ in
                    guard let self else { return }
                    BoardTools.qr(b, from: self)
                },
            ])
            return UIMenu(title: b.name, children: [
                tools,
                UIAction(title: "Download all to Photos", image: UIImage(systemName: "square.and.arrow.down")) { [weak self] _ in self?.downloadAll(b) },
                UIAction(title: "Sections", image: UIImage(systemName: "square.grid.3x3")) { [weak self] _ in self?.openSections(b) },
                UIAction(title: "More ideas", image: UIImage(systemName: "sparkles")) { [weak self] _ in self?.openMoreIdeas(b) },
                UIAction(title: "Merge into another board…", image: UIImage(systemName: "arrow.triangle.merge")) { [weak self] _ in self?.merge(b) },
                UIAction(title: "Remove duplicates", image: UIImage(systemName: "square.on.square.dashed")) { [weak self] _ in self?.removeDuplicates(b) },
                UIAction(title: "Rename…", image: UIImage(systemName: "pencil")) { [weak self] _ in self?.rename(b) },
                UIAction(title: b.isSecret ? "Make public" : "Make secret", image: UIImage(systemName: b.isSecret ? "lock.open" : "lock")) { [weak self] _ in self?.setSecret(b, !b.isSecret) },
                UIAction(title: "Delete board", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.confirmDelete(b) },
            ])
        }
    }

    private func rename(_ b: Board) {
        let a = UIAlertController(title: "Rename board", message: nil, preferredStyle: .alert)
        a.addTextField { tf in tf.text = b.name; tf.autocapitalizationType = .words; tf.clearButtonMode = .whileEditing }
        a.addAction(UIAlertAction(title: "Rename", style: .default) { [weak self, weak a] _ in
            let name = a?.textFields?.first?.text ?? ""
            Task { [weak self] in
                do { try await API.renameBoard(b, to: name); self?.reload() } catch { self?.say(describe(error)) }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func setSecret(_ b: Board, _ secret: Bool) {
        Task { [weak self] in
            do { try await API.setBoardPrivacy(b, secret: secret); self?.reload() } catch { self?.say(describe(error)) }
        }
    }

    /// Save every image on a board to Photos, with a live count and a Stop button.
    private func downloadAll(_ b: Board) {
        let a = UIAlertController(title: "Saving “\(b.name)”", message: "Preparing…", preferredStyle: .alert)
        var stopped = false
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { [weak self] _ in stopped = true; self?.archive?.cancel() })
        present(a, animated: true)
        let arch = BoardArchive(boardID: b.id, progress: { [weak a] msg in a?.message = msg }, done: { [weak self, weak a] summary in
            self?.archive = nil
            guard let self = self else { return }
            if stopped {
                // the Stop button already dismissed the alert — show the summary once it has gone
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.say(summary) }
            } else {
                a?.dismiss(animated: true) { self.say(summary) }
            }
        })
        archive = arch
        arch.start()
    }

    // MARK: merge two boards into one, then (optionally) rename it

    private func merge(_ from: Board) {
        let picker = BoardPickerVC(title: "Merge into…") { [weak self] target in
            guard let self = self, let target = target else { return }
            guard target.id != from.id else { self.say("Pick a different board to merge into."); return }
            self.runMerge(from: from, into: target)
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    private func runMerge(from: Board, into target: Board) {
        let a = UIAlertController(title: "Merging “\(from.name)” into “\(target.name)”", message: "Preparing…", preferredStyle: .alert)
        var stopped = false
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { [weak self] _ in stopped = true; self?.merger?.cancel() })
        present(a, animated: true)
        let m = BoardMerge(fromBoardID: from.id, toBoardID: target.id,
            progress: { [weak a] msg in a?.message = msg },
            done: { [weak self, weak a] moved, failed, removedSource, error in
                self?.merger = nil
                guard let self = self else { return }
                let finish: () -> Void = {
                    self.reload()
                    if let error = error {
                        self.say("Couldn't merge — \(error)")
                    } else if failed == 0 && !stopped {
                        var msg = "Moved \(moved) pin\(moved == 1 ? "" : "s") into “\(target.name)”."
                        if removedSource { msg += " “\(from.name)” was emptied and removed." }
                        self.offerRename(target, message: msg)
                    } else {
                        var msg = "Moved \(moved) pin\(moved == 1 ? "" : "s") into “\(target.name)”."
                        if failed > 0 { msg += " \(failed) couldn’t be moved, so “\(from.name)” was kept." }
                        self.say((stopped ? "Stopped. " : "") + msg)
                    }
                }
                if stopped { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: finish) }
                else { a?.dismiss(animated: true) { finish() } }
            })
        merger = m
        m.start()
    }

    private func offerRename(_ b: Board, message: String) {
        let a = UIAlertController(title: "Merged", message: message + "\n\nRename this board?", preferredStyle: .alert)
        a.addTextField { tf in tf.text = b.name; tf.autocapitalizationType = .words; tf.clearButtonMode = .whileEditing }
        a.addAction(UIAlertAction(title: "Rename", style: .default) { [weak self, weak a] _ in
            let name = a?.textFields?.first?.text ?? ""
            Task { [weak self] in
                do { try await API.renameBoard(b, to: name); self?.reload() } catch { self?.say(describe(error)) }
            }
        })
        a.addAction(UIAlertAction(title: "Keep name", style: .cancel))
        present(a, animated: true)
    }

    // MARK: remove duplicate pins from a board (keep one of each)

    private func removeDuplicates(_ b: Board) {
        let scan = UIAlertController(title: "“\(b.name)”", message: "Scanning for duplicates…", preferredStyle: .alert)
        let d = BoardDedup(boardID: b.id)
        scan.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in d.cancel() })
        deduper = d
        present(scan, animated: true)
        d.scan(progress: { [weak scan] msg in scan?.message = msg }) { [weak self, weak scan] count, error in
            guard let self = self else { return }
            scan?.dismiss(animated: true) {
                if let error = error { self.deduper = nil; self.say("Couldn't scan — \(error)"); return }
                if count == 0 { self.deduper = nil; self.say("No duplicates found in “\(b.name)”."); return }
                let c = UIAlertController(title: "\(count) duplicate\(count == 1 ? "" : "s") found",
                                         message: "Remove \(count == 1 ? "it" : "them") and keep one of each?", preferredStyle: .alert)
                c.addAction(UIAlertAction(title: "Remove", style: .destructive) { _ in
                    let prog = UIAlertController(title: "Removing duplicates", message: "0 of \(count)…", preferredStyle: .alert)
                    prog.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in d.cancel() })
                    self.present(prog, animated: true) {
                        d.removeFound(progress: { [weak prog] msg in prog?.message = msg }) { [weak self, weak prog] removed, failed in
                            self?.deduper = nil
                            prog?.dismiss(animated: true) {
                                guard let self = self else { return }
                                var msg = "Removed \(removed) duplicate\(removed == 1 ? "" : "s")."
                                if failed > 0 { msg += " \(failed) couldn’t be removed." }
                                self.reload(); self.say(msg)
                            }
                        }
                    }
                })
                c.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in self.deduper = nil })
                self.present(c, animated: true)
            }
        }
    }

    private func openSections(_ b: Board) {
        navigationController?.pushViewController(SectionsVC(board: b), animated: true)
    }

    private func openMoreIdeas(_ b: Board) {
        let feed = GridVC("More ideas") { bm in try await API.boardMoreIdeas(b.id, bm) }
        navigationController?.pushViewController(feed, animated: true)
    }

    private func confirmDelete(_ b: Board) {
        let a = UIAlertController(title: "Delete “\(b.name)”?",
                                 message: "This removes the board and everything saved in it. It can't be undone.",
                                 preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "Delete board", style: .destructive) { [weak self] _ in
            Task { [weak self] in
                do { try await API.deleteBoard(b.id); self?.reload() } catch { self?.say(describe(error)) }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func say(_ t: String) {
        flash(t)   // non-blocking toast, no OK to tap
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        Pictures.shared.forget()
    }
}

/// One board: a rounded cover picture with its name and pin count underneath.
final class BoardCard: UICollectionViewCell {
    private let cover = UIImageView()
    private let name = UILabel()
    private let count = UILabel()
    private var task: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        cover.contentMode = .scaleToFill              // corners are drawn into the picture
        cover.layer.cornerRadius = 16
        cover.layer.backgroundColor = Style.card.cgColor
        contentView.addSubview(cover)
        name.font = .systemFont(ofSize: 14, weight: .semibold)
        name.textColor = .white
        name.numberOfLines = 1
        count.font = .systemFont(ofSize: 12)
        count.textColor = Style.dim
        contentView.addSubview(name)
        contentView.addSubview(count)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        cover.frame = CGRect(x: 0, y: 0, width: w, height: w)
        name.frame = CGRect(x: 2, y: w + 5, width: w - 4, height: 18)
        count.frame = CGRect(x: 2, y: w + 24, width: w - 4, height: 16)
    }

    func show(_ b: Board) {
        task?.cancel()
        cover.image = nil
        name.text = (b.isSecret ? "🔒 " : "") + b.name
        let pinned = PinnedBoards.contains(b) ? "📌 " : ""
        count.text = Prefs.calm ? (pinned.isEmpty ? nil : "📌 Pinned") : pinned + (b.pinCount == 1 ? "1 pin" : "\(b.pinCount) pins")
        guard let u = b.cover else { return }
        let side = floor((UIScreen.main.bounds.width - 12 * 2 - 10) / 2)   // the card width BoardsVC lays out
        let r = PictureRequest.tile(u, size: CGSize(width: side, height: side), corner: 16, scale: UIScreen.main.scale)
        if let img = Pictures.shared.cached(r) { cover.image = img; return }
        task = Task { [weak self] in
            guard let img = await Pictures.shared.load(r), !Task.isCancelled else { return }
            self?.cover.image = img
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        task = nil
        cover.image = nil
    }
}

/// A modal list of your boards for choosing where to save a pin.
final class BoardPickerVC: UITableViewController {
    private var boards: [Board] = []
    private var note = "Loading…"
    private let onPick: (Board?) -> Void
    private let pickTitle: String

    init(title: String = "Save to board", onPick: @escaping (Board?) -> Void) {
        self.pickTitle = title
        self.onPick = onPick
        super.init(style: .plain)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = pickTitle
        view.backgroundColor = .black
        tableView.backgroundColor = .black
        tableView.separatorColor = Style.faint
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "b")
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
        load()
    }

    private func load() {
        Task { [weak self] in
            let r: Result<Page<Board>, Error>
            do { r = .success(try await API.boards(nil)) } catch { r = .failure(error) }
            guard let s = self else { return }
            switch r {
            case .success(let page): s.boards = page.items; s.note = page.items.isEmpty ? "No boards yet. Tap ＋ New board." : ""
            case .failure(let e): s.note = describe(e)
            }
            s.tableView.reloadData()
        }
    }

    @objc private func cancel() { onPick(nil); dismiss(animated: true) }

    // Row 0 is always "＋ New board…"; the rest are your boards (or one status line while loading /
    // when you have none).
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { 1 + (boards.isEmpty ? 1 : boards.count) }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "b", for: ip)
        c.backgroundColor = .black
        var cfg = c.defaultContentConfiguration()
        cfg.secondaryText = nil
        if ip.row == 0 {
            cfg.text = "＋  New board…"
            cfg.textProperties.color = Style.accent
            c.selectionStyle = .default
        } else if boards.isEmpty {
            cfg.text = note
            cfg.textProperties.color = Style.dim
            c.selectionStyle = .none
        } else {
            let b = boards[ip.row - 1]
            cfg.text = (b.isSecret ? "🔒 " : "") + b.name
            cfg.secondaryText = b.pinCount == 1 ? "1 pin" : "\(b.pinCount) pins"
            cfg.textProperties.color = .white
            cfg.secondaryTextProperties.color = Style.dim
            c.selectionStyle = .default
        }
        c.contentConfiguration = cfg
        return c
    }

    override func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        if ip.row == 0 { newBoard(); return }
        guard !boards.isEmpty, boards.indices.contains(ip.row - 1) else { return }
        onPick(boards[ip.row - 1])
        dismiss(animated: true)
    }

    /// Make a new board right here, then pick it — so a pin saves/moves straight onto the new board.
    private func newBoard() {
        let a = UIAlertController(title: "New board", message: nil, preferredStyle: .alert)
        a.addTextField { tf in tf.placeholder = "Name"; tf.autocapitalizationType = .words; tf.returnKeyType = .done }
        let create: (Bool) -> Void = { [weak self, weak a] secret in
            guard let self = self else { return }
            let name = (a?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            Task { [weak self] in
                guard let self else { return }
                do {
                    let board = try await API.createBoard(name, secret: secret)
                    if board.id.isEmpty { self.load(); return }   // created, but no id came back: refresh the list
                    self.onPick(board)
                    self.dismiss(animated: true)
                } catch {
                    self.note = describe(error)
                    self.tableView.reloadData()
                }
            }
        }
        a.addAction(UIAlertAction(title: "Create", style: .default) { _ in create(false) })
        a.addAction(UIAlertAction(title: "Create secret", style: .default) { _ in create(true) })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }
}

// MARK: - pictures, full screen

/// Swipe between pictures, pinch to zoom. Only the picture on screen and its neighbours are kept.
final class ViewerVC: UIViewController, UIScrollViewDelegate {
    private let urls: [URL]
    private let pager = UIScrollView()
    private var pages: [ZoomPage] = []
    private let counter = UILabel()
    private var current = -1

    private let start: Int

    init(_ urls: [URL], start: Int = 0) {
        self.urls = urls
        self.start = min(max(0, start), max(0, urls.count - 1))
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError() }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.delegate = self
        pager.contentInsetAdjustmentBehavior = .never
        view.addSubview(pager)
        for _ in urls {
            let p = ZoomPage()
            pages.append(p)
            pager.addSubview(p)
        }
        let close = UIButton(type: .system)
        close.setTitle("Close", for: .normal)
        close.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        close.tintColor = .white
        close.frame = CGRect(x: 16, y: 20, width: 70, height: 40)
        close.addTarget(self, action: #selector(done), for: .touchUpInside)
        view.addSubview(close)
        counter.textColor = UIColor(white: 0.7, alpha: 1)
        counter.font = .systemFont(ofSize: 15)
        counter.textAlignment = .right
        view.addSubview(counter)
        let down = UISwipeGestureRecognizer(target: self, action: #selector(done))
        down.direction = .down
        view.addGestureRecognizer(down)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        pager.frame = b
        pager.contentSize = CGSize(width: b.width * CGFloat(urls.count), height: b.height)
        for (i, p) in pages.enumerated() { p.frame = CGRect(x: b.width * CGFloat(i), y: 0, width: b.width, height: b.height) }
        if current < 0, start > 0 { pager.contentOffset = CGPoint(x: b.width * CGFloat(start), y: 0) }
        counter.frame = CGRect(x: b.width - 116, y: 20, width: 100, height: 40)
        show(Int(round(pager.contentOffset.x / max(b.width, 1))))
    }

    func scrollViewDidEndDecelerating(_ s: UIScrollView) {
        show(Int(round(s.contentOffset.x / max(s.bounds.width, 1))))
    }

    private func show(_ i: Int) {
        let i = max(0, min(i, urls.count - 1))
        guard i != current else { return }
        current = i
        counter.text = urls.count > 1 ? "\(i + 1) of \(urls.count)" : ""
        let px = max(view.bounds.width, view.bounds.height) * UIScreen.main.scale
        for (k, p) in pages.enumerated() {
            if abs(k - i) <= 1 { p.show(urls[k], px: px) } else { p.clear() }
        }
    }

    @objc private func done() { dismiss(animated: true) }
}

final class ZoomPage: UIScrollView, UIScrollViewDelegate {
    private let iv = UIImageView()
    private var url: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        iv.contentMode = .scaleAspectFit
        addSubview(iv)
        let dbl = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        dbl.numberOfTapsRequired = 2
        addGestureRecognizer(dbl)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale == 1 { iv.frame = bounds }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { iv }

    @objc private func toggleZoom() { setZoomScale(zoomScale > 1 ? 1 : 2.5, animated: true) }

    func show(_ u: URL, px: CGFloat) {
        guard url != u else { return }
        url = u
        let r = PictureRequest.fit(u.absoluteString, maxPoints: px / UIScreen.main.scale, scale: UIScreen.main.scale)
        if let img = Pictures.shared.cached(r) { iv.image = img; return }
        Task { [weak self] in
            guard let img = await Pictures.shared.load(r), let s = self, s.url == u else { return }
            s.iv.image = img
        }
    }

    func clear() {
        url = nil
        iv.image = nil
        zoomScale = 1
    }
}

