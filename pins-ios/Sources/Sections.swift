// A board's sections — the named groups you can split a big board into. View each section's pins,
// make a new section, or delete one (its pins stay on the board). All on your own boards.

import UIKit

final class SectionsVC: UITableViewController {
    private let board: Board
    private var sections: [Section] = []
    private var loading = false
    private var generation = 0
    private var note = "Loading…"

    init(board: Board) {
        self.board = board
        super.init(style: .plain)
        title = "Sections"
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        tableView.backgroundColor = .black
        tableView.separatorColor = Style.faint
        tableView.rowHeight = 60
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "s")
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(newSection))
        let r = UIRefreshControl()
        r.tintColor = .gray
        r.addTarget(self, action: #selector(reload), for: .valueChanged)
        refreshControl = r
        reload()
    }

    @objc private func reload() {
        generation += 1
        loading = false
        load()
    }

    private func load() {
        guard !loading else { return }
        loading = true
        let gen = generation
        Task { [weak self] in
            let r: Result<[Section], Error>
            do { r = .success(try await API.boardSections(self?.board.id ?? "")) } catch { r = .failure(error) }
            guard let s = self, gen == s.generation else { return }
            s.loading = false
            s.refreshControl?.endRefreshing()
            switch r {
            case .success(let secs):
                s.sections = secs
                s.note = secs.isEmpty ? "No sections yet. Tap ＋ to make one." : ""
            case .failure(let e):
                s.sections = []
                s.note = describe(e)
            }
            s.tableView.reloadData()
        }
    }

    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { sections.isEmpty ? 1 : sections.count }

    override func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = t.dequeueReusableCell(withIdentifier: "s", for: ip)
        c.backgroundColor = .black
        var cfg = c.defaultContentConfiguration()
        if sections.isEmpty {
            cfg.text = note
            cfg.textProperties.color = Style.dim
            c.selectionStyle = .none
            c.accessoryType = .none
        } else {
            let sec = sections[ip.row]
            cfg.text = sec.title
            cfg.textProperties.color = .white
            cfg.secondaryText = sec.pinCount == 1 ? "1 pin" : "\(sec.pinCount) pins"
            cfg.secondaryTextProperties.color = Style.dim
            c.selectionStyle = .default
            c.accessoryType = .disclosureIndicator
        }
        c.contentConfiguration = cfg
        return c
    }

    override func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        guard !sections.isEmpty, sections.indices.contains(ip.row) else { return }
        let sec = sections[ip.row]
        let feed = GridVC(sec.title) { bm in try await API.sectionFeed(sec.id, bm) }
        feed.pinEditLabel = "Remove from board"   // a section pin is one of your saved pins
        feed.pinEditAllowsMove = true
        feed.allowsSort = true
        let b = board
        feed.onPage = { Saved.record($0, board: b.name, boardID: b.id) }
        navigationController?.pushViewController(feed, animated: true)
    }

    override func tableView(_ t: UITableView, contextMenuConfigurationForRowAt ip: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard !sections.isEmpty, sections.indices.contains(ip.row) else { return nil }
        let sec = sections[ip.row]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(title: sec.title, children: [
                UIAction(title: "Delete section", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in self?.confirmDelete(sec) },
            ])
        }
    }

    @objc private func newSection() {
        let a = UIAlertController(title: "New section", message: "in “\(board.name)”", preferredStyle: .alert)
        a.addTextField { tf in tf.placeholder = "Section name"; tf.autocapitalizationType = .words; tf.returnKeyType = .done }
        a.addAction(UIAlertAction(title: "Create", style: .default) { [weak self, weak a] _ in
            guard let self = self else { return }
            let name = a?.textFields?.first?.text ?? ""
            let id = self.board.id
            Task { [weak self] in
                do { try await API.createSection(id, name: name); self?.reload() } catch { self?.say(describe(error)) }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func confirmDelete(_ sec: Section) {
        let a = UIAlertController(title: "Delete “\(sec.title)”?",
                                 message: "The section goes away. Its pins stay on the board.",
                                 preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "Delete section", style: .destructive) { [weak self] _ in
            Task { [weak self] in
                do { try await API.deleteSection(sec.id); self?.reload() } catch { self?.say(describe(error)) }
            }
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }

    private func say(_ t: String) {
        flash(t)   // non-blocking toast, no OK to tap
    }
}
