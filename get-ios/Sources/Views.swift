// One screen: paste a link (or many), pick format and quality, pick where it saves, hit Download.
// The queue below shows each item downloading. Plain UIKit, dark, light.

import UIKit
import UniformTypeIdentifiers

let dim = UIColor(white: 0.36, alpha: 1)
let mute = UIColor(white: 0.56, alpha: 1)
let accent = UIColor(red: 0.95, green: 0.64, blue: 0.48, alpha: 1)
let bad = UIColor(red: 0.95, green: 0.46, blue: 0.42, alpha: 1)
let fieldBG = UIColor(white: 0.1, alpha: 1)

final class RootViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate, UIDocumentPickerDelegate {
    private let urlField = UITextField()
    private let pasteBtn = UIButton(type: .system)
    private let formatControl = UISegmentedControl(items: ["M4A", "Best"])
    private let qualityControl = UISegmentedControl(items: ["Highest", "Lowest"])
    private let downloadBtn = UIButton(type: .system)
    private let destLabel = UILabel()
    private let changeBtn = UIButton(type: .system)
    private let clearBtn = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let titleLabel = UILabel()
        titleLabel.text = "yrs. get"
        titleLabel.font = .systemFont(ofSize: 30, weight: .bold)
        titleLabel.textColor = .white

        let hint = UILabel()
        hint.text = "Paste a YouTube link — one, or several at once."
        hint.font = .systemFont(ofSize: 13)
        hint.textColor = mute
        hint.numberOfLines = 0

        urlField.backgroundColor = fieldBG
        urlField.layer.cornerRadius = 10
        urlField.textColor = .white
        urlField.tintColor = accent
        urlField.font = .systemFont(ofSize: 16)
        urlField.attributedPlaceholder = NSAttributedString(string: "https://youtu.be/…", attributes: [.foregroundColor: dim])
        urlField.autocorrectionType = .no
        urlField.autocapitalizationType = .none
        urlField.keyboardType = .URL
        urlField.returnKeyType = .go
        urlField.clearButtonMode = .whileEditing
        urlField.delegate = self
        let pad = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 44))
        urlField.leftView = pad
        urlField.leftViewMode = .always

        pasteBtn.setTitle("Paste", for: .normal)
        pasteBtn.setTitleColor(accent, for: .normal)
        pasteBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        pasteBtn.addTarget(self, action: #selector(pasteTapped), for: .touchUpInside)

        formatControl.selectedSegmentIndex = Downloader.shared.format.rawValue
        formatControl.addTarget(self, action: #selector(formatChanged), for: .valueChanged)
        qualityControl.selectedSegmentIndex = Downloader.shared.quality.rawValue
        qualityControl.addTarget(self, action: #selector(qualityChanged), for: .valueChanged)

        downloadBtn.setTitle("Download", for: .normal)
        downloadBtn.setTitleColor(.black, for: .normal)
        downloadBtn.titleLabel?.font = .systemFont(ofSize: 17, weight: .bold)
        downloadBtn.backgroundColor = accent
        downloadBtn.layer.cornerRadius = 12
        downloadBtn.addTarget(self, action: #selector(download), for: .touchUpInside)

        destLabel.font = .systemFont(ofSize: 13)
        destLabel.textColor = mute
        destLabel.numberOfLines = 1
        destLabel.adjustsFontSizeToFitWidth = true
        destLabel.minimumScaleFactor = 0.8

        changeBtn.setTitle("Change", for: .normal)
        changeBtn.setTitleColor(accent, for: .normal)
        changeBtn.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        changeBtn.addTarget(self, action: #selector(changeDest), for: .touchUpInside)

        clearBtn.setTitle("Clear finished", for: .normal)
        clearBtn.setTitleColor(mute, for: .normal)
        clearBtn.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        clearBtn.addTarget(self, action: #selector(clearFinished), for: .touchUpInside)

        let urlRow = UIStackView(arrangedSubviews: [urlField, pasteBtn])
        urlRow.spacing = 10
        urlRow.alignment = .center
        pasteBtn.setContentHuggingPriority(.required, for: .horizontal)

        let pickers = UIStackView(arrangedSubviews: [formatControl, qualityControl])
        pickers.spacing = 10
        pickers.distribution = .fillEqually

        let destRow = UIStackView(arrangedSubviews: [destLabel, changeBtn])
        destRow.spacing = 8
        destRow.alignment = .center
        changeBtn.setContentHuggingPriority(.required, for: .horizontal)

        let top = UIStackView(arrangedSubviews: [titleLabel, hint, urlRow, pickers, downloadBtn, destRow])
        top.axis = .vertical
        top.spacing = 12
        top.setCustomSpacing(4, after: titleLabel)

        table.backgroundColor = .black
        table.separatorStyle = .none
        table.indicatorStyle = .white
        table.rowHeight = 64
        table.keyboardDismissMode = .onDrag
        table.dataSource = self
        table.delegate = self
        table.register(JobCell.self, forCellReuseIdentifier: "job")

        for v in [top, clearBtn, table] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: g.topAnchor, constant: 12),
            top.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 20),
            top.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -20),
            urlField.heightAnchor.constraint(equalToConstant: 44),
            downloadBtn.heightAnchor.constraint(equalToConstant: 48),
            clearBtn.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 10),
            clearBtn.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -20),
            table.topAnchor.constraint(equalTo: clearBtn.bottomAnchor, constant: 2),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: Downloader.changed, object: nil)
        refresh()
    }

    @objc private func refresh() {
        destLabel.text = "Saving to:  " + Downloader.shared.destinationName
        let hasFinished = Downloader.shared.jobs.contains { if case .done = $0.state { return true }; if case .failed = $0.state { return true }; return false }
        clearBtn.isHidden = !hasFinished
        table.reloadData()
    }

    // MARK: actions

    @objc private func pasteTapped() {
        if let s = UIPasteboard.general.string { urlField.text = s }
    }

    @objc private func formatChanged() { Downloader.shared.setFormat(AudioFormat(rawValue: formatControl.selectedSegmentIndex) ?? .m4a) }
    @objc private func qualityChanged() { Downloader.shared.setQuality(AudioQuality(rawValue: qualityControl.selectedSegmentIndex) ?? .high) }

    @objc private func download() {
        view.endEditing(true)
        Downloader.shared.add(urlField.text ?? "")
        urlField.text = ""
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool { download(); return true }

    @objc private func changeDest() {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        p.allowsMultipleSelection = false
        p.delegate = self
        present(p, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if let folder = urls.first { Downloader.shared.setDestination(folder) }
    }

    @objc private func clearFinished() { Downloader.shared.removeFinished() }

    // MARK: table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { Downloader.shared.jobs.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = tableView.dequeueReusableCell(withIdentifier: "job", for: indexPath) as! JobCell
        let jobs = Downloader.shared.jobs
        if jobs.indices.contains(indexPath.row) { c.show(jobs[indexPath.row]) }
        return c
    }

    // Swipe a row to act on it: left for pause/resume while it's going, right to remove it from the list.
    // All actions use the full-reload path (via the changed notification), so the table never desyncs.

    private func job(at indexPath: IndexPath) -> Job? {
        let jobs = Downloader.shared.jobs
        return jobs.indices.contains(indexPath.row) ? jobs[indexPath.row] : nil
    }

    func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let job = job(at: indexPath) else { return nil }
        switch job.state {
        case .working:
            let a = UIContextualAction(style: .normal, title: "Pause") { _, _, done in
                Downloader.shared.pause(job); done(true)
            }
            a.backgroundColor = mute
            return UISwipeActionsConfiguration(actions: [a])
        case .paused:
            let a = UIContextualAction(style: .normal, title: "Resume") { _, _, done in
                Downloader.shared.resume(job); done(true)
            }
            a.backgroundColor = accent
            return UISwipeActionsConfiguration(actions: [a])
        default:
            return nil
        }
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let job = job(at: indexPath) else { return nil }
        let title: String
        switch job.state { case .done, .failed: title = "Remove"; default: title = "Cancel" }
        let a = UIContextualAction(style: .normal, title: title) { _, _, done in
            Downloader.shared.cancel(job); done(true)
        }
        a.backgroundColor = bad
        return UISwipeActionsConfiguration(actions: [a])
    }
}

/// One queue row: title, a status line, and a progress bar while it downloads.
final class JobCell: UITableViewCell {
    private let name = UILabel()
    private let status = UILabel()
    private let bar = UIProgressView(progressViewStyle: .default)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .black
        selectionStyle = .none
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        name.textColor = .white
        name.lineBreakMode = .byTruncatingTail
        status.font = .systemFont(ofSize: 12)
        status.textColor = mute
        bar.progressTintColor = accent
        bar.trackTintColor = UIColor(white: 0.2, alpha: 1)

        let stack = UIStackView(arrangedSubviews: [name, status, bar])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ job: Job) {
        name.text = job.title
        status.textColor = mute
        bar.isHidden = true
        bar.progress = Float(job.progress)
        switch job.state {
        case .queued:
            status.text = "Queued"
        case .working:
            if job.progress > 0 {
                status.text = "Downloading · \(Int(job.progress * 100))%"
                bar.isHidden = false
            } else {
                status.text = "Finding the audio…"
            }
        case .paused:
            if job.progress > 0 {
                status.text = "Paused · \(Int(job.progress * 100))%"
                bar.isHidden = false
            } else {
                status.text = "Paused"
            }
        case .done(let file):
            status.text = "Saved · \(file)"
            status.textColor = accent
        case .failed(let why):
            status.text = why
            status.textColor = bad
        }
    }
}
