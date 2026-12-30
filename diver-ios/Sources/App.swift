// Diver, the test: one search bar, results, a tap downloads, and every song says how long it took.
import UIKit

@main final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds); w.backgroundColor = .black; w.overrideUserInterfaceStyle = .dark; w.rootViewController = Screen(); w.makeKeyAndVisible(); window = w
        Jobs.shared.wake()
        Task { _ = try? await Tube.visitor() }                  // so the first search doesn't have to
        #if DEMO
        Demo.run(w.rootViewController as! Screen)
        #endif
        return true
    }
    func application(_ a: UIApplication, handleEventsForBackgroundURLSession id: String, completionHandler: @escaping () -> Void) { Jobs.shared.woken = completionHandler; Jobs.shared.wake() }
}

let grey = UIColor(white: 0.55, alpha: 1), blue = UIColor(red: 0.56, green: 0.78, blue: 0.93, alpha: 1)

final class Screen: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    let field = UITextField(), table = UITableView(), note = UILabel(), way = UISwitch(), wayText = UILabel()
    var found: [Song] = [], asked = "", asking: Task<Void, Never>?
    private var bottom: NSLayoutConstraint!
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black
        field.attributedPlaceholder = NSAttributedString(string: "Song name, or paste a link", attributes: [.foregroundColor: UIColor(white: 0.45, alpha: 1)])
        field.font = .systemFont(ofSize: 22, weight: .medium); field.textColor = .white; field.tintColor = blue; field.returnKeyType = .search; field.clearButtonMode = .always; field.autocorrectionType = .no; field.autocapitalizationType = .none
        field.delegate = self; field.addTarget(self, action: #selector(typed), for: .editingChanged)
        note.font = .systemFont(ofSize: 14); note.textColor = grey; note.numberOfLines = 0
        wayText.font = .systemFont(ofSize: 14); wayText.textColor = grey; wayText.numberOfLines = 0; wayText.text = "Goes on while the app is closed"
        way.isOn = true; way.onTintColor = blue; way.addTarget(self, action: #selector(turned), for: .valueChanged)
        table.backgroundColor = .black; table.separatorStyle = .none; table.dataSource = self; table.delegate = self; table.rowHeight = 76; table.keyboardDismissMode = .onDrag; table.register(Row.self, forCellReuseIdentifier: "r")
        let line = UIView(); line.backgroundColor = UIColor(white: 0.18, alpha: 1)
        for v in [field, line, note, table, wayText, way] { v.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(v) }
        let g = view.safeAreaLayoutGuide; bottom = way.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -14)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: g.topAnchor, constant: 14), field.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), field.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18), field.heightAnchor.constraint(equalToConstant: 48),
            line.topAnchor.constraint(equalTo: field.bottomAnchor), line.leadingAnchor.constraint(equalTo: field.leadingAnchor), line.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24), line.heightAnchor.constraint(equalToConstant: 1),
            note.topAnchor.constraint(equalTo: line.bottomAnchor, constant: 10), note.leadingAnchor.constraint(equalTo: line.leadingAnchor), note.trailingAnchor.constraint(equalTo: line.trailingAnchor),
            table.topAnchor.constraint(equalTo: note.bottomAnchor, constant: 8), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor), table.bottomAnchor.constraint(equalTo: way.topAnchor, constant: -12),
            wayText.leadingAnchor.constraint(equalTo: line.leadingAnchor), wayText.centerYAnchor.constraint(equalTo: way.centerYAnchor), wayText.trailingAnchor.constraint(lessThanOrEqualTo: way.leadingAnchor, constant: -12), way.trailingAnchor.constraint(equalTo: line.trailingAnchor), bottom,
        ])
        note.text = "Test version. Songs land in Files, On My iPhone, Diver."
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: Jobs.changed, object: nil)
    }
    @objc private func turned() { Jobs.shared.asleep = way.isOn }
    @objc private func moved() { for c in table.visibleCells { (c as? Row)?.look() } }

    func textFieldShouldReturn(_ t: UITextField) -> Bool { t.resignFirstResponder(); find(0); return true }
    @objc private func typed() { find(0.35) }
    func find(_ wait: Double) {
        let q = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines); if q == asked { return }
        asking?.cancel(); asked = q
        guard q.count > 1 else { found = []; table.reloadData(); return }
        asking = Task { @MainActor in
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)); if Task.isCancelled { return } }
            let t = Date()
            do {
                let a: [Song]; if let id = Tube.number(q) { a = [try await Tube.link(id).1] } else { a = try await Tube.search(q) }
                if Task.isCancelled { return }
                found = a; note.text = a.isEmpty ? "Nothing found" : String(format: "Found in %.1f s", Date().timeIntervalSince(t)); table.reloadData(); if !a.isEmpty { table.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: false) }
                // the links of the first few are fetched now, so a tap begins at once
                for s in a.prefix(3) where Tube.ready(s.id) == nil { if Task.isCancelled { return }; _ = try? await Tube.link(s.id) }
            } catch { if !Task.isCancelled { asked = ""; note.text = error.localizedDescription } }
        }
    }
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { found.count }
    func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell { let c = t.dequeueReusableCell(withIdentifier: "r", for: i) as! Row; c.song = found[i.row]; return c }
    func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) { t.deselectRow(at: i, animated: false); field.resignFirstResponder(); Jobs.shared.get(found[i.row]) }
}

final class Row: UITableViewCell {
    let art = UIImageView(), name = UILabel(), who = UILabel(), side = UILabel(), bar = UIView()
    private var part: CGFloat = 0
    var song: Song? { didSet { fill() } }
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier); backgroundColor = .black; selectionStyle = .none
        art.backgroundColor = UIColor(white: 0.1, alpha: 1); art.layer.cornerRadius = 7; art.clipsToBounds = true; art.contentMode = .scaleAspectFill
        name.font = .systemFont(ofSize: 16.5, weight: .medium); name.textColor = .white; who.font = .systemFont(ofSize: 14); who.textColor = grey; side.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular); side.textColor = grey; side.textAlignment = .right; bar.backgroundColor = blue
        for v in [art, name, who, side, bar] { contentView.addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError() }
    private func fill() {
        guard let s = song else { return }
        name.text = s.name; art.image = nil; look()
        if let u = s.cover(160) { Task { @MainActor in if let (d, _) = try? await Tube.line.data(from: u), self.song?.id == s.id { self.art.image = UIImage(data: d) } } }
    }
    func look() {
        guard let s = song else { return }
        let plain = [s.artist, s.album].filter { !$0.isEmpty }.joined(separator: ", "); var line = plain, right = s.secs > 0 ? "\(s.secs / 60):" + String(format: "%02d", s.secs % 60) : "", c = grey; part = 0
        if let j = Jobs.shared.job(s.id) {
            switch j.state {
            case .link: line = "Asking for the link"; c = blue
            case .load: part = CGFloat(j.part); right = "\(Int(j.part * 100)) %"; c = blue
            case .wait: part = 1; line = "Cover and tags"; c = blue
            case .done: right = String(format: "%.1f s", j.t.link + j.t.load + j.t.make); line = String(format: "Saved. Link %.1f, song %.1f, tags %.1f, %.1f MB, %d kbps", j.t.link, j.t.load, j.t.make, Double(j.size) / 1048576, j.rate / 1000); c = .white
            case .wrong(let e): line = e + ". Tap to try again"; right = "" ; c = .white
            }
        }
        who.text = line; side.text = right; side.textColor = c; setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews(); let w = contentView.bounds.width, h = contentView.bounds.height
        art.frame = CGRect(x: 24, y: (h - 54) / 2, width: 54, height: 54); side.frame = CGRect(x: w - 24 - 58, y: 0, width: 58, height: h)
        name.frame = CGRect(x: 96, y: h / 2 - 22, width: w - 96 - 90, height: 21); who.frame = CGRect(x: 96, y: h / 2 + 2, width: w - 96 - 90, height: 19); bar.frame = CGRect(x: 96, y: h - 3, width: (w - 96 - 24) * part, height: 2)
        if side.text == "" || who.text?.hasPrefix("Saved") == true { who.adjustsFontSizeToFitWidth = true; who.minimumScaleFactor = 0.7 } else { who.adjustsFontSizeToFitWidth = false }
    }
}
