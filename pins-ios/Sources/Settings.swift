// Settings: the clean-feed switches, how the grid behaves, Saver mode, the app icon, and what you've hidden.

import UIKit

final class SettingsVC: UITableViewController {
    private enum Row {
        case toggle(String, String?, Bool, (Bool) -> Void)
        case choice(String, [String], Int, (Int) -> Void)
        case link(String, String?, () -> Void)
    }

    private var sections: [(String, String?, [Row])] = []

    init() {
        super.init(style: .insetGrouped)
        title = "Settings"
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .black
        if presentingViewController != nil, navigationController?.viewControllers.first === self {
            navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        build()
        tableView.reloadData()
    }

    @objc private func close() { dismiss(animated: true) }

    private func build() {
        let icons = ["Dark", "Light", "Red"]
        let iconNow = ["Light": 1, "Red": 2][UIApplication.shared.alternateIconName ?? ""] ?? 0
        sections = [
            ("Clean feed", "Everything here happens on your iPhone. The AI filter goes by the words on a pin, since Pinterest doesn't send its own label.", [
                .toggle("Photos only (hide videos)", nil, Prefs.hideVideos) { Prefs.hideVideos = $0 },
                .toggle("Hide pins that look AI-made", nil, Prefs.hideAI) { Prefs.hideAI = $0 },
                .toggle("Calm mode (no counts)", nil, Prefs.calm) { Prefs.calm = $0 },
                .toggle("Start videos muted", nil, Prefs.startMuted) { Prefs.startMuted = $0 },
            ]),
            ("Grid", "Double-tap in the grid makes every single tap wait a moment to see if a second one comes. On the pin's own page, double-tap always saves.", [
                .choice("Columns", ["2", "3", "4"], Prefs.columns - 2) { Prefs.columns = $0 + 2 },
                .toggle("Double-tap a tile to save it", nil, Prefs.gridDoubleTap) { Prefs.gridDoubleTap = $0 },
            ]),
            ("Battery and comfort", "Saver mode keeps the small pictures, stops videos starting by themselves and reads ahead less. Automatic turns it on in Low Power Mode or when the iPhone is hot. Older iPhones (like the 6s) can't do the light taps newer ones use, so this adds a short buzz when a pin is saved.", [
                .choice("Saver mode", ["Automatic", "On", "Off"], Prefs.saver) { Prefs.saver = $0 },
                .toggle("Buzz on save (older iPhones)", nil, Prefs.oldTaptic) { Prefs.oldTaptic = $0 },
            ]),
            ("Private section (18+)", "Adds a Private tab, opened with Touch ID, Face ID or your passcode and locked again when you leave it. Its searches are made signed out and kept apart, what you keep there stays on this iPhone, and it's hidden in the app switcher. Pinterest filters explicit content on its side, so it shows what Pinterest allows.", [
                Row.toggle("Private section", nil, Prefs.privateSection) { [weak self] on in self?.setPrivate(on) },
            ] + (Prefs.privateSection ? [Row.link("Delete everything kept privately", Vault.pins.isEmpty ? "None" : "\(Vault.pins.count)") { [weak self] in self?.clearPrivate() }] : [])),
            ("App icon", nil, [
                .choice("Icon", icons, iconNow) { i in
                    guard UIApplication.shared.supportsAlternateIcons else { return }
                    UIApplication.shared.setAlternateIconName(i == 0 ? nil : icons[i]) { _ in }
                },
            ]),
            ("Hidden", nil, [
                .link("Hidden pins", Hidden.count == 0 ? "None" : "\(Hidden.count)") { [weak self] in self?.clearHidden() },
                .link("Hidden sites and people", "\(Hidden.domains.count + Hidden.users.count)") { [weak self] in
                    self?.navigationController?.pushViewController(MutedVC(), animated: true)
                },
                .link("Clear recent searches", Recents.items.isEmpty ? "None" : "\(Recents.items.count)") { [weak self] in
                    Recents.clear(); self?.flash("Recent searches cleared."); self?.build(); self?.tableView.reloadData()
                },
            ]),
            ("On this iPhone", "Known saves power the saved dot, “In your boards”, smart boards, Rediscover and Spotlight. They fill in as you open your boards.", [
                .link("Known saves", "\(Saved.count)") {},
                .link("Kept offline", "\(Offline.shared.bytesUsed / 1_000_000) MB") {},
            ]),
        ]
    }

    /// Switching it on asks you to confirm you're 18 or older; switching it off asks for Touch ID or the passcode.
    private func setPrivate(_ on: Bool) {
        let refresh = { [weak self] in self?.build(); self?.tableView.reloadData() }
        if on {
            let a = UIAlertController(title: "Are you 18 or older?", message: "The private section can show adult content. Only switch it on if you're an adult.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "I'm 18 or older", style: .default) { _ in Prefs.privateSection = true; refresh() })
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in refresh() })
            present(a, animated: true)
        } else {
            PrivateGate.unlock { [weak self] ok, msg in
                if ok { PrivateGate.lock(); Prefs.privateSection = false } else if let msg { self?.flash(msg) }
                refresh()
            }
        }
    }

    private func clearPrivate() {
        guard !Vault.pins.isEmpty || !PrivateRecents.items.isEmpty else { return }
        PrivateGate.unlock { [weak self] ok, msg in
            guard let self else { return }
            guard ok else { if let msg { self.flash(msg) }; return }
            PrivateGate.lock()
            let a = UIAlertController(title: "Delete everything kept privately?", message: "Your \(Vault.pins.count) private pins and private recent searches are removed from this iPhone.", preferredStyle: .actionSheet)
            a.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in Vault.clear(); self?.build(); self?.tableView.reloadData() })
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            a.popoverPresentationController?.sourceView = self.view
            self.present(a, animated: true)
        }
    }

    private func clearHidden() {
        guard Hidden.count > 0 else { return }
        let a = UIAlertController(title: "Show hidden pins again?", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "Show them again", style: .destructive) { [weak self] _ in
            Hidden.clearHidden(); self?.build(); self?.tableView.reloadData()
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.popoverPresentationController?.sourceView = view
        present(a, animated: true)
    }

    override func numberOfSections(in t: UITableView) -> Int { sections.count }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { sections[s].2.count }
    override func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? { sections[s].0 }
    override func tableView(_ t: UITableView, titleForFooterInSection s: Int) -> String? { sections[s].1 }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
        c.backgroundColor = Style.card
        c.textLabel?.textColor = .white
        c.textLabel?.numberOfLines = 0
        c.detailTextLabel?.textColor = UIColor(white: 0.62, alpha: 1)
        switch sections[ip.section].2[ip.row] {
        case let .toggle(title, _, on, change):
            c.textLabel?.text = title
            let s = UISwitch()
            s.isOn = on
            s.onTintColor = Style.accent
            s.addAction(UIAction { [weak s] _ in change(s?.isOn ?? false) }, for: .valueChanged)
            c.accessoryView = s
            c.selectionStyle = .none
        case let .choice(title, options, now, change):
            c.textLabel?.text = title
            let seg = UISegmentedControl(items: options)
            seg.selectedSegmentIndex = now
            seg.selectedSegmentTintColor = Style.accent
            seg.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
            seg.addAction(UIAction { [weak seg] _ in change(seg?.selectedSegmentIndex ?? 0) }, for: .valueChanged)
            seg.sizeToFit()
            c.accessoryView = seg
            c.selectionStyle = .none
        case let .link(title, detail, _):
            c.textLabel?.text = title
            c.detailTextLabel?.text = detail
            c.selectionStyle = .default
        }
        return c
    }

    override func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        if case let .link(_, _, act) = sections[ip.section].2[ip.row] { act() }
    }
}

/// The sites and people you've hidden; swipe to show one again.
final class MutedVC: UITableViewController {
    private var rows: [(String, Bool)] = []    // (name, isSite)

    init() { super.init(style: .insetGrouped); title = "Hidden sites and people" }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .black
        load()
    }

    private func load() {
        rows = Hidden.domains.map { ($0, true) } + Hidden.users.map { ($0, false) }
        tableView.reloadData()
    }

    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { max(rows.count, 1) }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .default, reuseIdentifier: nil)
        c.backgroundColor = Style.card
        c.textLabel?.textColor = rows.isEmpty ? UIColor(white: 0.62, alpha: 1) : .white
        c.textLabel?.text = rows.isEmpty ? "Nothing hidden. Long-press a pin › Not for me." : (rows[ip.row].1 ? rows[ip.row].0 : "@" + rows[ip.row].0)
        c.selectionStyle = .none
        return c
    }

    override func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt ip: IndexPath) -> UISwipeActionsConfiguration? {
        guard !rows.isEmpty else { return nil }
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .normal, title: "Show again") { [weak self] _, _, done in
            guard let self else { return done(false) }
            let (name, site) = self.rows[ip.row]
            if site { Hidden.unmute(domain: name) } else { Hidden.unmute(user: name) }
            self.load()
            done(true)
        }])
    }
}
