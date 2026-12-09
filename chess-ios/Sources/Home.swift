// The front of the app: a board hero for brand, then tap-target cards to start a game, resume one, or
// set up the bot. Plus Settings and Stats. Designed to feel calm and premium on a small screen.

import UIKit

// MARK: - A tappable option card (icon chip · title · subtitle · chevron)

final class MenuCard: UIControl {
    private let chip = UIView()
    private let icon = UIImageView()
    private let titleL = UILabel()
    private let subL = UILabel()
    private let chevron = UIImageView()

    init(icon name: String, title: String, subtitle: String, tint: UIColor = Palette.accent) {
        super.init(frame: .zero)
        backgroundColor = Palette.card
        layer.cornerRadius = 18
        layer.cornerCurve = .continuous

        chip.backgroundColor = tint.withAlphaComponent(0.16)
        chip.layer.cornerRadius = 13
        chip.layer.cornerCurve = .continuous
        chip.isUserInteractionEnabled = false
        icon.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold))
        icon.tintColor = tint
        icon.contentMode = .center

        titleL.text = title; titleL.font = .rounded(18, .semibold); titleL.textColor = Palette.text
        subL.text = subtitle; subL.font = .rounded(13, .regular); subL.textColor = Palette.subtext

        chevron.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .bold))
        chevron.tintColor = Palette.subtext.withAlphaComponent(0.6)
        chevron.contentMode = .center

        for v in [chip, titleL, subL, chevron] { addSubview(v); v.isUserInteractionEnabled = false }
        chip.addSubview(icon)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 74) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height, s: CGFloat = 46
        chip.frame = CGRect(x: 16, y: (h - s) / 2, width: s, height: s)
        icon.frame = chip.bounds
        chevron.frame = CGRect(x: bounds.width - 30, y: (h - 20) / 2, width: 14, height: 20)
        let tx = chip.frame.maxX + 14
        let tw = max(0, chevron.frame.minX - 8 - tx)
        titleL.frame = CGRect(x: tx, y: h / 2 - 21, width: tw, height: 22)
        subL.frame = CGRect(x: tx, y: h / 2 + 1, width: tw, height: 18)
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.12) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
                self.alpha = self.isHighlighted ? 0.85 : 1
            }
        }
    }
}

// MARK: - Home

final class HomeVC: UIViewController {

    private let hero = BoardView()
    private let heroShadow = UIView()
    private let stack = UIStackView()
    private var resumeCard: MenuCard?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "gearshape"), style: .plain, target: self, action: #selector(openSettings))
        navigationItem.leftBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "chart.bar"), style: .plain, target: self, action: #selector(openStats))

        // Hero board (decorative, non-interactive). The board itself stays corner-clipped; a container
        // behind it casts the shadow, and a wrap keeps it centred and square inside the fill-aligned stack.
        hero.isUserInteractionEnabled = false
        hero.showCoords = false
        hero.whiteBottom = true
        hero.theme = Settings.shared.theme

        heroShadow.layer.shadowColor = UIColor.black.cgColor
        heroShadow.layer.shadowOpacity = 0.4
        heroShadow.layer.shadowRadius = 16
        heroShadow.layer.shadowOffset = CGSize(width: 0, height: 10)
        heroShadow.addSubview(hero)
        hero.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hero.topAnchor.constraint(equalTo: heroShadow.topAnchor),
            hero.bottomAnchor.constraint(equalTo: heroShadow.bottomAnchor),
            hero.leadingAnchor.constraint(equalTo: heroShadow.leadingAnchor),
            hero.trailingAnchor.constraint(equalTo: heroShadow.trailingAnchor),
        ])

        let heroWrap = UIView()
        heroWrap.addSubview(heroShadow)
        heroShadow.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            heroShadow.topAnchor.constraint(equalTo: heroWrap.topAnchor),
            heroShadow.bottomAnchor.constraint(equalTo: heroWrap.bottomAnchor),
            heroShadow.centerXAnchor.constraint(equalTo: heroWrap.centerXAnchor),
            heroShadow.widthAnchor.constraint(equalToConstant: 224),
            heroShadow.heightAnchor.constraint(equalToConstant: 224),
        ])

        let title = UILabel()
        title.text = "yrs. chess"
        title.font = .rounded(33, .bold)
        title.textColor = Palette.text
        title.textAlignment = .center

        let subtitle = UILabel()
        subtitle.text = "offline · no ads · no accounts"
        subtitle.font = .rounded(14, .medium)
        subtitle.textColor = Palette.subtext
        subtitle.textAlignment = .center

        let header = UIStackView(arrangedSubviews: [title, subtitle])
        header.axis = .vertical; header.spacing = 3

        let bot = MenuCard(icon: "cpu", title: "Play the Bot", subtitle: "Easy · Medium · Hard · Extreme")
        bot.addTarget(self, action: #selector(playBot), for: .touchUpInside)
        let friend = MenuCard(icon: "person.2.fill", title: "Play a Friend", subtitle: "Pass and play on one phone", tint: UIColor(red: 0.42, green: 0.63, blue: 0.86, alpha: 1))
        friend.addTarget(self, action: #selector(passPlay), for: .touchUpInside)

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        stack.addArrangedSubview(heroWrap)
        stack.setCustomSpacing(26, after: heroWrap)
        stack.addArrangedSubview(header)
        stack.setCustomSpacing(30, after: header)
        stack.addArrangedSubview(bot)
        stack.addArrangedSubview(friend)

        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -26),
        ])

        hero.update(board: Position().board, lastMove: nil, check: nil, animating: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        hero.theme = Settings.shared.theme
        hero.update(board: Position().board, lastMove: nil, check: nil, animating: nil)
        refreshResume()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if heroShadow.bounds.width > 0 {
            heroShadow.layer.shadowPath = UIBezierPath(roundedRect: heroShadow.bounds, cornerRadius: 8).cgPath
        }
    }

    private func refreshResume() {
        resumeCard?.removeFromSuperview()
        resumeCard = nil
        guard Store.hasSavedGame else { return }
        let card = MenuCard(icon: "arrow.uturn.left.circle.fill", title: "Resume game", subtitle: "Pick up where you left off",
                            tint: UIColor(red: 0.85, green: 0.70, blue: 0.35, alpha: 1))
        card.addTarget(self, action: #selector(resume), for: .touchUpInside)
        stack.addArrangedSubview(card)
        resumeCard = card
    }

    // MARK: Actions

    @objc private func passPlay() { push(GameVC(game: Game(mode: .passPlay), whiteBottom: true)) }
    @objc private func playBot() { push(BotSetupVC()) }
    @objc private func resume() {
        guard let saved = Store.load() else { refreshResume(); return }
        let (game, whiteBottom) = Game.restore(saved)
        push(GameVC(game: game, whiteBottom: whiteBottom))
    }
    @objc private func openSettings() { push(SettingsVC()) }
    @objc private func openStats() { push(StatsVC()) }

    private func push(_ vc: UIViewController) { navigationController?.pushViewController(vc, animated: true) }
}

// MARK: - Bot setup

final class BotSetupVC: UIViewController {

    private let difficulty = UISegmentedControl(items: Engine.Level.allCases.map { $0.label })
    private let colorPick = UISegmentedControl(items: ["White", "Black", "Random"])
    private let blurb = UILabel()

    private let blurbs: [Engine.Level: String] = [
        .easy: "Plays fast and a little loose — a relaxed game, or good for learning.",
        .medium: "A steady club-ish opponent that punishes the big mistakes.",
        .hard: "Looks several moves ahead and rarely blunders.",
        .extreme: "Searches as deep as your phone allows. Bring your best.",
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        title = "Play the Bot"

        difficulty.selectedSegmentIndex = 1
        colorPick.selectedSegmentIndex = 0
        for s in [difficulty, colorPick] {
            s.selectedSegmentTintColor = Palette.accent
            s.backgroundColor = Palette.card
            s.setTitleTextAttributes([.foregroundColor: Palette.subtext, .font: UIFont.rounded(13, .semibold)], for: .normal)
            s.setTitleTextAttributes([.foregroundColor: UIColor.black, .font: UIFont.rounded(13, .bold)], for: .selected)
        }
        difficulty.addAction(UIAction { [weak self] _ in self?.updateBlurb() }, for: .valueChanged)

        blurb.font = .rounded(14, .regular)
        blurb.textColor = Palette.subtext
        blurb.numberOfLines = 0
        updateBlurb()

        var startCfg = UIButton.Configuration.filled()
        startCfg.title = "Start game"
        startCfg.baseBackgroundColor = Palette.accent
        startCfg.baseForegroundColor = .black
        startCfg.cornerStyle = .large
        startCfg.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 18, bottom: 15, trailing: 18)
        startCfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { var o = $0; o.font = .rounded(18, .bold); return o }
        let start = UIButton(configuration: startCfg)
        start.addAction(UIAction { [weak self] _ in self?.start() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            sectionLabel("DIFFICULTY"), difficulty, blurb,
            sectionLabel("YOU PLAY"), colorPick, start,
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(28, after: blurb)
        stack.setCustomSpacing(30, after: colorPick)
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
        ])
        for c in [difficulty, colorPick] { c.heightAnchor.constraint(equalToConstant: 42).isActive = true }
    }

    private func sectionLabel(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t
        l.font = .rounded(12, .bold); l.textColor = Palette.subtext
        return l
    }

    private func updateBlurb() {
        blurb.text = blurbs[Engine.Level.allCases[difficulty.selectedSegmentIndex]]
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
        if var s = navigationController?.viewControllers { s.removeLast(); s.append(vc); navigationController?.setViewControllers(s, animated: true) }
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
        let sound = toggleRow("Sound effects", s.soundOn) { s.soundOn = $0 }
        let haptics = toggleRow("Haptics (buzz on moves)", s.hapticsOn) { s.hapticsOn = $0 }
        let coords = toggleRow("Board coordinates", s.coordsOn) { s.coordsOn = $0 }

        themePick.selectedSegmentIndex = s.themeIndex
        themePick.selectedSegmentTintColor = Palette.accent
        themePick.backgroundColor = Palette.card
        themePick.setTitleTextAttributes([.foregroundColor: Palette.subtext, .font: UIFont.rounded(13, .semibold)], for: .normal)
        themePick.setTitleTextAttributes([.foregroundColor: UIColor.black, .font: UIFont.rounded(13, .bold)], for: .selected)
        themePick.addAction(UIAction { [weak self] _ in guard let self = self else { return }; Settings.shared.themeIndex = self.themePick.selectedSegmentIndex }, for: .valueChanged)

        let note = UILabel()
        note.text = "On an iPhone 6s the normal haptics API does nothing, so moves buzz through the Taptic Engine directly."
        note.font = .rounded(12, .regular); note.textColor = Palette.subtext; note.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [sound, haptics, coords, sectionLabel("BOARD THEME"), themePick, note])
        stack.axis = .vertical; stack.spacing = 14
        stack.setCustomSpacing(28, after: coords)
        view.addSubview(stack)
        themePick.heightAnchor.constraint(equalToConstant: 42).isActive = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
        ])
    }

    private func sectionLabel(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.font = .rounded(12, .bold); l.textColor = Palette.subtext
        return l
    }

    private func toggleRow(_ title: String, _ on: Bool, _ change: @escaping (Bool) -> Void) -> UIView {
        let row = UIView()
        row.backgroundColor = Palette.card
        row.layer.cornerRadius = 14
        row.layer.cornerCurve = .continuous
        let label = UILabel(); label.text = title; label.textColor = Palette.text; label.font = .rounded(16, .medium)
        let sw = UISwitch(); sw.isOn = on; sw.onTintColor = Palette.accent
        sw.addAction(UIAction { _ in change(sw.isOn) }, for: .valueChanged)
        for v in [label, sw] { v.translatesAutoresizingMaskIntoConstraints = false; row.addSubview(v) }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            sw.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -14),
            sw.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            row.heightAnchor.constraint(equalToConstant: 54),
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
        let stack = UIStackView()
        stack.axis = .vertical; stack.spacing = 10

        stack.addArrangedSubview(statCard(title: "Pass & Play", line: "\(stats.passPlay) game\(stats.passPlay == 1 ? "" : "s") played"))
        for level in Engine.Level.allCases {
            let r = stats.bot[level.rawValue] ?? [0, 0, 0]
            stack.addArrangedSubview(statCard(title: "vs \(level.label) bot", line: "\(r[0]) won · \(r[1]) lost · \(r[2]) drawn"))
        }

        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
        ])
    }

    private func statCard(title: String, line: String) -> UIView {
        let card = UIView()
        card.backgroundColor = Palette.card
        card.layer.cornerRadius = 14
        card.layer.cornerCurve = .continuous
        let t = UILabel(); t.text = title; t.font = .rounded(16, .semibold); t.textColor = Palette.text
        let l = UILabel(); l.text = line; l.font = .rounded(14, .regular); l.textColor = Palette.subtext
        let s = UIStackView(arrangedSubviews: [t, l]); s.axis = .vertical; s.spacing = 2
        card.addSubview(s)
        s.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            s.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            s.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            s.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            s.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -13),
        ])
        return card
    }
}
