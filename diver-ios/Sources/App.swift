// Diver. One screen: the name, one bar, and the songs. A tap downloads.
import AudioToolbox
import UIKit

@main final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds), s = Screen(); w.backgroundColor = .black; w.overrideUserInterfaceStyle = .dark; w.rootViewController = s; w.makeKeyAndVisible(); window = w
        Jobs.shared.wake()
        Task { _ = try? await Tube.visitor() }                  // so the first search doesn't have to
        #if DEMO
        Demo.run(s)
        #endif
        return true
    }
    /// Shared from another app: diver://get?v=…, and it downloads by itself.
    func application(_ a: UIApplication, open u: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard let id = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value, id.count == 11 else { return false }
        (window?.rootViewController as? Screen)?.given(id); return true
    }
    func applicationDidEnterBackground(_ a: UIApplication) { Jobs.shared.left() }
    func applicationWillEnterForeground(_ a: UIApplication) { Jobs.shared.back() }
}

enum Look {
    static let grey = UIColor(red: 0.53, green: 0.56, blue: 0.60, alpha: 1), quiet = UIColor(red: 0.49, green: 0.52, blue: 0.56, alpha: 1), blue = UIColor(red: 0.17, green: 0.71, blue: 1, alpha: 1)
    static func font(_ n: CGFloat, _ w: String = "Regular") -> UIFont { UIFont(name: "Inter-\(w)", size: n) ?? .systemFont(ofSize: n, weight: w == "Regular" ? .regular : w == "Medium" ? .medium : .semibold) }
    /// The figures all equally wide, so a number that runs doesn't tremble.
    static func figures(_ n: CGFloat) -> UIFont { UIFont(descriptor: font(n).fontDescriptor.addingAttributes([.featureSettings: [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType, UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]]), size: n) }
    /// The one small knock an iPhone 6s can give.
    static func knock() { AudioServicesPlaySystemSound(1519) }
}

final class Screen: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    let word = UIImageView(image: UIImage(named: "word.jpg")), bar = UIView(), field = UITextField(), cross = UIButton(type: .custom), say = UILabel(), clear = UIButton(type: .custom), table = UITableView()
    private(set) var found: [Song] = [], shown: [Song] = [], asked = ""
    private var asking: Task<Void, Never>?, note: String?, open: String?
    var searching: Bool { !asked.isEmpty }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black
        word.contentMode = .scaleAspectFit; word.isAccessibilityElement = true; word.accessibilityLabel = "Diver"
        bar.backgroundColor = UIColor(red: 0.067, green: 0.078, blue: 0.094, alpha: 1); bar.layer.cornerRadius = 14; bar.layer.cornerCurve = .continuous
        field.attributedPlaceholder = NSAttributedString(string: "Search or paste a link", attributes: [.foregroundColor: UIColor(red: 0.44, green: 0.46, blue: 0.50, alpha: 1), .font: Look.font(18)])
        field.font = Look.font(18, "Medium"); field.textColor = .white; field.tintColor = Look.blue; field.returnKeyType = .search; field.autocorrectionType = .no; field.autocapitalizationType = .none; field.spellCheckingType = .no; field.keyboardAppearance = .dark; field.delegate = self
        field.addTarget(self, action: #selector(typed), for: .editingChanged); field.addTarget(self, action: #selector(turned), for: [.editingDidBegin, .editingDidEnd])
        cross.setImage(Screen.mark(20) { $0.move(to: CGPoint(x: 4, y: 4)); $0.addLine(to: CGPoint(x: 16, y: 16)); $0.move(to: CGPoint(x: 16, y: 4)); $0.addLine(to: CGPoint(x: 4, y: 16)) }, for: .normal); cross.tintColor = Look.grey; cross.accessibilityLabel = "Clear the search"; cross.isHidden = true; cross.addTarget(self, action: #selector(home), for: .touchUpInside)
        say.font = Look.font(14); say.textColor = Look.quiet
        clear.titleLabel?.font = Look.font(14); clear.setTitle("Clear", for: .normal); clear.setTitleColor(Look.grey, for: .normal); clear.setTitleColor(.white, for: .highlighted); clear.contentHorizontalAlignment = .right; clear.addTarget(self, action: #selector(empty), for: .touchUpInside)
        table.backgroundColor = .black; table.separatorStyle = .none; table.rowHeight = 78; table.dataSource = self; table.delegate = self; table.keyboardDismissMode = .onDrag; table.showsVerticalScrollIndicator = false; table.contentInset.bottom = 24; table.register(Row.self, forCellReuseIdentifier: "r")
        let h = UILongPressGestureRecognizer(target: self, action: #selector(held(_:))); h.minimumPressDuration = 0.4; table.addGestureRecognizer(h)
        for v in [table, word, bar, say, clear] { view.addSubview(v) }; bar.addSubview(field); bar.addSubview(cross)
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: Jobs.changed, object: nil); NotificationCenter.default.addObserver(self, selector: #selector(listed), name: Jobs.listed, object: nil)
        fill()
    }
    private static func mark(_ n: CGFloat, _ f: (UIBezierPath) -> Void) -> UIImage { UIGraphicsImageRenderer(size: CGSize(width: n, height: n)).image { _ in let p = UIBezierPath(); f(p); p.lineWidth = 2; p.lineCapStyle = .round; UIColor.white.setStroke(); p.stroke() }.withRenderingMode(.alwaysTemplate) }

    // MARK: where things are

    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); place() }
    override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); view.setNeedsLayout() }
    private func place() {
        let w = view.bounds.width, up = searching || field.isFirstResponder, top = view.safeAreaInsets.top, big = CGSize(width: w * 0.86, height: w * 0.86 * 272 / 864)
        word.bounds.size = big; word.center = CGPoint(x: w / 2, y: top + (up ? -big.height / 2 : 6 + big.height / 2)); word.alpha = up ? 0 : 1
        let y = top + (up ? 8 : 20 + big.height); bar.frame = CGRect(x: 20, y: y, width: w - 40, height: 54); field.frame = CGRect(x: 18, y: 0, width: bar.bounds.width - 18 - 52, height: 54); cross.frame = CGRect(x: bar.bounds.width - 50, y: 5, width: 44, height: 44)
        say.frame = CGRect(x: 24, y: y + 60, width: w - 48 - 80, height: 40); clear.frame = CGRect(x: w - 24 - 80, y: y + 58, width: 80, height: 44); table.frame = CGRect(x: 0, y: y + 102, width: w, height: view.bounds.height - y - 102)
    }
    @objc private func turned() { UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.place() } }

    // MARK: what is on it

    /// The search's songs, or without a search the downloads.
    func fill() { open = nil; shown = searching ? found : Jobs.shared.list.map { $0.song }; table.reloadData(); tell() }
    private func tell() {
        let n = Jobs.shared.going; cross.isHidden = (field.text ?? "").isEmpty
        say.text = n > 0 ? "Downloading \(n)" : searching ? note ?? (found.isEmpty ? "Searching" : "Tap to download") : note ?? (Jobs.shared.list.isEmpty ? "" : "Latest")
        clear.isHidden = searching || !Jobs.shared.list.contains { $0.state == .done }
    }
    @objc private func moved() { for c in table.visibleCells { (c as? Row)?.look(true) }; tell() }
    @objc private func listed() { if searching { moved() } else { let l = Jobs.shared.list.map { $0.song }; if l != shown { fill() } else { moved() } } }
    @objc private func empty() { Look.knock(); Jobs.shared.clear() }

    // MARK: searching

    func textFieldShouldReturn(_ t: UITextField) -> Bool { t.resignFirstResponder(); find(0); return true }
    @objc private func typed() { find(0.3) }
    @objc func home() { field.text = ""; asking?.cancel(); asked = ""; found = []; note = nil; field.resignFirstResponder(); fill(); turned() }
    func find(_ wait: Double) {
        let q = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines); cross.isHidden = (field.text ?? "").isEmpty
        if q == asked, note == nil { return }
        asking?.cancel(); let was = searching; asked = q; note = nil
        if q.isEmpty { found = []; fill(); return }
        if !was { found = []; fill() } else { tell() }
        asking = Task { @MainActor in
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)); if Task.isCancelled { return } }
            do {
                let a: [Song]; if let id = Tube.number(q) { a = [try await Tube.known(id)] } else { a = try await Tube.search(q) }
                if Task.isCancelled { return }
                found = a; note = a.isEmpty ? "Nothing found" : nil; fill(); if !a.isEmpty { table.setContentOffset(.zero, animated: false) }
                // the links of the first four are fetched now, so a tap on them begins at once
                await withTaskGroup(of: Void.self) { g in for s in a.prefix(4) where Tube.ready(s.id) == nil && Jobs.shared.job(s.id) == nil { g.addTask { _ = try? await Tube.link(s.id, quick: true) } } }
            } catch {
                if Task.isCancelled { return }
                note = (error as? URLError)?.code == .notConnectedToInternet ? "No internet" : error is URLError ? "YouTube didn’t answer, try again" : error.localizedDescription; found = []; fill()
            }
        }
    }

    // MARK: the songs

    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { shown.count }
    func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "r", for: i) as! Row, s = shown[i.row]; c.song = s; c.ask(open == s.id, false)
        c.off = { [weak self] in self?.remove(s.id) }; return c
    }
    func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: false); field.resignFirstResponder()
        if open != nil { shut(); return }
        let s = shown[i.row], j = Jobs.shared.job(s.id); if let j, j.state == .done, j.shown || !searching { return }; if let j, j.state == .wait || j.state == .load { return }
        Look.knock(); Jobs.shared.get(s)
    }
    /// A finger touches a song: its link is asked for before the finger is lifted.
    func tableView(_ t: UITableView, didHighlightRowAt i: IndexPath) { let s = shown[i.row]; if Tube.ready(s.id) == nil, Jobs.shared.job(s.id) == nil { Task { _ = try? await Tube.link(s.id, quick: true) } } }
    /// Shared from another app.
    func given(_ id: String) {
        home(); if let j = Jobs.shared.job(id) { Jobs.shared.get(j.song); return }
        note = "One moment"; tell()
        Task { @MainActor in do { let s = try await Tube.known(id); note = nil; Jobs.shared.get(s); fill() } catch { note = error is Tube.Trouble ? error.localizedDescription : "No internet"; tell() } }
    }
    func scrollViewWillBeginDragging(_ s: UIScrollView) { shut() }
    private func shut() { guard open != nil else { return }; open = nil; for c in table.visibleCells { (c as? Row)?.ask(false, true) } }
    @objc private func held(_ g: UILongPressGestureRecognizer) { if g.state == .began, let i = table.indexPathForRow(at: g.location(in: table)) { hold(i.row) } }
    /// Held: a song that is here can be deleted, one on its way cancelled.
    func hold(_ n: Int) { shut(); let s = shown[n]; guard Jobs.shared.job(s.id) != nil else { return }; Look.knock(); open = s.id; (table.cellForRow(at: IndexPath(row: n, section: 0)) as? Row)?.ask(true, true) }
    func remove(_ id: String) {
        Look.knock(); open = nil
        if searching { Jobs.shared.delete(id); for c in table.visibleCells { (c as? Row)?.ask(false, true) }; return }
        guard let n = shown.firstIndex(where: { $0.id == id }) else { return }
        shown.remove(at: n); table.deleteRows(at: [IndexPath(row: n, section: 0)], with: .fade); Jobs.shared.delete(id); tell()
    }
}
