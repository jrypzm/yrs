// The screens: one Songs list with a search bar, loved and sort; a slim strip for what's playing,
// and the player. Plain UIKit, system fonts, no images in lists; the player draws one cover.

import UIKit
import UniformTypeIdentifiers

let dim = UIColor(white: 0.36, alpha: 1)
let mute = UIColor(white: 0.56, alpha: 1)
let accent = UIColor(red: 0.95, green: 0.64, blue: 0.48, alpha: 1)

func clock(_ t: TimeInterval) -> String {
    guard t.isFinite, t >= 0 else { return "0:00" }
    let s = Int(t.rounded(.down))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

func word(_ title: String, size: CGFloat, weight: UIFont.Weight = .bold) -> UIButton {
    let b = UIButton(type: .system)
    b.setTitle(title, for: .normal)
    b.titleLabel?.font = .systemFont(ofSize: size, weight: weight)
    b.contentHorizontalAlignment = .leading
    return b
}

func symbol(_ name: String, _ size: CGFloat, weight: UIImage.SymbolWeight = .semibold) -> UIImage? {
    UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
}

// MARK: - Songs

final class RootViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITableViewDataSourcePrefetching, UIDocumentPickerDelegate, UITextFieldDelegate {
    private let titleLabel = UILabel()
    private let moreBtn = UIButton(type: .system)
    private let searchRow = UIView()
    private let searchField = UITextField()
    private let cancelBtn = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()
    private let strip = NowStrip()

    private var searchHeight: NSLayoutConstraint!
    private var searching = false
    private var query = ""
    private var lovedOnly = false
    private var rows: [Track] = []
    private var watchPicking = false

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        titleLabel.text = "Songs"
        titleLabel.font = .systemFont(ofSize: 30, weight: .bold)
        titleLabel.textColor = .white

        moreBtn.setImage(symbol("ellipsis", 20), for: .normal)
        moreBtn.transform = CGAffineTransform(rotationAngle: .pi / 2)   // plain vertical three dots, no border
        moreBtn.tintColor = .white
        moreBtn.accessibilityLabel = "More"
        moreBtn.showsMenuAsPrimaryAction = true

        searchField.backgroundColor = .black
        searchField.layer.cornerRadius = 10
        searchField.layer.borderWidth = 1
        searchField.layer.borderColor = UIColor(white: 0.2, alpha: 1).cgColor
        searchField.textColor = .white
        searchField.tintColor = accent
        searchField.font = .systemFont(ofSize: 16)
        searchField.attributedPlaceholder = NSAttributedString(string: "Search songs and artists", attributes: [.foregroundColor: dim])
        searchField.clearButtonMode = .whileEditing
        searchField.autocorrectionType = .no
        searchField.autocapitalizationType = .none
        searchField.returnKeyType = .search
        searchField.delegate = self
        let mag = UIImageView(image: symbol("magnifyingglass", 15))
        mag.tintColor = dim
        mag.frame = CGRect(x: 9, y: 10, width: 20, height: 20)
        let leftPad = UIView(frame: CGRect(x: 0, y: 0, width: 36, height: 40))
        leftPad.addSubview(mag)
        searchField.leftView = leftPad
        searchField.leftViewMode = .always
        searchField.addTarget(self, action: #selector(searchChanged), for: .editingChanged)

        cancelBtn.setTitle("Cancel", for: .normal)
        cancelBtn.setTitleColor(accent, for: .normal)
        cancelBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        cancelBtn.addTarget(self, action: #selector(toggleSearch), for: .touchUpInside)

        searchRow.clipsToBounds = true
        searchField.translatesAutoresizingMaskIntoConstraints = false
        cancelBtn.translatesAutoresizingMaskIntoConstraints = false
        searchRow.addSubview(searchField)
        searchRow.addSubview(cancelBtn)

        table.backgroundColor = .black
        table.separatorStyle = .none
        table.indicatorStyle = .white
        table.rowHeight = 62
        table.keyboardDismissMode = .onDrag
        table.dataSource = self
        table.delegate = self
        table.prefetchDataSource = self
        table.register(Row.self, forCellReuseIdentifier: "row")

        empty.numberOfLines = 0
        empty.textColor = mute
        empty.font = .systemFont(ofSize: 16)

        strip.addTarget(self, action: #selector(openPlayer), for: .touchUpInside)

        for v in [titleLabel, moreBtn, searchRow, table, empty, strip] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let g = view.safeAreaLayoutGuide
        searchHeight = searchRow.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 20),
            titleLabel.topAnchor.constraint(equalTo: g.topAnchor, constant: 10),
            moreBtn.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -14),
            moreBtn.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            moreBtn.widthAnchor.constraint(equalToConstant: 44),
            moreBtn.heightAnchor.constraint(equalToConstant: 44),

            searchRow.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            searchRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            searchHeight,
            searchField.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 20),
            searchField.topAnchor.constraint(equalTo: searchRow.topAnchor, constant: 2),
            searchField.heightAnchor.constraint(equalToConstant: 40),
            cancelBtn.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 10),
            cancelBtn.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -16),
            cancelBtn.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),

            table.topAnchor.constraint(equalTo: searchRow.bottomAnchor, constant: 6),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: strip.topAnchor),
            empty.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 20),
            empty.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -20),
            empty.topAnchor.constraint(equalTo: searchRow.bottomAnchor, constant: 30),
            strip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            strip.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            strip.topAnchor.constraint(equalTo: g.bottomAnchor, constant: -60),
        ])

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(libraryChanged), name: Library.changed, object: nil)
        nc.addObserver(self, selector: #selector(playerChanged), name: Player.changed, object: nil)
        nc.addObserver(self, selector: #selector(lovedChanged), name: Library.lovedChanged, object: nil)
        rebuild()
        playerChanged()
    }

    // MARK: sort menu

    private func sortMenu() -> UIMenu {
        let cur = Library.shared.sort
        let recent = UIAction(title: "Recently added", state: cur == .recent ? .on : .off) { [weak self] _ in
            Library.shared.setSort(.recent); self?.moreBtn.menu = self?.moreMenu()
        }
        let title = UIAction(title: "Title (A–Z)", state: cur == .title ? .on : .off) { [weak self] _ in
            Library.shared.setSort(.title); self?.moreBtn.menu = self?.moreMenu()
        }
        return UIMenu(title: "Sort by", image: symbol("arrow.up.arrow.down", 16), children: [recent, title])
    }

    // MARK: the ••• (more) menu — loved filter, sort, and add, all in one place

    private func moreMenu() -> UIMenu {
        var sections: [UIMenuElement] = []
        let hasTracks = !Library.shared.tracks.isEmpty

        // Search and "go to current song" live in here now, so the top bar is just the one ••• button.
        var nav: [UIMenuElement] = []
        if hasTracks {
            nav.append(UIAction(title: "Search", image: symbol("magnifyingglass", 16)) { [weak self] _ in self?.openSearch() })
        }
        if Player.shared.current != nil {
            nav.append(UIAction(title: "Go to current song", image: symbol("scope", 16)) { [weak self] _ in self?.locate() })
        }
        if !nav.isEmpty { sections.append(UIMenu(title: "", options: .displayInline, children: nav)) }

        if hasTracks {
            let loved = UIAction(title: lovedOnly ? "Show all songs" : "Show loved only",
                                 image: symbol(lovedOnly ? "heart.slash" : "heart", 16),
                                 state: lovedOnly ? .on : .off) { [weak self] _ in self?.toggleLovedFilter() }
            sections.append(UIMenu(title: "", options: .displayInline, children: [loved]))
            sections.append(sortMenu())
        }
        sections.append(UIMenu(title: "Add music", image: symbol("plus", 16), children: addActions()))
        return UIMenu(title: "", children: sections)
    }

    // MARK: building the shown list

    private func rebuild() {
        var list = lovedOnly ? Library.shared.lovedTracks : Library.shared.tracks
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            list = list.filter { $0.title.lowercased().contains(q) || $0.artist.lowercased().contains(q) }
        }
        rows = list
        titleLabel.text = lovedOnly ? "Loved" : "Songs"
        moreBtn.menu = moreMenu()
        updateEmpty()
        table.reloadData()
    }

    private func updateEmpty() {
        let noLibrary = Library.shared.tracks.isEmpty
        if noLibrary && searching { closeSearch() }
        table.isHidden = noLibrary || rows.isEmpty
        if noLibrary {
            empty.text = "No songs yet.\n\nTap ••• (top right) → Add music to bring in several songs, or a whole folder, at once (your LocalSend folder works too).\n\nOr open Files → On My iPhone → music and drop audio in there. New songs appear when you reopen the app."
            empty.isHidden = false
            return
        }
        if rows.isEmpty {
            let q = query.trimmingCharacters(in: .whitespaces)
            if !q.isEmpty {
                empty.text = "No songs match “\(q)”."
            } else if lovedOnly {
                empty.text = "No loved songs yet.\n\nTap the heart on a song, or the heart in the player."
            } else {
                empty.text = ""
            }
            empty.isHidden = (empty.text ?? "").isEmpty
        } else {
            empty.isHidden = true
        }
    }

    @objc private func libraryChanged() {
        Player.shared.libraryChanged()
        rebuild()
    }

    @objc private func lovedChanged() {
        if lovedOnly {
            rebuild()
        } else {
            for case let r as Row in table.visibleCells { if let p = r.path { r.setLoved(Library.shared.isLoved(p)) } }
        }
    }

    @objc private func playerChanged() {
        strip.update()
        moreBtn.menu = moreMenu()   // the "Go to current song" item depends on whether something is playing
        for case let r as Row in table.visibleCells { r.mark(playing: r.path != nil && r.path == Player.shared.current?.path) }
    }

    @objc private func toggleLovedFilter() {
        lovedOnly.toggle()
        rebuild()
        if table.numberOfRows(inSection: 0) > 0 { table.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: false) }
    }

    @objc private func searchChanged() { query = searchField.text ?? ""; rebuild() }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool { textField.resignFirstResponder(); return true }

    // MARK: search (an icon that opens a search bar) and locate (jump to the playing song)

    @objc private func toggleSearch() {
        if searching { closeSearch() } else { openSearch() }
    }

    private func openSearch() {
        guard !Library.shared.tracks.isEmpty else { return }
        searching = true
        searchRow.isHidden = false
        searchHeight.constant = 48
        UIView.animate(withDuration: 0.22) { self.view.layoutIfNeeded() }
        searchField.becomeFirstResponder()
    }

    private func closeSearch() {
        searching = false
        searchField.resignFirstResponder()
        searchField.text = ""
        let had = !query.isEmpty
        query = ""
        searchHeight.constant = 0
        UIView.animate(withDuration: 0.22, animations: { self.view.layoutIfNeeded() }) { _ in
            if !self.searching { self.searchRow.isHidden = true }
        }
        if had { rebuild() }
    }

    /// Scroll the list to the song playing now; if a filter or search is hiding it, clear that first.
    @objc private func locate() {
        guard let cur = Player.shared.current else { return }
        if !rows.contains(where: { $0.path == cur.path }) {
            if searching {
                searching = false
                searchField.text = ""
                searchField.resignFirstResponder()
                searchHeight.constant = 0
                searchRow.isHidden = true
            }
            query = ""
            lovedOnly = false
            rebuild()
        }
        guard let i = rows.firstIndex(where: { $0.path == cur.path }) else { return }
        table.scrollToRow(at: IndexPath(row: i, section: 0), at: .middle, animated: true)
    }

    // MARK: table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    /// Warm the covers for rows about to scroll into view, so they're ready before you see them.
    func tableView(_ tableView: UITableView, prefetchRowsAt indexPaths: [IndexPath]) {
        let px = 42 * UIScreen.main.scale
        for ip in indexPaths where rows.indices.contains(ip.row) {
            Library.thumb(for: rows[ip.row], px: px) { _ in }
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let r = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath) as! Row
        let t = rows[indexPath.row]
        r.show(t, loved: Library.shared.isLoved(t.path))
        r.mark(playing: t.path == Player.shared.current?.path)
        return r
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard rows.indices.contains(indexPath.row) else { return }
        Player.shared.play(list: rows, start: indexPath.row)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard rows.indices.contains(indexPath.row) else { return nil }
        let t = rows[indexPath.row]
        let del = UIContextualAction(style: .destructive, title: "Delete") { _, _, done in
            done(true)
            Library.shared.delete(t)
        }
        return UISwipeActionsConfiguration(actions: [del])
    }

    func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard rows.indices.contains(indexPath.row) else { return nil }
        let t = rows[indexPath.row]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            let loved = Library.shared.isLoved(t.path)
            let playNext = UIAction(title: "Play next", image: symbol("text.insert", 15)) { _ in Player.shared.playNext(t) }
            let addQueue = UIAction(title: "Add to queue", image: symbol("text.append", 15)) { _ in Player.shared.addToQueue(t) }
            let love = UIAction(title: loved ? "Unlove" : "Love", image: symbol(loved ? "heart.slash" : "heart", 15)) { _ in Library.shared.toggleLoved(t.path) }
            let del = UIAction(title: "Delete", image: symbol("trash", 15), attributes: .destructive) { _ in Library.shared.delete(t) }
            return UIMenu(children: [playNext, addQueue, love, del])
        }
    }

    // MARK: adding music

    private func addActions() -> [UIAction] {
        let songs = UIAction(title: "Choose songs or a folder", image: symbol("music.note.list", 16)) { [weak self] _ in self?.pick() }
        let auto = UIAction(title: "Auto-import a folder…", image: symbol("folder.badge.plus", 16)) { [weak self] _ in self?.pickWatch() }
        if let name = Library.shared.watchedFolderName {
            let stop = UIAction(title: "Stop auto-import (“\(name)”)", image: symbol("xmark.circle", 16), attributes: .destructive) { _ in Library.shared.clearWatch() }
            return [songs, auto, stop]
        }
        return [songs, auto]
    }

    @objc private func pick() {
        watchPicking = false
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .folder], asCopy: false)
        p.allowsMultipleSelection = true
        p.delegate = self
        present(p, animated: true)
    }

    /// Pick one folder (e.g. On My iPhone → LocalSend) to auto-import from, now and on every open.
    @objc private func pickWatch() {
        watchPicking = true
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        p.allowsMultipleSelection = false
        p.delegate = self
        present(p, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if watchPicking {
            watchPicking = false
            if let folder = urls.first { Library.shared.setWatch(folder) }
        } else {
            Library.shared.importItems(urls)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        watchPicking = false
    }

    // MARK: the player

    @objc private func openPlayer() {
        guard Player.shared.current != nil else { return }
        let p = PlayerViewController()
        p.modalPresentationStyle = .fullScreen
        present(p, animated: true)
    }

    func demoPlay(open: Bool) {
        guard !Library.shared.tracks.isEmpty else { return }
        Player.shared.play(list: Library.shared.tracks, start: 0)
        if open { openPlayer() }
    }
}

/// A song: its cover, name and artist, a little heart if loved, and the length on the right.
final class Row: UITableViewCell {
    private let cover = UIImageView()
    private let coverNote = UIImageView(image: symbol("music.note", 15))
    private let title = UILabel()
    private let artist = UILabel()
    private let heart = UIImageView()
    private let detail = UILabel()
    private(set) var path: String?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .black
        let sel = UIView()
        sel.backgroundColor = UIColor(white: 0.1, alpha: 1)
        selectedBackgroundView = sel

        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 5
        cover.backgroundColor = .black
        coverNote.tintColor = dim
        coverNote.contentMode = .center

        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        artist.font = .systemFont(ofSize: 13)
        artist.textColor = mute
        artist.lineBreakMode = .byTruncatingTail
        heart.image = symbol("heart.fill", 11)
        heart.tintColor = accent
        heart.setContentHuggingPriority(.required, for: .horizontal)
        detail.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        detail.textColor = mute
        detail.setContentHuggingPriority(.required, for: .horizontal)
        detail.setContentCompressionResistancePriority(.required, for: .horizontal)

        let text = UIStackView(arrangedSubviews: [title, artist])
        text.axis = .vertical
        text.spacing = 2
        text.alignment = .leading
        let right = UIStackView(arrangedSubviews: [heart, detail])
        right.axis = .horizontal
        right.spacing = 8
        right.alignment = .center
        right.setContentHuggingPriority(.required, for: .horizontal)
        right.setContentCompressionResistancePriority(.required, for: .horizontal)

        cover.addSubview(coverNote)
        coverNote.translatesAutoresizingMaskIntoConstraints = false
        for v in [cover, text, right] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 42),
            cover.heightAnchor.constraint(equalToConstant: 42),
            coverNote.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            coverNote.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            text.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 12),
            text.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            right.leadingAnchor.constraint(greaterThanOrEqualTo: text.trailingAnchor, constant: 12),
            right.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            right.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ t: Track, loved: Bool) {
        title.text = t.title
        let a = t.artist.isEmpty ? t.album : t.artist
        artist.text = a
        artist.isHidden = a.isEmpty
        detail.text = clock(t.secs)
        path = t.path
        heart.isHidden = !loved
        cover.image = nil
        coverNote.isHidden = false
        let px = 42 * UIScreen.main.scale
        Library.thumb(for: t, px: px) { [weak self] img in
            guard let self = self, self.path == t.path, let img = img else { return }
            self.cover.image = img
            self.coverNote.isHidden = true
        }
        mark(playing: false)
    }

    func setLoved(_ on: Bool) { heart.isHidden = !on }

    func mark(playing: Bool) {
        title.textColor = playing ? accent : .white
        detail.textColor = playing ? accent : mute
    }
}

/// What's playing, along the bottom: its cover, name and artist — tap it for the player, or the button to pause.
final class NowStrip: UIControl {
    private let cover = UIImageView()
    private let coverNote = UIImageView(image: symbol("music.note", 14))
    private let title = UILabel()
    private let artist = UILabel()
    private let button = UIButton(type: .system)
    private let line = UIView()
    private var shownCover: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        line.backgroundColor = UIColor(white: 0.15, alpha: 1)

        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 5
        cover.backgroundColor = .black
        coverNote.tintColor = dim
        coverNote.contentMode = .center

        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.textColor = .white
        title.lineBreakMode = .byTruncatingTail
        artist.font = .systemFont(ofSize: 13)
        artist.textColor = mute
        artist.lineBreakMode = .byTruncatingTail
        button.tintColor = .white
        button.addTarget(self, action: #selector(tap), for: .touchUpInside)

        let text = UIStackView(arrangedSubviews: [title, artist])
        text.axis = .vertical
        text.spacing = 2
        text.alignment = .leading

        cover.addSubview(coverNote)
        coverNote.translatesAutoresizingMaskIntoConstraints = false
        for v in [line, cover, text, button] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            v.isUserInteractionEnabled = v === button
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: topAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 0.5),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            cover.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            cover.widthAnchor.constraint(equalToConstant: 40),
            cover.heightAnchor.constraint(equalToConstant: 40),
            coverNote.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            coverNote.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            text.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 10),
            text.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -8),
            button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            button.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
        update()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tap() { Player.shared.toggle() }

    func update() {
        let p = Player.shared
        isHidden = p.current == nil
        title.text = p.current?.title
        let a = p.current.map { $0.artist.isEmpty ? $0.album : $0.artist } ?? ""
        artist.text = a
        artist.isHidden = a.isEmpty
        button.setImage(symbol(p.isPlaying ? "pause.fill" : "play.fill", 20, weight: .regular), for: .normal)
        button.accessibilityLabel = p.isPlaying ? "Pause" : "Play"
        // only reload the cover when the song itself changes, so play/pause doesn't flicker it
        if shownCover != p.current?.path {
            shownCover = p.current?.path
            cover.image = nil
            coverNote.isHidden = p.current == nil
            if let t = p.current {
                let px = 40 * UIScreen.main.scale
                let path = t.path
                Library.thumb(for: t, px: px) { [weak self] img in
                    guard let self = self, self.shownCover == path, let img = img else { return }
                    self.cover.image = img
                    self.coverNote.isHidden = true
                }
            }
        }
    }
}

// MARK: - The player

final class PlayerViewController: UIViewController {
    private let cover = UIImageView()
    private let letter = UILabel()
    private let songTitle = UILabel()
    private let artist = UILabel()
    private let heart = UIButton(type: .system)
    private let slider = UISlider()
    private let now = UILabel()
    private let left = UILabel()
    private let prevButton = UIButton(type: .system)
    private let play = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let shuffleWord = word("Shuffle", size: 15, weight: .semibold)
    private let upNextWord = word("Up next", size: 15, weight: .semibold)
    private let repeatWord = word("Repeat", size: 15, weight: .semibold)
    private let format = UILabel()
    private let close = UIButton(type: .system)
    private var timer: Timer?
    private var dragging = false
    private var shownCover: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 8
        cover.backgroundColor = .black
        letter.font = .systemFont(ofSize: 120, weight: .bold)
        letter.textColor = UIColor(white: 0.22, alpha: 1)
        letter.textAlignment = .center
        songTitle.font = .systemFont(ofSize: 24, weight: .bold)
        songTitle.textColor = .white
        artist.font = .systemFont(ofSize: 16)
        artist.textColor = mute
        heart.tintColor = mute
        heart.accessibilityLabel = "Love"
        heart.addTarget(self, action: #selector(goLove), for: .touchUpInside)
        for l in [now, left] {
            l.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            l.textColor = mute
        }
        left.textAlignment = .right
        slider.minimumTrackTintColor = accent
        slider.maximumTrackTintColor = UIColor(white: 0.2, alpha: 1)
        slider.setThumbImage(Self.dot(10), for: .normal)
        slider.setThumbImage(Self.dot(16), for: .highlighted)
        slider.addTarget(self, action: #selector(scrubbing), for: .valueChanged)
        slider.addTarget(self, action: #selector(scrubbed), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        let mid = UIImage.SymbolConfiguration(pointSize: 24, weight: .bold)
        let big = UIImage.SymbolConfiguration(pointSize: 34, weight: .bold)
        prevButton.setImage(UIImage(systemName: "backward.fill", withConfiguration: mid), for: .normal)
        nextButton.setImage(UIImage(systemName: "forward.fill", withConfiguration: mid), for: .normal)
        play.setPreferredSymbolConfiguration(big, forImageIn: .normal)
        prevButton.accessibilityLabel = "Previous"
        nextButton.accessibilityLabel = "Next"
        prevButton.addTarget(self, action: #selector(goPrev), for: .touchUpInside)
        play.addTarget(self, action: #selector(goPlay), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(goNext), for: .touchUpInside)
        shuffleWord.addTarget(self, action: #selector(goShuffle), for: .touchUpInside)
        upNextWord.addTarget(self, action: #selector(goUpNext), for: .touchUpInside)
        repeatWord.addTarget(self, action: #selector(goRepeat), for: .touchUpInside)
        upNextWord.contentHorizontalAlignment = .center
        upNextWord.setTitleColor(mute, for: .normal)
        repeatWord.contentHorizontalAlignment = .trailing
        format.font = .systemFont(ofSize: 11, weight: .semibold)
        format.textColor = dim

        close.setImage(symbol("chevron.down", 18), for: .normal)
        close.tintColor = mute
        close.accessibilityLabel = "Close"
        close.addTarget(self, action: #selector(goClose), for: .touchUpInside)
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(goClose))
        swipe.direction = .down
        view.addGestureRecognizer(swipe)

        let controls = UIStackView(arrangedSubviews: [prevButton, play, nextButton])
        controls.axis = .horizontal
        controls.distribution = .equalCentering
        let words = UIStackView(arrangedSubviews: [shuffleWord, upNextWord, repeatWord])
        words.distribution = .fillEqually

        for v in [close, cover, letter, songTitle, artist, heart, slider, now, left, controls, words, format] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: g.topAnchor, constant: 2),
            close.centerXAnchor.constraint(equalTo: g.centerXAnchor),
            close.widthAnchor.constraint(equalToConstant: 60),
            close.heightAnchor.constraint(equalToConstant: 36),
            cover.topAnchor.constraint(equalTo: close.bottomAnchor, constant: 8),
            cover.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 28),
            cover.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -28),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor),
            letter.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            letter.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            songTitle.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 26),
            songTitle.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            songTitle.trailingAnchor.constraint(equalTo: heart.leadingAnchor, constant: -10),
            heart.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            heart.centerYAnchor.constraint(equalTo: songTitle.centerYAnchor),
            heart.widthAnchor.constraint(equalToConstant: 40),
            heart.heightAnchor.constraint(equalToConstant: 40),
            artist.topAnchor.constraint(equalTo: songTitle.bottomAnchor, constant: 4),
            artist.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            artist.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            slider.topAnchor.constraint(equalTo: artist.bottomAnchor, constant: 22),
            slider.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            slider.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            now.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 2),
            now.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            left.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 2),
            left.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            controls.topAnchor.constraint(equalTo: now.bottomAnchor, constant: 18),
            controls.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 40),
            controls.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -40),
            words.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 22),
            words.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            words.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            format.topAnchor.constraint(equalTo: words.bottomAnchor, constant: 10),
            format.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
        ])
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(changed), name: Player.changed, object: nil)
        nc.addObserver(self, selector: #selector(updateHeart), name: Library.lovedChanged, object: nil)
        nc.addObserver(self, selector: #selector(stopClock), name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(startClock), name: UIApplication.willEnterForegroundNotification, object: nil)
        changed()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        if view.window == nil { cover.image = nil; shownCover = nil }
    }

    private static func dot(_ d: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: d, height: d)).image { c in
            UIColor.white.setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: d, height: d))
        }
    }

    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); startClock() }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); stopClock() }

    @objc private func startClock() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        timer?.tolerance = 0.2
        tick()
    }

    @objc private func stopClock() { timer?.invalidate(); timer = nil }

    private func tick() {
        guard !dragging else { return }
        let p = Player.shared
        let d = max(p.duration, 0.1)
        slider.value = Float(p.position / d)
        now.text = clock(p.position)
        left.text = "-" + clock(max(d - p.position, 0))
    }

    @objc private func updateHeart() {
        guard let t = Player.shared.current else { return }
        let loved = Library.shared.isLoved(t.path)
        heart.setImage(symbol(loved ? "heart.fill" : "heart", 20), for: .normal)
        heart.tintColor = loved ? accent : mute
    }

    @objc private func changed() {
        let p = Player.shared
        guard let t = p.current else { dismiss(animated: true); return }
        songTitle.text = t.title
        artist.text = t.artist.isEmpty ? t.album : t.artist
        play.setImage(UIImage(systemName: p.isPlaying ? "pause.fill" : "play.fill"), for: .normal)
        play.accessibilityLabel = p.isPlaying ? "Pause" : "Play"
        shuffleWord.setTitleColor(p.shuffle ? accent : mute, for: .normal)
        repeatWord.setTitle(p.repeatMode == .one ? "Repeat one" : "Repeat", for: .normal)
        repeatWord.setTitleColor(p.repeatMode == .off ? mute : accent, for: .normal)
        format.text = Library.shared.url(t).pathExtension.uppercased()
        updateHeart()
        if shownCover != t.path {
            shownCover = t.path
            letter.text = String(t.title.prefix(1)).uppercased()
            cover.image = nil
            letter.isHidden = false
            let url = Library.shared.url(t)
            let px = max(view.bounds.width - 56, 100) * UIScreen.main.scale
            DispatchQueue.global(qos: .userInitiated).async {
                let img = Library.cover(url, px: px)
                DispatchQueue.main.async {
                    guard self.shownCover == t.path else { return }
                    self.cover.image = img
                    self.letter.isHidden = img != nil
                }
            }
        }
        tick()
    }

    @objc private func scrubbing() {
        dragging = true
        now.text = clock(Double(slider.value) * Player.shared.duration)
    }

    @objc private func scrubbed() {
        Player.shared.seek(to: Double(slider.value) * Player.shared.duration)
        dragging = false
        tick()
    }

    @objc private func goClose() { dismiss(animated: true) }
    @objc private func goPrev() { Player.shared.previous() }
    @objc private func goPlay() { Player.shared.toggle() }
    @objc private func goNext() { Player.shared.next() }
    @objc private func goShuffle() { Player.shared.setShuffle(!Player.shared.shuffle) }
    @objc private func goRepeat() { Player.shared.cycleRepeat() }
    @objc private func goLove() { if let t = Player.shared.current { Library.shared.toggleLoved(t.path) } }

    @objc private func goUpNext() {
        let vc = UpNextViewController()
        if let sheet = vc.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(vc, animated: true)
    }
}

// MARK: - Up next

final class UpNextViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let titleLabel = UILabel()
    private let clearBtn = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()
    private var rows: [Track] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        titleLabel.text = "Up next"
        titleLabel.font = .systemFont(ofSize: 22, weight: .bold)
        titleLabel.textColor = .white
        clearBtn.setTitle("Clear", for: .normal)
        clearBtn.setTitleColor(mute, for: .normal)
        clearBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        clearBtn.addTarget(self, action: #selector(clearAll), for: .touchUpInside)
        table.backgroundColor = .black
        table.separatorStyle = .none
        table.indicatorStyle = .white
        table.rowHeight = 62
        table.dataSource = self
        table.delegate = self
        table.register(Row.self, forCellReuseIdentifier: "row")
        empty.text = "Nothing up next."
        empty.textColor = mute
        empty.font = .systemFont(ofSize: 16)
        empty.textAlignment = .center

        for v in [titleLabel, clearBtn, table, empty] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 20),
            titleLabel.topAnchor.constraint(equalTo: g.topAnchor, constant: 18),
            clearBtn.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -20),
            clearBtn.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            table.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            empty.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            empty.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 40),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: Player.changed, object: nil)
        reload()
    }

    @objc private func reload() {
        rows = Player.shared.upcoming
        empty.isHidden = !rows.isEmpty
        clearBtn.isHidden = rows.isEmpty
        table.reloadData()
    }

    @objc private func clearAll() { Player.shared.clearUpcoming() }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let r = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath) as! Row
        let t = rows[indexPath.row]
        r.show(t, loved: Library.shared.isLoved(t.path))
        return r
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        Player.shared.jump(toUpcoming: indexPath.row)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let remove = UIContextualAction(style: .normal, title: "Remove") { _, _, done in
            done(true)
            Player.shared.removeUpcoming(at: indexPath.row)
        }
        remove.backgroundColor = UIColor(red: 0.6, green: 0.2, blue: 0.2, alpha: 1)
        return UISwipeActionsConfiguration(actions: [remove])
    }
}
