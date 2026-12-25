// The private section (18+): its own tab, off until you switch it on in Settings, opened with Touch ID, Face ID or
// the iPhone passcode, and locked again whenever you leave it or the app. Its searches are made signed out (so they
// stay out of your Pinterest history and home feed) and kept in their own list; pins you keep here live only on this
// iPhone. While it's open nothing is added to recent searches, your known saves or Spotlight, pictures aren't written
// to the disk cache, and the screen is covered in the app switcher. Pinterest filters explicit content on its side,
// so this shows what Pinterest allows.

import LocalAuthentication
import UIKit

@MainActor
enum PrivateGate {
    static let locked = Notification.Name("yrs.private.locked")

    /// Asks for Touch ID, Face ID or the passcode. `done(true)` once you're in.
    static func unlock(_ done: @escaping (Bool, String?) -> Void) {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            done(false, "Set a passcode for this iPhone in Settings › Touch ID & Passcode first, so the private section can be locked.")
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open your private section") { ok, e in
            let cancelled = (e as? LAError).map { [.userCancel, .appCancel, .systemCancel].contains($0.code) } ?? false
            DispatchQueue.main.async {
                if ok { PrivateMode.active = true }
                done(ok, ok || cancelled ? nil : "Couldn't unlock. Try again.")
            }
        }
    }

    /// Locks it: every private screen closes, and its pictures leave memory.
    static func lock() {
        guard PrivateMode.active else { return }
        PrivateMode.active = false
        Player.shared.stop()                             // no private video keeps playing (or floating) after
        Pictures.shared.forget()
        NotificationCenter.default.post(name: locked, object: nil)
    }
}

/// The section's first screen: a lock until you're in, then search, your private recents and what you kept.
final class PrivateVC: UIViewController, UISearchBarDelegate, UITableViewDataSource, UITableViewDelegate {
    private let lockView = UIStackView()
    private let unlockButton = UIButton(type: .system)
    private let note = UILabel()
    private let bar = UISearchBar()
    private let table = UITableView(frame: .zero, style: .insetGrouped)
    private var recents: [String] = []
    private var asking = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Private"
        navigationItem.backButtonDisplayMode = .minimal
        view.backgroundColor = .black

        let icon = UIImageView(image: UIImage(systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .semibold)))
        icon.tintColor = .white
        icon.contentMode = .scaleAspectFit
        let head = UILabel()
        head.text = "Private"
        head.font = .systemFont(ofSize: 28, weight: .bold)
        head.textColor = .white
        let sub = UILabel()
        sub.text = "18+. Searches here are made signed out and kept apart. What you keep stays on this iPhone."
        sub.font = .systemFont(ofSize: 15)
        sub.textColor = UIColor(white: 0.62, alpha: 1)
        sub.numberOfLines = 0
        sub.textAlignment = .center
        var cfg = UIButton.Configuration.filled()
        cfg.cornerStyle = .capsule
        cfg.baseBackgroundColor = Style.accent
        cfg.baseForegroundColor = .white
        cfg.image = UIImage(systemName: "touchid")
        cfg.imagePadding = 8
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 28, bottom: 14, trailing: 28)
        var t = AttributedString("Unlock")
        t.font = .systemFont(ofSize: 17, weight: .semibold)
        cfg.attributedTitle = t
        unlockButton.configuration = cfg
        unlockButton.addTarget(self, action: #selector(tapUnlock), for: .touchUpInside)
        note.font = .systemFont(ofSize: 14)
        note.textColor = UIColor(red: 1, green: 0.27, blue: 0.23, alpha: 1)
        note.numberOfLines = 0
        note.textAlignment = .center
        note.isHidden = true
        for v in [icon, head, sub, unlockButton, note] { lockView.addArrangedSubview(v) }
        lockView.axis = .vertical
        lockView.alignment = .center
        lockView.spacing = 14
        lockView.setCustomSpacing(28, after: sub)
        view.addSubview(lockView)

        bar.placeholder = "Search privately"
        bar.searchBarStyle = .minimal
        bar.barStyle = .black
        bar.autocorrectionType = .no
        bar.autocapitalizationType = .none
        bar.delegate = self
        view.addSubview(bar)
        table.backgroundColor = .black
        table.keyboardDismissMode = .onDrag
        table.dataSource = self
        table.delegate = self
        view.addSubview(table)

        let lockItem = UIBarButtonItem(image: UIImage(systemName: "lock"), style: .plain, target: self, action: #selector(tapLock))
        lockItem.accessibilityLabel = "Lock"
        navigationItem.rightBarButtonItem = lockItem
        if presentingViewController != nil {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        }
        NotificationCenter.default.addObserver(self, selector: #selector(wasLocked), name: PrivateGate.locked, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(vaultChanged), name: Vault.changed, object: nil)
        showState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showState()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !PrivateMode.active, !asking { tapUnlock() }      // asks straight away when you open the tab
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds, top = view.safeAreaInsets.top
        let w = min(b.width - 48, 360)
        let h = lockView.systemLayoutSizeFitting(CGSize(width: w, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        lockView.frame = CGRect(x: (b.width - w) / 2, y: max(top + 20, (b.height - h) / 2 - 30), width: w, height: h)
        bar.frame = CGRect(x: 8, y: top + 8, width: b.width - 16, height: 56)
        table.frame = CGRect(x: 0, y: top + 64, width: b.width, height: b.height - top - 64)
    }

    private func showState() {
        let open = PrivateMode.active
        lockView.isHidden = open
        bar.isHidden = !open
        table.isHidden = !open
        navigationItem.rightBarButtonItem?.isEnabled = open
        if open {
            recents = PrivateRecents.items
            table.reloadData()
        }
    }

    @objc private func tapUnlock() {
        guard !asking else { return }
        asking = true
        note.isHidden = true
        PrivateGate.unlock { [weak self] ok, msg in
            guard let self else { return }
            self.asking = false
            if let msg { self.note.text = msg; self.note.isHidden = false }
            self.showState()
            self.view.setNeedsLayout()
            if ok { UIAccessibility.post(notification: .screenChanged, argument: self.bar) }
        }
    }

    @objc private func tapLock() { PrivateGate.lock() }

    @objc private func close() {
        PrivateGate.lock()
        dismiss(animated: true)
    }

    @objc private func wasLocked() {
        navigationController?.popToRootViewController(animated: false)
        presentedViewController?.dismiss(animated: false)
        bar.text = nil
        bar.resignFirstResponder()
        showState()
    }

    @objc private func vaultChanged() { if PrivateMode.active { table.reloadData() } }

    // MARK: search

    func searchBarSearchButtonClicked(_ b: UISearchBar) {
        let q = (b.text ?? "").trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, PrivateMode.active else { return }
        b.resignFirstResponder()
        run(q)
    }

    private func run(_ q: String) {
        PrivateRecents.add(q)
        let parsed = SearchQuery(q)
        let words = parsed.text.isEmpty ? q : parsed.text
        let g = GridVC(q) { bm in try await API.search(words, guest: true, bm) }
        g.query = parsed
        navigationController?.pushViewController(g, animated: true)
    }

    // MARK: kept pins and recents

    func numberOfSections(in t: UITableView) -> Int { recents.isEmpty ? 1 : 2 }
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { s == 0 ? 1 : recents.count + 1 }
    func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? { s == 0 ? nil : "Recent private searches" }
    func tableView(_ t: UITableView, titleForFooterInSection s: Int) -> String? {
        s == 0 ? "Long-press any pin here › Keep privately (on a pin's page, double-tap keeps it too)." : nil
    }

    func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
        c.backgroundColor = Style.card
        c.textLabel?.textColor = .white
        c.detailTextLabel?.textColor = UIColor(white: 0.62, alpha: 1)
        if ip.section == 0 {
            c.imageView?.image = UIImage(systemName: "lock.square.stack")
            c.imageView?.tintColor = .white
            c.textLabel?.text = "Kept privately"
            c.detailTextLabel?.text = "\(Vault.pins.count)"
            c.accessoryType = .disclosureIndicator
        } else if ip.row < recents.count {
            c.imageView?.image = UIImage(systemName: "clock.arrow.circlepath")
            c.imageView?.tintColor = UIColor(white: 0.5, alpha: 1)
            c.textLabel?.text = recents[ip.row]
        } else {
            c.textLabel?.text = "Clear recent private searches"
            c.textLabel?.textColor = UIColor(red: 1, green: 0.27, blue: 0.23, alpha: 1)
        }
        return c
    }

    func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        guard PrivateMode.active else { return }
        if ip.section == 0 {
            let g = GridVC.local("Kept privately", Vault.pins)
            g.allowsSort = true
            navigationController?.pushViewController(g, animated: true)
        } else if ip.row < recents.count {
            run(recents[ip.row])
        } else {
            PrivateRecents.clear()
            showState()
        }
    }

    func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt ip: IndexPath) -> UISwipeActionsConfiguration? {
        guard ip.section == 1, ip.row < recents.count else { return nil }
        let q = recents[ip.row]
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            PrivateRecents.remove(q)
            self?.showState()
            done(true)
        }])
    }
}

/// Covers the screen while the app is in the app switcher, if the private section is open.
@MainActor
enum PrivacyCover {
    private static var cover: UIView?

    static func show(on window: UIWindow?) {
        guard PrivateMode.active, cover == nil, let w = window else { return }
        let v = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        v.frame = w.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let solid = UIView(frame: v.bounds)                  // the blur alone can leave shapes readable
        solid.backgroundColor = UIColor(white: 0, alpha: 0.85)
        solid.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.contentView.addSubview(solid)
        w.addSubview(v)
        cover = v
    }

    static func hide() {
        cover?.removeFromSuperview()
        cover = nil
    }
}
