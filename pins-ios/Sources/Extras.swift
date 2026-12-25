// The calmer, more personal screens: Focus mode (a chrome-free slideshow), Rediscover (one saved pin at a time:
// keep it or let it go), smart boards (live filters over your saves), Find in your saves (titles, notes and text
// read from the pictures), Settings, and the board tools (look-alikes, suggested groups, offline, poster, QR).

import UIKit

// MARK: - Focus mode

/// Full screen, no chrome: the pins one by one with a slow drift, moving on by themselves. Swipe to go back or on,
/// tap to show the controls, swipe down to leave.
final class FocusVC: UIViewController {
    private let pins: [Pin]
    private var i: Int
    private let front = UIImageView()
    private let back = UIImageView()
    private let chrome = UIView()
    private let counter = UILabel()
    private let playButton = UIButton(type: .system)
    private let brightButton = UIButton(type: .system)
    private var timer: Timer?
    private var playing = true
    private var savedBrightness: CGFloat = -1
    private var task: Task<Void, Never>?

    init(_ pins: [Pin], start: Int) {
        let stills = pins.filter { !$0.isVideo }
        let list = stills.isEmpty ? pins : stills
        let startID = pins.indices.contains(start) ? pins[start].id : ""
        self.pins = list
        i = max(0, list.firstIndex { $0.id == startID } ?? 0)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError() }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        for v in [back, front] {
            v.contentMode = .scaleAspectFit
            v.frame = view.bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(v)
        }
        chrome.frame = view.bounds
        chrome.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        chrome.isUserInteractionEnabled = true
        chrome.alpha = 0
        view.addSubview(chrome)
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.accessibilityLabel = "Close"
        close.addTarget(self, action: #selector(done), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(togglePlay), for: .touchUpInside)
        brightButton.setImage(UIImage(systemName: "sun.max"), for: .normal)
        brightButton.accessibilityLabel = "Bright screen"
        brightButton.addTarget(self, action: #selector(toggleBright), for: .touchUpInside)
        for b in [close, playButton, brightButton] {
            b.tintColor = .white
            b.layer.backgroundColor = UIColor(white: 0, alpha: 0.5).cgColor
            b.layer.cornerRadius = 22
            chrome.addSubview(b)
        }
        close.frame = CGRect(x: 16, y: 24, width: 44, height: 44)
        playButton.frame = CGRect(x: 72, y: 24, width: 44, height: 44)
        brightButton.frame = CGRect(x: 128, y: 24, width: 44, height: 44)
        counter.textColor = UIColor(white: 0.85, alpha: 1)
        counter.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        counter.textAlignment = .right
        counter.frame = CGRect(x: view.bounds.width - 116, y: 24, width: 100, height: 44)
        counter.autoresizingMask = [.flexibleLeftMargin]
        chrome.addSubview(counter)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggleChrome)))
        let swipes: [(UISwipeGestureRecognizer.Direction, Selector)] = [(.left, #selector(goNext)), (.right, #selector(goPrev)), (.down, #selector(done))]
        for (dir, sel) in swipes {
            let s = UISwipeGestureRecognizer(target: self, action: sel)
            s.direction = dir
            view.addGestureRecognizer(s)
        }
        updatePlayIcon()
        show(animated: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIApplication.shared.isIdleTimerDisabled = true
        schedule()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        UIApplication.shared.isIdleTimerDisabled = false
        timer?.invalidate()
        if savedBrightness >= 0 { UIScreen.main.brightness = savedBrightness }
    }

    private func schedule() {
        timer?.invalidate()
        guard playing, pins.count > 1 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.goNext() }
        }
    }

    private func show(animated: Bool) {
        guard pins.indices.contains(i) else { return }
        let p = pins[i]
        counter.text = "\(i + 1) / \(pins.count)"
        let side = max(view.bounds.width, view.bounds.height)
        let quick = p.gridPicture(sharp: true).map { PictureRequest.fit($0.url, maxPoints: side, scale: UIScreen.main.scale) }
        let big = p.detailPicture.map { PictureRequest.fit($0.url, maxPoints: side, scale: UIScreen.main.scale) }
        let put: (UIImage) -> Void = { [weak self] img in
            guard let self else { return }
            self.back.image = self.front.image
            self.back.transform = self.front.transform
            self.back.alpha = 1
            self.front.image = img
            self.front.transform = .identity
            self.front.alpha = animated ? 0 : 1
            UIView.animate(withDuration: animated ? 0.6 : 0, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
                self.front.alpha = 1
                self.back.alpha = 0
            }
            if !Feel.reducedMotion, self.playing {
                UIView.animate(withDuration: 5.6, delay: 0, options: [.curveLinear, .allowUserInteraction]) {
                    self.front.transform = CGAffineTransform(scaleX: 1.06, y: 1.06)
                }
            }
        }
        task?.cancel()
        if let b = big, let img = Pictures.shared.cached(b) { put(img); return }
        if let q = quick, let img = Pictures.shared.cached(q) { put(img) }
        let want = p.id
        task = Task { [weak self] in
            guard let b = big, let img = await Pictures.shared.load(b), let self, self.pins.indices.contains(self.i), self.pins[self.i].id == want else { return }
            if self.front.image == nil || quick.flatMap({ Pictures.shared.cached($0) }) == nil { put(img) } else { self.front.image = img }
        }
        // the next picture, ready before it's needed
        if pins.indices.contains(i + 1), let n = pins[i + 1].detailPicture {
            Pictures.shared.prefetch(PictureRequest.fit(n.url, maxPoints: side, scale: UIScreen.main.scale))
        }
    }

    @objc private func goNext() { guard !pins.isEmpty else { return }; i = (i + 1) % pins.count; show(animated: true); schedule() }
    @objc private func goPrev() { guard !pins.isEmpty else { return }; i = (i - 1 + pins.count) % pins.count; show(animated: true); schedule() }
    @objc private func done() { dismiss(animated: true) }

    @objc private func toggleChrome() {
        UIView.animate(withDuration: 0.2) { self.chrome.alpha = self.chrome.alpha > 0 ? 0 : 1 }
    }

    @objc private func togglePlay() {
        playing.toggle()
        updatePlayIcon()
        if playing { schedule() } else { timer?.invalidate() }
    }

    private func updatePlayIcon() {
        playButton.setImage(UIImage(systemName: playing ? "pause.fill" : "play.fill"), for: .normal)
        playButton.accessibilityLabel = playing ? "Pause" : "Play"
    }

    @objc private func toggleBright() {
        if savedBrightness < 0 {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1
        } else {
            UIScreen.main.brightness = savedBrightness
            savedBrightness = -1
        }
    }

    override func accessibilityPerformEscape() -> Bool { done(); return true }
}

// MARK: - Rediscover

/// Your saves, one card at a time: swipe right to keep, left to take it off its board (with Undo), up to open.
final class RediscoverVC: UIViewController {
    private var deck: [Pin]
    private var card: UIView?
    private let empty = UILabel()
    private let hint = UILabel()
    private let keep = UIButton(type: .system)
    private let drop = UIButton(type: .system)
    private var kept = 0, removed = 0

    init(_ pins: [Pin]) {
        deck = Sample.pick(pins, count: 30, seed: UInt64(Date().timeIntervalSince1970 / 86_400))
        super.init(nibName: nil, bundle: nil)
        title = "Rediscover"
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        hint.text = "Right to keep · left to let go · up to open"
        hint.font = .systemFont(ofSize: 13)
        hint.textColor = UIColor(white: 0.62, alpha: 1)
        hint.textAlignment = .center
        view.addSubview(hint)
        empty.textColor = Style.text
        empty.font = .systemFont(ofSize: 17, weight: .semibold)
        empty.numberOfLines = 0
        empty.textAlignment = .center
        empty.isHidden = true
        view.addSubview(empty)
        func round(_ b: UIButton, _ icon: String, _ tint: UIColor, _ label: String, _ action: Selector) {
            b.setImage(UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)), for: .normal)
            b.tintColor = tint
            b.layer.backgroundColor = Style.card.cgColor
            b.layer.cornerRadius = 32
            b.accessibilityLabel = label
            b.addTarget(self, action: action, for: .touchUpInside)
            view.addSubview(b)
        }
        round(drop, "xmark", .white, "Let go: remove from its board", #selector(tapDrop))
        round(keep, "heart.fill", Style.accent, "Keep", #selector(tapKeep))
        nextCard()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds, top = view.safeAreaInsets.top, bottom = view.safeAreaInsets.bottom
        hint.frame = CGRect(x: 16, y: top + 8, width: b.width - 32, height: 20)
        empty.frame = CGRect(x: 24, y: b.midY - 60, width: b.width - 48, height: 120)
        drop.frame = CGRect(x: b.midX - 90, y: b.height - bottom - 84, width: 64, height: 64)
        keep.frame = CGRect(x: b.midX + 26, y: b.height - bottom - 84, width: 64, height: 64)
        if let c = card, c.transform == .identity { c.frame = cardFrame() }
    }

    private func cardFrame() -> CGRect {
        let b = view.bounds, top = view.safeAreaInsets.top + 40, bottom = view.safeAreaInsets.bottom + 100
        return CGRect(x: 20, y: top, width: b.width - 40, height: max(100, b.height - top - bottom))
    }

    private func nextCard() {
        card?.removeFromSuperview()
        card = nil
        guard let p = deck.first else {
            empty.isHidden = false
            empty.text = kept + removed == 0 ? "Nothing to rediscover yet.\nOpen a few of your boards first." : "That's all for today.\nKept \(kept), let go of \(removed)."
            keep.isHidden = true; drop.isHidden = true
            return
        }
        let c = UIView(frame: cardFrame())
        c.backgroundColor = p.placeholder
        c.layer.cornerRadius = 24
        c.layer.cornerCurve = .continuous
        c.clipsToBounds = true
        let img = UIImageView(frame: c.bounds)
        img.contentMode = .scaleAspectFill
        img.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        c.addSubview(img)
        let cap = UILabel()
        cap.text = [p.title, Saved.boards(for: p).first.map { "in \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        cap.font = .systemFont(ofSize: 15, weight: .semibold)
        cap.textColor = .white
        cap.numberOfLines = 2
        cap.layer.backgroundColor = UIColor(white: 0, alpha: 0.5).cgColor
        cap.frame = CGRect(x: 0, y: c.bounds.height - 60, width: c.bounds.width, height: 60)
        cap.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        cap.isHidden = cap.text?.isEmpty ?? true
        c.addSubview(cap)
        c.isAccessibilityElement = true
        c.accessibilityLabel = cap.text ?? "Pin"
        c.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Keep") { [weak self] _ in self?.tapKeep(); return true },
            UIAccessibilityCustomAction(name: "Let go") { [weak self] _ in self?.tapDrop(); return true },
            UIAccessibilityCustomAction(name: "Open") { [weak self] _ in self?.openTop(); return true },
        ]
        c.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragged(_:))))
        view.insertSubview(c, belowSubview: keep)
        card = c
        if let u = p.detailPicture?.url {
            let r = PictureRequest.fit(u, maxPoints: max(c.bounds.width, c.bounds.height), scale: UIScreen.main.scale)
            if let i = Pictures.shared.cached(r) { img.image = i } else {
                Task { [weak img] in
                    guard let i = await Pictures.shared.load(r) else { return }
                    img?.image = i
                }
            }
        }
        if deck.count > 1, let n = deck[1].detailPicture?.url {
            Pictures.shared.prefetch(PictureRequest.fit(n, maxPoints: max(c.bounds.width, c.bounds.height), scale: UIScreen.main.scale))
        }
        if !Feel.reducedMotion {
            c.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
            c.alpha = 0
            Feel.settle { c.transform = .identity; c.alpha = 1 }
        }
    }

    @objc private func dragged(_ g: UIPanGestureRecognizer) {
        guard let c = card else { return }
        let t = g.translation(in: view)
        switch g.state {
        case .changed:
            c.transform = CGAffineTransform(translationX: t.x, y: t.y).rotated(by: t.x / view.bounds.width * 0.25)
        case .ended, .cancelled:
            let v = g.velocity(in: view)
            let px = t.x + v.x * 0.2, py = t.y + v.y * 0.2
            if g.state == .ended, py < -160, abs(px) < 120 { Feel.settle { c.transform = .identity }; openTop() }
            else if g.state == .ended, px > 120 { fly(c, right: true); tapKeepCommit() }
            else if g.state == .ended, px < -120 { fly(c, right: false); tapDropCommit() }
            else { Feel.fling(velocity: 0) { c.transform = .identity } }
        default: break
        }
    }

    private func fly(_ c: UIView, right: Bool) {
        let dx: CGFloat = right ? view.bounds.width * 1.4 : -view.bounds.width * 1.4
        card = nil
        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseIn) {
            c.transform = CGAffineTransform(translationX: dx, y: 40).rotated(by: right ? 0.3 : -0.3)
            c.alpha = 0.6
        } completion: { _ in c.removeFromSuperview() }
    }

    @objc private func tapKeep() { if let c = card { fly(c, right: true) }; tapKeepCommit() }
    @objc private func tapDrop() { if let c = card { fly(c, right: false) }; tapDropCommit() }

    private func tapKeepCommit() {
        guard !deck.isEmpty else { return }
        deck.removeFirst()
        kept += 1
        Feel.tick()
        nextCard()
    }

    /// Takes it off its board after four seconds, unless you tap Undo.
    private func tapDropCommit() {
        guard !deck.isEmpty else { return }
        let p = deck.removeFirst()
        removed += 1
        var undone = false
        Toast.show("Letting go of it", actions: [("Undo", { [weak self] in
            undone = true
            guard let self else { return }
            self.removed -= 1
            self.deck.insert(p, at: 0)
            self.keep.isHidden = false; self.drop.isHidden = false; self.empty.isHidden = true
            self.nextCard()
        })], in: view.window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) {
            guard !undone else { return }
            Task {
                do { try await API.deletePin(p.id); Saved.forget(p) }
                catch { Toast.show("Couldn't remove it — \(describe(error))") }
            }
        }
        nextCard()
    }

    private func openTop() {
        guard let p = deck.first else { return }
        navigationController?.pushViewController(PinPager([p], index: 0), animated: true)
    }
}

// MARK: - smart boards

/// Live filters over your saves; ＋ makes one.
final class SmartBoardsVC: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "Smart boards" }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .black
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "c")
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(add))
    }

    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); tableView.reloadData() }

    @objc private func add() { navigationController?.pushViewController(SmartRuleVC(rule: nil, index: nil), animated: true) }

    override func numberOfSections(in t: UITableView) -> Int { 1 }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { max(1, SmartBoards.rules.count) }
    override func tableView(_ t: UITableView, titleForFooterInSection s: Int) -> String? {
        "A smart board fills itself from the pins you've saved (\(Saved.count) known so far) by words, colour, shape, videos and your stars."
    }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "c", for: ip)
        var cfg = UIListContentConfiguration.subtitleCell()
        if SmartBoards.rules.isEmpty {
            cfg.text = "＋ Make your first smart board"
            cfg.textProperties.color = UIColor(red: 1, green: 0.27, blue: 0.23, alpha: 1)
        } else {
            let r = SmartBoards.rules[ip.row]
            cfg.text = r.name
            cfg.secondaryText = Prefs.calm ? r.summary : "\(r.summary) · \(SmartBoards.pins(r).count) pins"
            cfg.textProperties.color = .white
            cfg.secondaryTextProperties.color = UIColor(white: 0.62, alpha: 1)
            c.accessoryType = .disclosureIndicator
        }
        c.contentConfiguration = cfg
        c.backgroundColor = Style.card
        return c
    }

    override func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        guard !SmartBoards.rules.isEmpty else { add(); return }
        let r = SmartBoards.rules[ip.row]
        let g = GridVC.local(r.name, SmartBoards.pins(r))
        g.extraBarItems = [UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)]
        g.extraBarItems[0].primaryAction = UIAction(title: "Edit") { [weak self] _ in
            self?.navigationController?.pushViewController(SmartRuleVC(rule: r, index: ip.row), animated: true)
        }
        navigationController?.pushViewController(g, animated: true)
    }

    override func tableView(_ t: UITableView, trailingSwipeActionsConfigurationForRowAt ip: IndexPath) -> UISwipeActionsConfiguration? {
        guard !SmartBoards.rules.isEmpty else { return nil }
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "Delete") { _, _, done in
            SmartBoards.rules.remove(at: ip.row)
            t.reloadData()
            done(true)
        }])
    }
}

/// Making or changing a smart board's rule.
final class SmartRuleVC: UITableViewController, UITextFieldDelegate {
    private var rule: SmartRule
    private let index: Int?
    private let name = UITextField()
    private let words = UITextField()

    init(rule: SmartRule?, index: Int?) {
        self.rule = rule ?? SmartRule(name: "")
        self.index = index
        super.init(style: .insetGrouped)
        title = rule == nil ? "New smart board" : "Edit smart board"
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .black
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(save))
        for (f, text, hint) in [(name, rule.name, "Name, e.g. Blue kitchens"), (words, rule.words, "Words, e.g. kitchen -dark")] {
            f.text = text
            f.placeholder = hint
            f.textColor = .white
            f.clearButtonMode = .whileEditing
            f.delegate = self
            f.returnKeyType = .done
        }
        name.autocapitalizationType = .words
        words.autocapitalizationType = .none
        words.autocorrectionType = .no
    }

    func textFieldShouldReturn(_ f: UITextField) -> Bool { f.resignFirstResponder(); return true }

    override func numberOfSections(in t: UITableView) -> Int { 3 }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { s == 0 ? 2 : (s == 1 ? 3 : 1) }
    override func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? { ["Name and words", "Look", "Rating"][s] }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
        c.backgroundColor = Style.card
        c.textLabel?.textColor = .white
        c.detailTextLabel?.textColor = UIColor(white: 0.62, alpha: 1)
        c.selectionStyle = .none
        switch (ip.section, ip.row) {
        case (0, let r):
            let f = r == 0 ? name : words
            f.frame = c.contentView.bounds.insetBy(dx: 16, dy: 0)
            f.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            c.contentView.addSubview(f)
        case (1, 0):
            c.textLabel?.text = "Colour"
            let b = UIButton(type: .system)
            b.setTitle(rule.family?.title ?? "Any", for: .normal)
            b.showsMenuAsPrimaryAction = true
            b.menu = UIMenu(children: [UIAction(title: "Any") { [weak self] _ in self?.rule.family = nil; self?.tableView.reloadData() }]
                + Colour.Family.allCases.map { f in UIAction(title: f.title) { [weak self] _ in self?.rule.family = f; self?.tableView.reloadData() } })
            b.sizeToFit()
            c.accessoryView = b
        case (1, 1):
            c.textLabel?.text = "Shape"
            let b = UIButton(type: .system)
            b.setTitle(rule.shape.title, for: .normal)
            b.showsMenuAsPrimaryAction = true
            b.menu = UIMenu(children: Shape.allCases.map { s in UIAction(title: s.title) { [weak self] _ in self?.rule.shape = s; self?.tableView.reloadData() } })
            b.sizeToFit()
            c.accessoryView = b
        case (1, _):
            c.textLabel?.text = "Videos only"
            let s = UISwitch()
            s.isOn = rule.videosOnly
            s.onTintColor = Style.accent
            s.addAction(UIAction { [weak self, weak s] _ in self?.rule.videosOnly = s?.isOn ?? false }, for: .valueChanged)
            c.accessoryView = s
        default:
            c.textLabel?.text = "At least"
            let seg = UISegmentedControl(items: ["Any", "★", "★★", "★★★", "★★★★", "★★★★★"])
            seg.selectedSegmentIndex = rule.minStars
            seg.addAction(UIAction { [weak self, weak seg] _ in self?.rule.minStars = seg?.selectedSegmentIndex ?? 0 }, for: .valueChanged)
            seg.sizeToFit()
            seg.frame.size.width = min(250, t.bounds.width - 120)
            c.accessoryView = seg
        }
        return c
    }

    @objc private func save() {
        rule.name = (name.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        rule.words = (words.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if rule.name.isEmpty { rule.name = rule.words.isEmpty ? (rule.family?.title ?? "Smart board") : rule.words.capitalized }
        var all = SmartBoards.rules
        if let i = index, all.indices.contains(i) { all[i] = rule } else { all.append(rule) }
        SmartBoards.rules = all
        navigationController?.popViewController(animated: true)
    }
}

// MARK: - find in your saves

/// Searches the pins you've saved, on the phone: titles, descriptions, boards, your notes, and text read from the
/// pictures ("Read text in pictures" reads up to 150 at a time, quickly, in the background).
final class FindInSavesVC: GridVC, UISearchBarDelegate {
    private final class Box { var q = "" }
    private let box: Box
    private let search = UISearchBar()

    init() {
        let b = Box()
        box = b
        super.init("Find in your saves") { bm in
            guard bm == nil else { return Page(items: [], next: nil) }
            return Page(items: FindInSavesVC.matches(b.q), next: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    @MainActor private static func matches(_ q: String) -> [Pin] {
        let words = q.lowercased().split(separator: " ").map(String.init)
        let all = Saved.all
        guard !words.isEmpty else { return all }
        return all.filter { p in
            let n = Notes.get(p)
            let hay = (p.title + " " + p.about + " " + Saved.boards(for: p).joined(separator: " ") + " " + n.text + " " + PictureText.get(p)).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    override func viewDidLoad() {
        let read = UIBarButtonItem(image: UIImage(systemName: "text.viewfinder"), style: .plain, target: self, action: #selector(readAll))
        read.accessibilityLabel = "Read text in pictures"
        extraBarItems = [read]
        super.viewDidLoad()
        search.placeholder = "Words, notes, text in pictures"
        search.searchBarStyle = .minimal
        search.barStyle = .black
        search.autocorrectionType = .no
        search.delegate = self
        navigationItem.titleView = search
    }

    private var typing: DispatchWorkItem?

    // searched a moment after you stop typing, not on every letter
    func searchBar(_ b: UISearchBar, textDidChange t: String) {
        typing?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.box.q = t
            self.reload()
        }
        typing = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
    }
    func searchBarSearchButtonClicked(_ b: UISearchBar) { b.resignFirstResponder() }

    @objc private func readAll() {
        let todo = Array(Saved.all.filter { !$0.isVideo && !PictureText.has($0) }.prefix(150))
        guard !todo.isEmpty else { flash("Every saved picture has been read."); return }
        let a = UIAlertController(title: "Reading text in pictures", message: "0 of \(todo.count)", preferredStyle: .alert)
        let job = Task { [weak self, weak a] in
            var found = 0
            for (i, p) in todo.enumerated() {
                if Task.isCancelled { break }
                a?.message = "\(i + 1) of \(todo.count)"
                guard let u = p.gridPicture(sharp: true)?.url, let cg = await Looks.image(u, maxPx: 900) else { continue }
                let t = await Looks.text(cg, accurate: false)
                PictureText.set(p, t)
                if !t.isEmpty { found += 1 }
            }
            a?.dismiss(animated: true) { self?.flash("Found text in \(found) picture\(found == 1 ? "" : "s")."); self?.reload() }
        }
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in job.cancel() })
        present(a, animated: true)
    }
}

// MARK: - board tools

@MainActor
enum BoardTools {
    /// Every pin on a board (up to `cap`), page by page.
    static func allPins(_ b: Board, cap: Int = 500) async throws -> [Pin] {
        var out: [Pin] = [], bm: String?, seen = Set<String>()
        repeat {
            let page = try await API.boardFeed(b.id, bm)
            out += page.items.filter { seen.insert($0.id).inserted }
            bm = page.next
            if page.items.isEmpty { break }
        } while bm != nil && out.count < cap && !Task.isCancelled
        Saved.record(out, board: b.name, boardID: b.id)
        return out
    }

    private static func progress(_ title: String, on vc: UIViewController, work: @escaping (UIAlertController) async -> Void) {
        let a = UIAlertController(title: title, message: "Loading the board…", preferredStyle: .alert)
        let job = Task { await work(a) }
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in job.cancel() })
        vc.present(a, animated: true)
    }

    /// Pictures that look the same (difference hashes), grouped, so you can tick the extras and remove them.
    static func lookAlikes(_ b: Board, from vc: UIViewController) {
        progress("Finding look-alikes", on: vc) { [weak vc] a in
            guard let pins = try? await allPins(b) else { a.dismiss(animated: true) { vc?.flash("Couldn't load the board.") }; return }
            var hashes: [(id: String, hash: UInt64)] = []
            for (i, p) in pins.enumerated() {
                if Task.isCancelled { return }
                a.message = "\(i + 1) of \(pins.count)"
                guard let u = p.gridPicture(sharp: false)?.url, let cg = await Looks.image(u, maxPx: 120) else { continue }
                let g = Looks.gray9x8(cg)
                if !g.isEmpty { hashes.append((p.id, DHash.hash(g))) }
            }
            let groups = DHash.groups(hashes, within: 5)
            let byID = Dictionary(pins.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
            let list = groups.flatMap { $0 }.compactMap { byID[$0] }
            a.dismiss(animated: true) {
                guard let vc else { return }
                if list.isEmpty { vc.flash("No look-alikes in “\(b.name)”."); return }
                let g = GridVC.local("\(groups.count) look-alike group\(groups.count == 1 ? "" : "s")", list)
                g.pinEditLabel = "Remove from board"
                vc.navigationController?.pushViewController(g, animated: true)
                vc.flash("Look-alikes sit next to each other. Long-press › Select to remove the extras.")
            }
        }
    }

    /// What's in the pictures (Vision labels), as groups to open: a start on new sections.
    static func suggestedGroups(_ b: Board, from vc: UIViewController) {
        progress("Looking at the pictures", on: vc) { [weak vc] a in
            guard let pins = try? await allPins(b, cap: 150) else { a.dismiss(animated: true) { vc?.flash("Couldn't load the board.") }; return }
            var byLabel: [String: [Pin]] = [:]
            for (i, p) in pins.prefix(150).enumerated() {
                if Task.isCancelled { return }
                a.message = "\(i + 1) of \(min(pins.count, 150))"
                guard let u = p.gridPicture(sharp: false)?.url, let cg = await Looks.image(u, maxPx: 300) else { continue }
                for l in await Looks.labels(cg) { byLabel[l, default: []].append(p) }
            }
            let top = byLabel.filter { $0.value.count >= 2 }.sorted { $0.value.count > $1.value.count }.prefix(10)
            a.dismiss(animated: true) {
                guard let vc else { return }
                if top.isEmpty { vc.flash("No clear groups in “\(b.name)”."); return }
                let s = UIAlertController(title: "Suggested groups", message: "What the iPhone sees in “\(b.name)”.", preferredStyle: .actionSheet)
                for (label, list) in top {
                    s.addAction(UIAlertAction(title: "\(label.capitalized) (\(list.count))", style: .default) { [weak vc] _ in
                        vc?.navigationController?.pushViewController(GridVC.local(label.capitalized, list), animated: true)
                    })
                }
                s.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.popoverPresentationController?.sourceView = vc.view
                vc.present(s, animated: true)
            }
        }
    }

    /// Keeps the board's pins and pictures on the phone, for no signal.
    static func keepOffline(_ b: Board, from vc: UIViewController) {
        if Offline.shared.isKept(b.id) {
            Offline.shared.drop(b.id)
            vc.flash("“\(b.name)” is no longer kept offline.")
            return
        }
        progress("Keeping “\(b.name)” offline", on: vc) { [weak vc] a in
            guard let pins = try? await allPins(b) else { a.dismiss(animated: true) { vc?.flash("Couldn't load the board.") }; return }
            Offline.shared.savePins(pins, boardID: b.id)
            let urls = pins.flatMap(Offline.urls)
            for (i, u) in urls.enumerated() {
                if Task.isCancelled { break }
                if i % 5 == 0 { a.message = "Pictures: \(i + 1) of \(urls.count)" }
                if let d = await Pictures.shared.bytes(u) {
                    await Task.detached(priority: .utility) { Offline.shared.keepImage(d, url: u) }.value   // file writes off the main thread
                }
            }
            if Task.isCancelled { vc?.flash("Stopped. The pictures kept so far stay offline."); return }
            let mb = Offline.shared.bytesUsed / 1_000_000
            a.dismiss(animated: true) { vc?.flash("“\(b.name)” works offline now (\(mb) MB kept in all).") }
        }
    }

    /// The board as one tall picture (at most 2048 px wide), to share or save.
    static func poster(_ b: Board, from vc: UIViewController) {
        progress("Making a poster", on: vc) { [weak vc] a in
            guard let pins = try? await allPins(b, cap: 60) else { a.dismiss(animated: true) { vc?.flash("Couldn't load the board.") }; return }
            let width: CGFloat = 1536, gap: CGFloat = 16, cols = 3
            var math = MasonryMath(width: Double(width), gap: Double(gap), columns: cols, top: 150)
            // at most 36 pins and about 6000 px tall (a 1536 × 6000 picture is ~37 MB while it's drawn)
            var list: [Pin] = []
            for p in pins where !p.isVideo || p.gridPicture(sharp: true) != nil {
                if list.count == 36 || math.height > 5600 { break }
                list.append(p)
                math.append(ratios: [p.ratio])
            }
            var images: [UIImage?] = []
            for (i, p) in list.enumerated() {
                if Task.isCancelled { return }
                a.message = "\(i + 1) of \(list.count)"
                let f = math.frames[i]
                if let u = p.gridPicture(sharp: true)?.url {
                    images.append(await Pictures.shared.load(PictureRequest.tile(u, size: f.size, corner: 24, scale: 1)))
                } else { images.append(nil) }
            }
            let h = CGFloat(math.height) + 90
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            fmt.opaque = true
            let poster = UIGraphicsImageRenderer(size: CGSize(width: width, height: h), format: fmt).image { ctx in
                UIColor.black.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: width, height: h))
                let title = NSAttributedString(string: b.name, attributes: [.font: UIFont.systemFont(ofSize: 72, weight: .bold), .foregroundColor: UIColor.white])
                title.draw(at: CGPoint(x: gap * 2, y: 40))
                for (i, img) in images.enumerated() {
                    let f = math.frames[i]
                    if let img { img.draw(in: f) } else {
                        list[i].placeholder.setFill()
                        UIBezierPath(roundedRect: f, cornerRadius: 24).fill()
                    }
                }
                let foot = NSAttributedString(string: "yrs. pins", attributes: [.font: UIFont.systemFont(ofSize: 28, weight: .semibold), .foregroundColor: UIColor(white: 0.5, alpha: 1)])
                foot.draw(at: CGPoint(x: gap * 2, y: h - 60))
            }
            a.dismiss(animated: true) {
                guard let vc else { return }
                let s = UIActivityViewController(activityItems: [poster], applicationActivities: nil)
                s.popoverPresentationController?.sourceView = vc.view
                vc.present(s, animated: true)
            }
        }
    }

    /// The board's address as a QR code, to show someone or share.
    static func qr(_ b: Board, from vc: UIViewController) {
        guard let u = b.webURL else { vc.flash("Pinterest didn't give this board's address."); return }
        vc.present(UINavigationController(rootViewController: QRVC(title: b.name, url: u)), animated: true)
    }
}

final class QRVC: UIViewController {
    private let url: URL
    private let image = UIImageView()

    init(title: String, url: URL) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(share))
        image.contentMode = .scaleAspectFit
        image.backgroundColor = .white
        image.layer.cornerRadius = 20
        image.layer.cornerCurve = .continuous
        image.clipsToBounds = true
        image.image = Looks.qr(url.absoluteString, side: 240)
        image.layer.magnificationFilter = .nearest       // square modules stay sharp when scaled up
        image.accessibilityLabel = "QR code for \(url.absoluteString)"
        image.isAccessibilityElement = true
        view.addSubview(image)
        let l = UILabel()
        l.text = url.absoluteString
        l.font = .systemFont(ofSize: 13)
        l.textColor = UIColor(white: 0.62, alpha: 1)
        l.textAlignment = .center
        l.numberOfLines = 2
        l.tag = 7
        view.addSubview(l)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let side: CGFloat = min(280, view.bounds.width - 60)
        image.frame = CGRect(x: (view.bounds.width - side) / 2, y: view.bounds.midY - side / 2 - 30, width: side, height: side)
        view.viewWithTag(7)?.frame = CGRect(x: 20, y: image.frame.maxY + 16, width: view.bounds.width - 40, height: 40)
    }

    @objc private func close() { dismiss(animated: true) }

    @objc private func share() {
        var items: [Any] = [url]
        if let i = image.image { items.append(i) }
        let s = UIActivityViewController(activityItems: items, applicationActivities: nil)
        s.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(s, animated: true)
    }
}
