// Search across everything Pinterest indexes, not just pins: a scope switcher in the title bar flips
// between Pins, Boards, People and Videos. Each scope is its own screen, built once and kept, so
// switching back is instant.

import UIKit

/// The search results screen: a four-way scope switcher (Pins · Boards · People · Videos) over a child
/// screen for the chosen scope.
final class ScopedSearchVC: UIViewController {
    private let query: String
    private let control = UISegmentedControl(items: ["Pins", "Boards", "People", "Videos"])
    private var built: [Int: UIViewController] = [:]
    private var current: UIViewController?

    init(_ query: String) {
        self.query = query
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        navigationItem.backButtonDisplayMode = .minimal
        control.selectedSegmentIndex = 0
        control.selectedSegmentTintColor = Style.accent
        control.backgroundColor = Style.card
        control.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 13, weight: .semibold)], for: .normal)
        control.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 13, weight: .semibold)], for: .selected)
        control.addTarget(self, action: #selector(switchScope), for: .valueChanged)
        navigationItem.titleView = control
        show(0)
    }

    @objc private func switchScope() { show(control.selectedSegmentIndex) }

    private func child(_ i: Int) -> UIViewController {
        if let c = built[i] { return c }
        let q = query
        let vc: UIViewController
        switch i {
        case 1: vc = BoardsGridVC(title: "Boards") { bm, done in Pinterest.searchBoards(q, bookmark: bm, done: done) }
        case 2: vc = PeopleVC { bm, done in Pinterest.searchPeople(q, bookmark: bm, done: done) }
        case 3: vc = GridVC("Videos") { bm, done in Pinterest.search(q, scope: "videos", bookmark: bm, done: done) }
        default: vc = GridVC("Pins") { bm, done in Pinterest.search(q, scope: "pins", bookmark: bm, done: done) }
        }
        built[i] = vc
        return vc
    }

    private func show(_ i: Int) {
        let vc = child(i)
        guard vc !== current else { return }
        current?.willMove(toParent: nil)
        current?.view.removeFromSuperview()
        current?.removeFromParent()
        addChild(vc)
        vc.view.frame = view.bounds
        vc.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(vc.view)
        vc.didMove(toParent: self)
        current = vc
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        current?.view.frame = view.bounds
    }
}

// MARK: - boards results

/// A two-column grid of boards from any source (here: a boards search). Tapping one opens its pins.
final class BoardsGridVC: UICollectionViewController, UICollectionViewDelegateFlowLayout {
    typealias Fetch = (_ bookmark: String?, _ done: @escaping (Result<([Board], String?), APIError>) -> Void) -> Void

    private let fetch: Fetch
    private var boards: [Board] = []
    private var bookmark: String?
    private var more = true
    private var loading = false
    private var generation = 0
    private let note = UILabel()

    init(title: String, fetch: @escaping Fetch) {
        self.fetch = fetch
        let l = UICollectionViewFlowLayout()
        l.minimumInteritemSpacing = 10
        l.minimumLineSpacing = 16
        l.sectionInset = UIEdgeInsets(top: 12, left: 12, bottom: 24, right: 12)
        super.init(collectionViewLayout: l)
        self.title = title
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
        reload()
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
        fetch(first ? nil : bookmark) { [weak self] r in
            guard let s = self, gen == s.generation else { return }
            s.loading = false
            switch r {
            case .success(let (bs, bm)):
                if first { s.boards = bs } else { s.boards += bs }
                s.bookmark = bm
                s.more = bm != nil && !bs.isEmpty
                s.note.text = s.boards.isEmpty ? "No boards found." : nil
                s.collectionView.reloadData()
            case .failure(let e):
                if first { s.boards = []; s.collectionView.reloadData() }
                s.more = false
                s.note.text = s.boards.isEmpty ? e.description : nil
            }
        }
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let w = floor((cv.bounds.width - 12 * 2 - 10) / 2)
        return CGSize(width: w, height: w + 46)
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
        navigationController?.pushViewController(GridVC(b.name) { bm, done in Pinterest.boardFeed(boardID: b.id, bookmark: bm, done: done) }, animated: true)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        Images.forget()
    }
}

// MARK: - people results

/// A list of people from a people search. Tapping one opens that person's pins.
final class PeopleVC: UITableViewController {
    typealias Fetch = (_ bookmark: String?, _ done: @escaping (Result<([Person], String?), APIError>) -> Void) -> Void

    private let fetch: Fetch
    private var people: [Person] = []
    private var bookmark: String?
    private var more = true
    private var loading = false
    private var generation = 0
    private var note = "Loading…"

    init(fetch: @escaping Fetch) {
        self.fetch = fetch
        super.init(style: .plain)
        title = "People"
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        tableView.backgroundColor = .black
        tableView.separatorColor = Style.faint
        tableView.rowHeight = 72
        tableView.register(PersonCell.self, forCellReuseIdentifier: "p")
        reload()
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
        let gen = generation
        fetch(first ? nil : bookmark) { [weak self] r in
            guard let s = self, gen == s.generation else { return }
            s.loading = false
            switch r {
            case .success(let (ps, bm)):
                if first { s.people = ps } else { s.people += ps }
                s.bookmark = bm
                s.more = bm != nil && !ps.isEmpty
                s.note = s.people.isEmpty ? "No people found." : ""
                s.tableView.reloadData()
            case .failure(let e):
                if first { s.people = []; s.tableView.reloadData() }
                s.more = false
                s.note = s.people.isEmpty ? e.description : ""
                s.tableView.reloadData()
            }
        }
    }

    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { people.isEmpty ? 1 : people.count }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        if people.isEmpty {
            let c = UITableViewCell(style: .default, reuseIdentifier: nil)
            c.backgroundColor = .black
            var cfg = c.defaultContentConfiguration()
            cfg.text = note
            cfg.textProperties.color = Style.dim
            c.contentConfiguration = cfg
            c.selectionStyle = .none
            return c
        }
        let c = t.dequeueReusableCell(withIdentifier: "p", for: ip) as! PersonCell
        c.show(people[ip.item])
        return c
    }

    override func tableView(_ t: UITableView, willDisplay cell: UITableViewCell, forRowAt ip: IndexPath) {
        if more, !loading, !people.isEmpty, ip.row >= people.count - 4 { load(first: false) }
    }

    override func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        guard !people.isEmpty, people.indices.contains(ip.row) else { return }
        let name = people[ip.row].username
        guard !name.isEmpty else { return }
        navigationController?.pushViewController(GridVC("@" + name) { bm, done in Pinterest.user(name, bookmark: bm, done: done) }, animated: true)
    }
}

/// One person in a People search: round avatar, name, @handle and follower count.
final class PersonCell: UITableViewCell {
    private let avatar = UIImageView()
    private let name = UILabel()
    private let sub = UILabel()
    private var task: URLSessionDataTask?
    private var url: URL?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .black
        let bg = UIView(); bg.backgroundColor = Style.card; selectedBackgroundView = bg
        avatar.contentMode = .scaleAspectFill
        avatar.clipsToBounds = true
        avatar.backgroundColor = Style.card
        contentView.addSubview(avatar)
        name.font = .systemFont(ofSize: 16, weight: .semibold)
        name.textColor = .white
        contentView.addSubview(name)
        sub.font = .systemFont(ofSize: 13)
        sub.textColor = Style.dim
        contentView.addSubview(sub)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s: CGFloat = 48
        avatar.frame = CGRect(x: 16, y: (contentView.bounds.height - s) / 2, width: s, height: s)
        avatar.layer.cornerRadius = s / 2
        let x = 16 + s + 14
        name.frame = CGRect(x: x, y: 16, width: contentView.bounds.width - x - 16, height: 20)
        sub.frame = CGRect(x: x, y: 38, width: contentView.bounds.width - x - 16, height: 18)
    }

    func show(_ p: Person) {
        task?.cancel()
        avatar.image = nil
        name.text = p.fullName
        var bits: [String] = ["@\(p.username)"]
        if p.followers > 0 { bits.append("\(Format.compact(p.followers)) followers") }
        sub.text = bits.joined(separator: "  ·  ")
        guard let u = p.image else { url = nil; return }
        url = u
        task = Images.thumb(u, side: 120) { [weak self] img in
            guard let s = self, s.url == u else { return }
            s.avatar.image = img
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        task = nil
        url = nil
        avatar.image = nil
    }
}

/// Short counts, Pinterest-style: 1.2k, 3.4M.
enum Format {
    static func compact(_ n: Int) -> String {
        switch n {
        case 1_000_000...: return String(format: "%.1fM", Double(n) / 1_000_000).replacingOccurrences(of: ".0", with: "")
        case 1_000...: return String(format: "%.1fk", Double(n) / 1_000).replacingOccurrences(of: ".0", with: "")
        default: return "\(n)"
        }
    }
}
