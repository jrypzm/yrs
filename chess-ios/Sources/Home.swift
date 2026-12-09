// The front of the app: start a pass-and-play game or a bot game, resume one in progress, and reach
// Settings and Stats. Plus the little setup screen for choosing the bot's difficulty and your colour.

import UIKit

final class HomeVC: UIViewController {

    private let stack = UIStackView()
    private var resumeButton: UIButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "gearshape"), style: .plain, target: self, action: #selector(openSettings))
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "chart.bar"), style: .plain, target: self, action: #selector(openStats))

        let title = UILabel()
        title.text = "yrs. chess"
        title.font = .systemFont(ofSize: 34, weight: .bold)
        title.textColor = Palette.text
        title.textAlignment = .center

        let subtitle = UILabel()
        subtitle.text = "offline · no ads · no accounts"
        subtitle.font = .systemFont(ofSize: 14, weight: .medium)
        subtitle.textColor = Palette.subtext
        subtitle.textAlignment = .center

        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .fill
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
        ])

        let header = UIStackView(arrangedSubviews: [title, subtitle])
        header.axis = .vertical; header.spacing = 4
        stack.addArrangedSubview(header)
        stack.setCustomSpacing(34, after: header)

        stack.addArrangedSubview(bigButton("Play a Friend", "Pass and play on one phone", primary: true, action: #selector(passPlay)))
        stack.addArrangedSubview(bigButton("Play the Bot", "Easy · Medium · Hard · Extreme", primary: false, action: #selector(playBot)))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshResume()
    }

    private func refreshResume() {
        resumeButton?.removeFromSuperview()
        resumeButton = nil
        guard Store.hasSavedGame else { return }
        let b = bigButton("Resume game", "Pick up where you left off", primary: false, action: #selector(resume))
        b.configuration?.baseBackgroundColor = Palette.accent.withAlphaComponent(0.18)
        stack.insertArrangedSubview(b, at: 1)
        resumeButton = b
    }

    // MARK: Actions

    @objc private func passPlay() {
        push(GameVC(game: Game(mode: .passPlay), whiteBottom: true))
    }

    @objc private func playBot() {
        navigationController?.pushViewController(BotSetupVC(), animated: true)
    }

    @objc private func resume() {
        guard let saved = Store.load() else { refreshResume(); return }
        let (game, whiteBottom) = Game.restore(saved)
        push(GameVC(game: game, whiteBottom: whiteBottom))
    }

    @objc private func openSettings() { navigationController?.pushViewController(SettingsVC(), animated: true) }
    @objc private func openStats() { navigationController?.pushViewController(StatsVC(), animated: true) }

    private func push(_ vc: UIViewController) { navigationController?.pushViewController(vc, animated: true) }

    private func bigButton(_ title: String, _ subtitle: String, primary: Bool, action: Selector) -> UIButton {
        var cfg = UIButton.Configuration.filled()
        cfg.title = title
        cfg.subtitle = subtitle
        cfg.baseBackgroundColor = primary ? Palette.accent : Palette.panel
        cfg.baseForegroundColor = primary ? .black : Palette.text
        cfg.cornerStyle = .large
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18)
        cfg.titleAlignment = .leading
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { var o = $0; o.font = .systemFont(ofSize: 20, weight: .semibold); return o }
        cfg.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { var o = $0; o.font = .systemFont(ofSize: 13, weight: .regular); return o }
        let b = UIButton(configuration: cfg)
        b.contentHorizontalAlignment = .leading
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }
}

// MARK: - Bot setup

final class BotSetupVC: UIViewController {

    private let difficulty = UISegmentedControl(items: Engine.Level.allCases.map { $0.label })
    private let colorPick = UISegmentedControl(items: ["White", "Black", "Random"])
    private let blurb = UILabel()

    private let blurbs: [Engine.Level: String] = [
        .easy: "Plays fast and loose — great for a relaxed game or for learning.",
        .medium: "A steady club-ish opponent that punishes big mistakes.",
        .hard: "Looks several moves ahead and rarely blunders.",
        .extreme: "Searches as deep as your phone allows. Bring your best.",
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        title = "Play the Bot"

        difficulty.selectedSegmentIndex = 1
        colorPick.selectedSegmentIndex = 0
        for s in [difficulty, colorPick] { s.selectedSegmentTintColor = Palette.accent; s.backgroundColor = Palette.panel }
        difficulty.addAction(UIAction { [weak self] _ in self?.updateBlurb() }, for: .valueChanged)

        let diffTitle = sectionLabel("Difficulty")
        let colorTitle = sectionLabel("You play")

        blurb.font = .systemFont(ofSize: 14)
        blurb.textColor = Palette.subtext
        blurb.numberOfLines = 0
        updateBlurb()

        var startCfg = UIButton.Configuration.filled()
        startCfg.title = "Start game"
        startCfg.baseBackgroundColor = Palette.accent
        startCfg.baseForegroundColor = .black
        startCfg.cornerStyle = .large
        startCfg.contentInsets = NSDirectionalEdgeInsets(top: 13, leading: 18, bottom: 13, trailing: 18)
        startCfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { var o = $0; o.font = .systemFont(ofSize: 18, weight: .semibold); return o }
        let start = UIButton(configuration: startCfg)
        start.addAction(UIAction { [weak self] _ in self?.start() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [diffTitle, difficulty, blurb, colorTitle, colorPick, start])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(26, after: blurb)
        stack.setCustomSpacing(26, after: colorPick)
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
        ])
    }

    private func sectionLabel(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.font = .systemFont(ofSize: 13, weight: .semibold); l.textColor = Palette.subtext
        return l
    }

    private func updateBlurb() {
        let level = Engine.Level.allCases[difficulty.selectedSegmentIndex]
        blurb.text = blurbs[level]
    }

    private func start() {
        let level = Engine.Level.allCases[difficulty.selectedSegmentIndex]
        let humanWhite: Bool
        switch colorPick.selectedSegmentIndex {
        case 1: humanWhite = false
        case 2: humanWhite = Bool.random()
        default: humanWhite = true
        }
        let game = Game(mode: .bot(level: level, humanWhite: humanWhite))
        let vc = GameVC(game: game, whiteBottom: humanWhite)
        if var stack = navigationController?.viewControllers {
            stack.removeLast()        // drop this setup screen so Back from the game goes Home
            stack.append(vc)
            navigationController?.setViewControllers(stack, animated: true)
        }
    }
}

// MARK: - Settings

final class SettingsVC: UIViewController {
    private let themePick = UISegmentedControl(items: BoardTheme.all.map { $0.name })

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        title = "Settings"

        let s = Settings.shared
        let sound = toggleRow("Sound", s.soundOn) { s.soundOn = $0 }
        let haptics = toggleRow("Haptics (buzz on moves)", s.hapticsOn) { s.hapticsOn = $0 }
        let coords = toggleRow("Board coordinates", s.coordsOn) { s.coordsOn = $0 }

        themePick.selectedSegmentIndex = s.themeIndex
        themePick.selectedSegmentTintColor = Palette.accent
        themePick.backgroundColor = Palette.panel
        themePick.addAction(UIAction { [weak self] _ in guard let self = self else { return }; Settings.shared.themeIndex = self.themePick.selectedSegmentIndex }, for: .valueChanged)

        let themeTitle = UILabel(); themeTitle.text = "Board theme"; themeTitle.font = .systemFont(ofSize: 13, weight: .semibold); themeTitle.textColor = Palette.subtext

        let note = UILabel()
        note.text = "On an iPhone 6s the standard haptics API does nothing, so moves buzz through the Taptic Engine directly."
        note.font = .systemFont(ofSize: 12); note.textColor = Palette.subtext; note.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [sound, haptics, coords, themeTitle, themePick, note])
        stack.axis = .vertical; stack.spacing = 16
        stack.setCustomSpacing(26, after: coords)
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
        ])
    }

    private func toggleRow(_ title: String, _ on: Bool, _ change: @escaping (Bool) -> Void) -> UIView {
        let row = UIView()
        let label = UILabel(); label.text = title; label.textColor = Palette.text; label.font = .systemFont(ofSize: 16)
        let sw = UISwitch(); sw.isOn = on; sw.onTintColor = Palette.accent
        sw.addAction(UIAction { _ in change(sw.isOn) }, for: .valueChanged)
        for v in [label, sw] { v.translatesAutoresizingMaskIntoConstraints = false; row.addSubview(v) }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            sw.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            sw.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            row.heightAnchor.constraint(equalToConstant: 36),
        ])
        return row
    }
}

// MARK: - Stats

final class StatsVC: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        title = "Stats"

        let stats = Store.stats()
        var lines: [String] = []
        lines.append("Pass & Play games: \(stats.passPlay)")
        lines.append("")
        lines.append("Vs the bot (your record)")
        for level in Engine.Level.allCases {
            let r = stats.bot[level.rawValue] ?? [0, 0, 0]
            lines.append("\(level.label):  \(r[0])W · \(r[1])L · \(r[2])D")
        }

        let label = UILabel()
        label.numberOfLines = 0
        label.font = .monospacedSystemFont(ofSize: 16, weight: .regular)
        label.textColor = Palette.text
        label.text = lines.joined(separator: "\n")
        view.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
        ])
    }
}
