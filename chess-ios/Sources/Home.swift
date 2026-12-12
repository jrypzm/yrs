// The Play tab (home), the bot setup, the Me tab (stats, recent games) and Settings.

import UIKit

// MARK: - Play (home)

final class PlayVC: ScrollPage {

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "yrs. chess"
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationItem.largeTitleDisplayMode = .always
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        build()
    }

    private func build() {
        clearRows()
        // Hero: your game in progress, or today's puzzle.
        if let saved = Store.load() {
            let (g, wb) = Game.restore(saved)
            var who = "Pass & play"
            if let l = g.botLevel { who = "vs \(l.botName) · \(l.label)" }
            if g.timeControl.isTimed { who += " · \(g.timeControl.label)" }
            let turn = g.humanToMove ? (g.botLevel == nil ? "\(g.sideToMove == .white ? "White" : "Black") to move" : "Your move") : "Bot to move"
            let last = g.history.last.map { ($0.move.from, $0.move.to) }
            let img = BoardRenderer.image(board: g.position.board, size: 150, whiteBottom: wb, lastMove: last, cornerRadius: 10)
            let hero = HeroCard(image: img, kicker: "CONTINUE", title: who, lines: ["Move \(g.moveCount / 2 + 1)", turn],
                                button: "Resume", tint: Palette.accent) { [weak self] in
                self?.open(GameVC(game: g, whiteBottom: wb, coach: saved.coach ?? Settings.shared.coachOn, clockLeft: saved.clock))
            }
            add(hero, height: 182, gap: 4)
        } else if let p = PuzzleBank.daily() {
            let pos = Position(fen: p.fen)
            var last: (Int, Int)?
            if let m = pos.move(uci: p.moves.first ?? "") { _ = pos.make(m); last = (m.from, m.to) }
            let solved = Store.puzzles().dailySolved == Store.today()
            let img = BoardRenderer.image(board: pos.board, size: 150, whiteBottom: pos.side == .white, lastMove: last, cornerRadius: 10)
            let hero = HeroCard(image: img, kicker: "DAILY PUZZLE", title: solved ? "Solved today ✓" : "\(pos.side == .white ? "White" : "Black") to play",
                                lines: ["Rated \(p.rating)", solved ? "New one tomorrow" : "Can you find it?"],
                                button: solved ? "Again" : "Solve", tint: Palette.blue) { [weak self] in
                self?.open(PuzzleVC(mode: .daily))
            }
            add(hero, height: 182, gap: 4)
        }

        add(RowCard(symbol: "cpu", title: "Play the Bot", subtitle: "Four bots, from beginner to full strength", tint: Palette.accent) { [weak self] in
            self?.open(BotSetupVC()) }, height: 76, gap: 16)
        add(RowCard(symbol: "person.2.fill", title: "Play a Friend", subtitle: "Pass and play on one phone", tint: Palette.blue) { [weak self] in
            self?.open(BotSetupVC(passPlay: true)) }, height: 76)
        add(RowCard(symbol: "scope", title: "Analysis Board", subtitle: "Paste a PGN or FEN, or explore freely", tint: Palette.teal) { [weak self] in
            self?.openAnalysis() }, height: 76)
        let done = Store.lessonsDone()
        if let next = Lessons.all.first(where: { !done.contains($0.id) }) {
            add(RowCard(symbol: "graduationcap.fill", title: "Next lesson", subtitle: next.title, tint: Palette.gold) { [weak self] in
                self?.open(LessonVC(lesson: next)) }, height: 76)
        }
        if Store.hasSavedGame {
            add(RowCard(symbol: "calendar", title: "Daily puzzle", subtitle: "A new puzzle every day", tint: Palette.purple) { [weak self] in
                self?.open(PuzzleVC(mode: .daily)) }, height: 76)
        }

        let games = Store.games().prefix(3)
        if !games.isEmpty {
            add(sectionLabel("Recent games"), height: 18, gap: 24)
            for g in games { add(GameRow(g) { [weak self] in self?.open(GameRow.review(g)) }, height: 64, gap: 8) }
        }
        view.setNeedsLayout()
    }

    /// Analysis board: load a PGN (reviewed like your own games) or a FEN (explore with a live eval).
    /// The clipboard is read only when you tap Paste.
    private func openAnalysis() {
        let a = UIAlertController(title: "Analysis Board", message: "Copy a game (PGN) or a position (FEN), then tap Paste.", preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "Paste PGN or FEN", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let text = UIPasteboard.general.string ?? ""
            if PGN.looksLikeFEN(text) {
                self.open(ReviewVC(startFEN: text.trimmingCharacters(in: .whitespacesAndNewlines), moves: [], humanWhite: nil, explore: true))
            } else if let g = PGN.parse(text), !g.moves.isEmpty || g.startFEN != Position.startFEN {
                if let bad = g.stoppedAt { Toast.show("Loaded \(g.moves.count) moves — stopped at “\(bad)”", symbol: "exclamationmark.triangle", in: self.view) }
                self.open(ReviewVC(startFEN: g.startFEN, moves: g.moves, humanWhite: nil, result: g.result ?? "*",
                                   names: (g.white ?? "White", g.black ?? "Black"), chess960: g.chess960))
            } else {
                Toast.show("No PGN or FEN on the clipboard", symbol: "doc.on.clipboard", tint: Palette.danger, in: self.view)
            }
        })
        a.addAction(UIAlertAction(title: "Start position", style: .default) { [weak self] _ in
            self?.open(ReviewVC(startFEN: Position.startFEN, moves: [], humanWhite: nil, explore: true))
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.popoverPresentationController?.sourceView = view
        present(a, animated: true)
    }

    private func open(_ vc: UIViewController) { navigationController?.pushViewController(vc, animated: true) }
}

final class HeroCard: PressControl {
    private let iv = UIImageView()
    private let kickerL = UILabel(), titleL = UILabel(), linesL = UILabel()
    private let pill: Pill
    private let action: () -> Void

    init(image: UIImage, kicker: String, title: String, lines: [String], button: String, tint: UIColor, action: @escaping () -> Void) {
        self.action = action
        pill = Pill(button, symbol: "play.fill", style: .primary)
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(22)
        layer.borderWidth = .hairline; layer.borderColor = Palette.stroke.cgColor
        iv.image = image
        kickerL.text = kicker; kickerL.font = .sf(12, .bold); kickerL.textColor = tint
        titleL.text = title; titleL.font = .sf(20, .bold); titleL.textColor = Palette.text; titleL.numberOfLines = 2
        titleL.adjustsFontSizeToFitWidth = true; titleL.minimumScaleFactor = 0.8
        linesL.text = lines.joined(separator: "\n"); linesL.numberOfLines = 3; linesL.font = .sf(15, .regular); linesL.textColor = Palette.subtext
        pill.apply(.tinted(tint))
        pill.setAction(action)
        for v in [iv, kickerL, titleL, linesL] as [UIView] { v.isUserInteractionEnabled = false; addSubview(v) }
        addSubview(pill)
        addTarget(self, action: #selector(fire), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func fire() { action() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        iv.frame = CGRect(x: 16, y: (h - 150) / 2, width: 150, height: 150)
        let x: CGFloat = 182, w = bounds.width - x - 14
        kickerL.frame = CGRect(x: x, y: 20, width: w, height: 16)
        let th = min(50, titleL.sizeThatFits(CGSize(width: w, height: 60)).height)
        titleL.frame = CGRect(x: x, y: 40, width: w, height: th)
        linesL.frame = CGRect(x: x, y: titleL.frame.maxY + 4, width: w, height: 40)
        pill.frame = CGRect(x: x, y: h - 20 - 40, width: w, height: 40)
    }
}

final class GameRow: PressControl {
    private let action: () -> Void
    init(_ g: GameRecord, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(16)
        let won: Bool? = {
            if g.result == "1/2-1/2" { return nil }
            if g.mode == "pass" { return g.result == "1-0" }
            return (g.result == "1-0") == g.humanWhite
        }()
        let (sym, tint): (String, UIColor) = won == nil ? ("equal.circle.fill", Palette.subtext) : (won! ? ("crown.fill", Palette.gold) : ("flag.fill", Palette.danger))
        let icon = UIImageView(image: .sym(sym, 17, .bold)); icon.tintColor = tint; icon.contentMode = .center
        icon.frame = CGRect(x: 12, y: 14, width: 36, height: 36)
        icon.backgroundColor = tint.withAlphaComponent(0.15); icon.layer.cornerRadius = 10
        let t = UILabel(); t.font = .sf(15, .semibold); t.textColor = Palette.text
        let level = Engine.Level(rawValue: g.level ?? "")
        t.text = g.mode == "pass" ? "Pass & play · \(g.result)" : "vs \(level?.botName ?? "Bot") · \(won == nil ? "Draw" : won! ? "Win" : "Loss")"
        let s = UILabel(); s.font = .sf(13, .regular); s.textColor = Palette.subtext
        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
        s.text = "\(g.moves.count / 2 + g.moves.count % 2) moves · \(df.string(from: g.date))"
        let r = UILabel(); r.text = "Review"; r.font = .sf(15, .semibold); r.textColor = Palette.accent; r.textAlignment = .right
        for v in [icon, t, s, r] as [UIView] { v.isUserInteractionEnabled = false; addSubview(v) }
        self.t = t; self.s = s; self.r = r
        addTarget(self, action: #selector(fire), for: .touchUpInside)
    }
    private var t: UILabel!, s: UILabel!, r: UILabel!
    required init?(coder: NSCoder) { fatalError() }
    @objc private func fire() { action() }
    override func layoutSubviews() {
        super.layoutSubviews()
        t.frame = CGRect(x: 60, y: 12, width: bounds.width - 140, height: 20)
        s.frame = CGRect(x: 60, y: 33, width: bounds.width - 140, height: 18)
        r.frame = CGRect(x: bounds.width - 84, y: 0, width: 70, height: bounds.height)
    }

    static func review(_ g: GameRecord) -> ReviewVC {
        let p = Position(fen: g.fen ?? Position.startFEN, chess960: g.chess960 ?? false)
        var moves: [Move] = []
        for u in g.moves { guard let m = p.move(uci: u) else { break }; moves.append(m); _ = p.make(m) }
        let bot = Engine.Level(rawValue: g.level ?? "")?.botName ?? "Bot"
        let names: (String, String) = g.mode == "pass" ? ("White", "Black") : (g.humanWhite ? ("You", bot) : (bot, "You"))
        return ReviewVC(startFEN: g.fen ?? Position.startFEN, moves: moves, humanWhite: g.mode == "pass" ? nil : g.humanWhite,
                        result: g.result, names: names, chess960: g.chess960 ?? false)
    }
}

// MARK: - Bot setup

final class BotSetupVC: ScrollPage {
    private let passPlay: Bool
    private var level: Engine.Level = Engine.Level(rawValue: UserDefaults.standard.string(forKey: "lastLevel") ?? "") ?? .medium
    private var colorChoice = UserDefaults.standard.integer(forKey: "lastColor")      // 0 white, 1 random, 2 black
    private var coach = Settings.shared.coachOn
    private var tcIndex: Int
    private var chess960 = UserDefaults.standard.bool(forKey: "last960")
    private var botCards: [BotCard] = []
    private var colorButtons: [PressControl] = []

    init(passPlay: Bool = false) {
        self.passPlay = passPlay
        let saved = UserDefaults.standard.integer(forKey: passPlay ? "lastTCPass" : "lastTC")
        self.tcIndex = max(0, min(TimeControl.all.count - 1, saved))
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true          // a setup step: the tab bar would cover the time controls
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = passPlay ? "Play a Friend" : "Play the Bot"
        navigationItem.largeTitleDisplayMode = .never

        if !passPlay {
            add(sectionLabel("Choose your opponent"), height: 18, gap: 8)
            for l in Engine.Level.allCases {
                let c = BotCard(l)
                c.addAction(UIAction { [weak self] _ in self?.level = l; self?.refresh() }, for: .touchUpInside)
                botCards.append(c)
                add(c, height: 70, gap: 8)
            }

            add(sectionLabel("You play"), height: 18, gap: 22)
            let row = UIView()
            let choices: [(String, Piece?)] = [("White", Piece(color: .white, kind: .king)), ("Random", nil), ("Black", Piece(color: .black, kind: .king))]
            for (i, (title, piece)) in choices.enumerated() {
                let b = PressControl()
                b.backgroundColor = Palette.card
                b.roundCorners(14)
                let iv = UIImageView()
                iv.contentMode = .scaleAspectFit
                if let p = piece { iv.image = Pieces.image(for: p, cell: 34) } else { iv.image = .sym("shuffle", 20, .bold); iv.tintColor = Palette.text; iv.contentMode = .center }
                let l = UILabel(); l.text = title; l.font = .sf(13, .semibold); l.textColor = Palette.text; l.textAlignment = .center
                iv.tag = 1; l.tag = 2
                b.addSubview(iv); b.addSubview(l)
                iv.isUserInteractionEnabled = false; l.isUserInteractionEnabled = false
                b.addAction(UIAction { [weak self] _ in self?.colorChoice = i; self?.refresh() }, for: .touchUpInside)
                row.addSubview(b)
                colorButtons.append(b)
            }
            add(EqualRow(row), height: 78, gap: 8)
        }

        add(sectionLabel("Time control"), height: 18, gap: passPlay ? 8 : 22)
        let grid = ChipGrid(titles: TimeControl.all.map { $0.label }, subtitles: TimeControl.all.map { $0.kind },
                            selected: tcIndex, columns: 4) { [weak self] i in self?.tcIndex = i }
        add(grid, height: grid.height(forColumns: 4), gap: 8)

        add(sectionLabel("Variant"), height: 18, gap: 22)
        add(ToggleRow(title: "Chess960", subtitle: "Shuffled back rank — no opening theory", symbol: "shuffle", tint: Palette.purple,
                      isOn: chess960) { [weak self] on in self?.chess960 = on }, height: 74, gap: 8)

        if !passPlay {
            add(sectionLabel("Coach"), height: 18, gap: 22)
            let coachRow = ToggleRow(title: "Coach mode", subtitle: "Grades your moves, warns about blunders, gives hints", symbol: "graduationcap.fill",
                                     tint: Palette.gold, isOn: coach) { [weak self] on in self?.coach = on }
            add(coachRow, height: 74, gap: 8)
        }

        let play = Pill("Play", symbol: "play.fill", style: .primary) { [weak self] in self?.start() }
        play.label.font = .sf(17, .bold)
        add(play, height: 54, gap: 22)
        refresh()
    }

    private func refresh() {
        for c in botCards { c.selectedState = c.level == level }
        for (i, b) in colorButtons.enumerated() {
            b.layer.borderWidth = i == colorChoice ? 2 : 0
            b.layer.borderColor = Palette.accent.cgColor
        }
    }

    private func start() {
        let tc = TimeControl.all[tcIndex]
        UserDefaults.standard.set(chess960, forKey: "last960")
        let fen = chess960 ? Chess960.randomFEN() : Position.startFEN
        let vc: GameVC
        if passPlay {
            UserDefaults.standard.set(tcIndex, forKey: "lastTCPass")
            let g = Game(mode: .passPlay, fen: fen, chess960: chess960); g.timeControl = tc
            vc = GameVC(game: g, whiteBottom: true, coach: false)
        } else {
            UserDefaults.standard.set(level.rawValue, forKey: "lastLevel")
            UserDefaults.standard.set(colorChoice, forKey: "lastColor")
            UserDefaults.standard.set(tcIndex, forKey: "lastTC")
            let white = colorChoice == 0 ? true : colorChoice == 2 ? false : Bool.random()
            let g = Game(mode: .bot(level: level, humanWhite: white), fen: fen, chess960: chess960); g.timeControl = tc
            vc = GameVC(game: g, whiteBottom: white, coach: coach)
        }
        Store.save(nil)
        if var stack = navigationController?.viewControllers { stack.removeLast(); stack.append(vc); navigationController?.setViewControllers(stack, animated: true) }
    }
}

/// Lays out its container's subviews as equal columns.
final class EqualRow: UIView {
    private let inner: UIView
    init(_ inner: UIView) { self.inner = inner; super.init(frame: .zero); addSubview(inner) }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        inner.frame = bounds
        let subs = inner.subviews, gap: CGFloat = 10
        let w = (bounds.width - gap * CGFloat(subs.count - 1)) / CGFloat(max(1, subs.count))
        for (i, s) in subs.enumerated() {
            s.frame = CGRect(x: CGFloat(i) * (w + gap), y: 0, width: w, height: bounds.height)
            s.viewWithTag(1)?.frame = CGRect(x: 0, y: 10, width: w, height: 36)
            s.viewWithTag(2)?.frame = CGRect(x: 0, y: 50, width: w, height: 18)
        }
    }
}

final class BotCard: PressControl {
    let level: Engine.Level
    private let check = UIImageView(image: .sym("checkmark.circle.fill", 20, .bold))
    var selectedState = false {
        didSet {
            check.isHidden = !selectedState
            layer.borderWidth = selectedState ? 2 : 0
            layer.borderColor = level.tint.cgColor
        }
    }
    init(_ l: Engine.Level) {
        level = l
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(18)
        let chip = UIView(); chip.backgroundColor = l.tint.withAlphaComponent(0.18); chip.roundCorners(12)
        chip.frame = CGRect(x: 14, y: 13, width: 44, height: 44)
        let icon = UIImageView(image: .sym(l.symbol, 19, .bold)); icon.tintColor = l.tint; icon.contentMode = .center; icon.frame = chip.bounds
        chip.addSubview(icon)
        let t = UILabel(); t.text = l.botName; t.font = .sf(17, .bold); t.textColor = Palette.text
        t.frame = CGRect(x: 70, y: 14, width: 200, height: 22)
        // Bot ladder: a gold crown once you've beaten this bot (wins / games shown).
        let record = Store.stats().bot[l.rawValue] ?? [0, 0, 0]
        let crown = UIImageView(image: .sym("crown.fill", 13, .bold))
        crown.tintColor = Palette.gold
        crown.isHidden = record[0] == 0
        crown.frame = CGRect(x: 70 + ceil(t.intrinsicContentSize.width) + 6, y: 17, width: 18, height: 16)
        let s = UILabel(); s.font = .sf(13, .regular); s.textColor = Palette.subtext
        let games = record.reduce(0, +)
        s.text = games > 0 ? "\(l.blurb) · \(record[0])–\(record[1])–\(record[2])" : l.blurb
        s.frame = CGRect(x: 70, y: 36, width: 240, height: 18)
        check.tintColor = l.tint
        for v in [chip, t, crown, s, check] as [UIView] { v.isUserInteractionEnabled = false; addSubview(v) }
        selectedState = false
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); check.frame = CGRect(x: bounds.width - 40, y: (bounds.height - 24) / 2, width: 24, height: 24) }
}

// MARK: - Me (stats, recent games)

final class MeVC: ScrollPage {
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Me"
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: .sym("gearshape", 17), style: .plain, target: self, action: #selector(settings))
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); build() }

    @objc private func settings() { navigationController?.pushViewController(SettingsVC(), animated: true) }

    private func build() {
        clearRows()
        let s = Store.stats(), p = Store.puzzles()
        var w = 0, l = 0, d = 0
        for (_, row) in s.bot { w += row[0]; l += row[1]; d += row[2] }
        let total = w + l + d
        let rate = total > 0 ? "\(Int((Double(w) / Double(total) * 100).rounded()))%" : "–"
        add(TileRow([
            StatTile("\(total + s.passPlay)", "Games", symbol: "checkerboard.rectangle", tint: Palette.accent),
            StatTile(rate, "Win rate", symbol: "crown.fill", tint: Palette.gold),
            StatTile("\(Int(p.rating.rounded()))", "Puzzles", symbol: "puzzlepiece.fill", tint: Palette.blue),
        ]), height: 88, gap: 4)
        add(TileRow([
            StatTile("\(Store.lessonsDone().count)/\(Lessons.all.count)", "Lessons", symbol: "graduationcap.fill", tint: Palette.purple),
            StatTile("\(p.dayStreak)", "Day streak", symbol: "flame.fill", tint: Palette.orange),
            StatTile("\(p.solved.count)", "Solved", symbol: "checkmark.seal.fill", tint: Palette.teal),
        ]), height: 88, gap: 10)

        let crowns = Engine.Level.allCases.filter { (s.bot[$0.rawValue]?[0] ?? 0) > 0 }.count
        add(sectionLabel("Bot ladder · \(crowns) of 4 crowns"), height: 18, gap: 24)
        for lv in Engine.Level.allCases {
            let r = s.bot[lv.rawValue] ?? [0, 0, 0]
            let row = RowCard(symbol: lv.symbol, title: lv.botName, subtitle: "\(r[0]) won · \(r[1]) lost · \(r[2]) drawn", tint: lv.tint)
            row.chevron.isHidden = true
            let nextUp = Engine.Level.allCases.first { (s.bot[$0.rawValue]?[0] ?? 0) == 0 }
            if r[0] > 0 { row.trailing.text = "👑"; row.trailing.textColor = Palette.gold }
            else if lv == nextUp { row.trailing.text = "Next"; row.trailing.textColor = Palette.subtext }
            row.isUserInteractionEnabled = false
            add(row, height: 64, gap: 8)
        }
        let games = Store.games()
        if !games.isEmpty {
            add(sectionLabel("Recent games"), height: 18, gap: 24)
            for g in games.prefix(10) { add(GameRow(g) { [weak self] in self?.navigationController?.pushViewController(GameRow.review(g), animated: true) }, height: 64, gap: 8) }
        }
        add(RowCard(symbol: "gearshape.fill", title: "Settings", subtitle: "Appearance, board, bot speed, coach", tint: Palette.subtext) { [weak self] in
            self?.settings() }, height: 70, gap: 24)
        view.setNeedsLayout()
    }
}

// MARK: - Settings

final class SettingsVC: ScrollPage {
    private weak var coachRow: UIView?

    /// Scroll so the coach picker sits near the top (used by the `coach` screenshot demo).
    func revealCoach() {
        view.layoutIfNeeded()
        guard let r = coachRow else { return }
        let maxY = max(0, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: 0, y: min(maxY, r.frame.minY - 120) - scroll.adjustedContentInset.top), animated: false)
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Settings"
        navigationItem.largeTitleDisplayMode = .never
        let s = Settings.shared

        add(sectionLabel("Appearance"), height: 18, gap: 8)
        add(ToggleRow(title: "AMOLED black", subtitle: "Pure black background", symbol: "moon.fill", tint: Palette.purple, isOn: s.amoled) { on in
            s.amoled = on
            (UIApplication.shared.delegate as? AppDelegate)?.rebuild(tab: 3, pushSettings: true)
        }, height: 70)
        add(ThemePicker(), height: 112, gap: 8)
        add(ToggleRow(title: "Coordinates", subtitle: "a–h and 1–8 on the board edge", symbol: "textformat.abc", tint: Palette.blue, isOn: s.coordsOn) { s.coordsOn = $0 }, height: 70)
        add(ToggleRow(title: "Legal-move dots", subtitle: "Show where a piece can go", symbol: "circle.grid.3x3.fill", tint: Palette.teal, isOn: s.legalDots) { s.legalDots = $0 }, height: 70)

        add(sectionLabel("Gameplay"), height: 18, gap: 24)
        add(SegRow(title: "Bot speed", symbol: "hourglass", tint: Palette.gold, options: ["Relaxed", "Normal", "Fast"], selected: s.botSpeed) { s.botSpeed = $0 }, height: 96)
        add(SegRow(title: "Piece glide", symbol: "wind", tint: Palette.blue, options: ["Calm", "Normal", "Snappy"], selected: s.animSpeed) { s.animSpeed = $0 }, height: 96)
        add(ToggleRow(title: "Coach on by default", subtitle: "Blunder warnings, move grades, hints", symbol: "graduationcap.fill", tint: Palette.gold, isOn: s.coachOn) { s.coachOn = $0 }, height: 70)
        let coachRow = SegRow(title: "Your coach", symbol: "person.wave.2.fill", tint: Palette.gold,
                   options: CoachVoice.ids.map { CoachVoice.character($0).name },
                   selected: CoachVoice.ids.firstIndex(of: CoachVoice.current) ?? 1) { CoachVoice.current = CoachVoice.ids[$0] }
        self.coachRow = coachRow
        add(coachRow, height: 96)

        add(ToggleRow(title: "Talking bots", subtitle: "Bots say a short line now and then", symbol: "bubble.left.fill", tint: Palette.blue, isOn: s.talkingBots) { s.talkingBots = $0 }, height: 70)
        add(ToggleRow(title: "Coach voice", subtitle: "Read the coach's comments aloud", symbol: "waveform", tint: Palette.purple, isOn: s.coachVoice) { on in
            s.coachVoice = on
            if !on { CoachSpeech.stop() }
        }, height: 70)

        add(sectionLabel("Feedback"), height: 18, gap: 24)
        add(ToggleRow(title: "Sounds", subtitle: "Soft clicks on moves", symbol: "speaker.wave.2.fill", tint: Palette.accent, isOn: s.soundOn) { s.soundOn = $0 }, height: 70)
        add(ToggleRow(title: "Haptics", subtitle: "Taptic taps (works on iPhone 6s)", symbol: "iphone.radiowaves.left.and.right", tint: Palette.accent, isOn: s.hapticsOn) { s.hapticsOn = $0 }, height: 70)

        add(sectionLabel("About"), height: 18, gap: 24)
        let about = UILabel()
        about.numberOfLines = 0
        about.font = .sf(13, .regular)
        about.textColor = Palette.subtext
        about.text = "yrs. chess — offline, no ads, no accounts, no network.\nPieces: Cburnett set by Colin M. L. Burnett (BSD).\nEngine: Stockfish 11 by the Stockfish developers (GPLv3) for Hard, Extreme, the coach and reviews. Easy and Medium play on the app's own engine.\nPuzzles & opening names: Lichess open database (CC0).\nCoaches Hype, Sage and Grandpa, their lines, the bots' lines, the opening repertoire and the sounds are original to yrs. chess.\nMove grades follow chess.com's expected-points model; accuracy and winning chances use Lichess's public formulas."
        let aboutH = ceil(about.sizeThatFits(CGSize(width: UIScreen.main.bounds.width - 32, height: 1000)).height) + 4
        add(about, height: max(140, aboutH), gap: 8)
    }
}

final class ToggleRow: UIView {
    private let sw = UISwitch()
    private let onChange: (Bool) -> Void
    init(title: String, subtitle: String, symbol: String, tint: UIColor, isOn: Bool, onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(16)
        let chip = UIView(); chip.backgroundColor = tint.withAlphaComponent(0.16); chip.roundCorners(10)
        let icon = UIImageView(image: .sym(symbol, 15, .bold)); icon.tintColor = tint; icon.contentMode = .center
        chip.addSubview(icon)
        let t = UILabel(); t.text = title; t.font = .sf(16, .semibold); t.textColor = Palette.text
        let s = UILabel(); s.text = subtitle; s.font = .sf(13, .regular); s.textColor = Palette.subtext; s.numberOfLines = 2
        sw.isOn = isOn
        sw.onTintColor = Palette.accent
        sw.addTarget(self, action: #selector(changed), for: .valueChanged)
        for v in [chip, t, s, sw] as [UIView] { addSubview(v) }
        self.chip = chip; self.icon = icon; self.t = t; self.s = s
    }
    private var chip: UIView!, icon: UIImageView!, t: UILabel!, s: UILabel!
    required init?(coder: NSCoder) { fatalError() }
    @objc private func changed() { onChange(sw.isOn) }
    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        chip.frame = CGRect(x: 14, y: (h - 36) / 2, width: 36, height: 36); icon.frame = chip.bounds
        let w = bounds.width - 62 - 70
        t.frame = CGRect(x: 62, y: h / 2 - 20, width: w, height: 20)
        s.frame = CGRect(x: 62, y: h / 2 + 1, width: w, height: 32)
        s.sizeToFit(); s.frame.size.width = min(s.frame.width, w)
        sw.frame.origin = CGPoint(x: bounds.width - sw.bounds.width - 14, y: (h - sw.bounds.height) / 2)
    }
}

final class SegRow: UIView {
    private let seg: UISegmentedControl
    private let onChange: (Int) -> Void
    init(title: String, symbol: String, tint: UIColor, options: [String], selected: Int, onChange: @escaping (Int) -> Void) {
        seg = UISegmentedControl(items: options)
        self.onChange = onChange
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(16)
        let icon = UIImageView(image: .sym(symbol, 15, .bold)); icon.tintColor = tint; icon.contentMode = .center
        icon.frame = CGRect(x: 14, y: 12, width: 24, height: 24)
        let t = UILabel(); t.text = title; t.font = .sf(16, .semibold); t.textColor = Palette.text
        t.frame = CGRect(x: 46, y: 12, width: 220, height: 24)
        seg.selectedSegmentIndex = selected
        seg.selectedSegmentTintColor = Palette.accent
        seg.backgroundColor = Palette.card2
        seg.setTitleTextAttributes([.font: UIFont.sf(13, .semibold), .foregroundColor: Palette.subtext], for: .normal)
        seg.setTitleTextAttributes([.font: UIFont.sf(13, .semibold), .foregroundColor: UIColor.white], for: .selected)
        seg.addTarget(self, action: #selector(changed), for: .valueChanged)
        for v in [icon, t, seg] as [UIView] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func changed() { onChange(seg.selectedSegmentIndex) }
    override func layoutSubviews() { super.layoutSubviews(); seg.frame = CGRect(x: 14, y: 46, width: bounds.width - 28, height: 36) }
}

final class ThemePicker: UIView {
    private var buttons: [PressControl] = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Palette.card
        roundCorners(16)
        let start = Position()
        for (i, t) in BoardTheme.all.enumerated() {
            let b = PressControl()
            let iv = UIImageView(image: BoardRenderer.image(board: start.board, size: 56, theme: t, cornerRadius: 8))
            iv.isUserInteractionEnabled = false
            iv.tag = 1
            let l = UILabel(); l.text = t.name; l.font = .sf(12, .semibold); l.textColor = Palette.subtext; l.textAlignment = .center
            l.tag = 2
            b.addSubview(iv); b.addSubview(l)
            b.addAction(UIAction { [weak self] _ in
                Settings.shared.themeIndex = i
                self?.refresh()
            }, for: .touchUpInside)
            addSubview(b); buttons.append(b)
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func refresh() {
        for (i, b) in buttons.enumerated() {
            let iv = b.viewWithTag(1)
            iv?.layer.borderWidth = i == Settings.shared.themeIndex ? 2.5 : 0
            iv?.layer.borderColor = Palette.accent.cgColor
            iv?.layer.cornerRadius = 8
            (b.viewWithTag(2) as? UILabel)?.textColor = i == Settings.shared.themeIndex ? Palette.text : Palette.subtext
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let n = CGFloat(buttons.count)
        let w = (bounds.width - 16) / n
        for (i, b) in buttons.enumerated() {
            b.frame = CGRect(x: 8 + CGFloat(i) * w, y: 10, width: w, height: bounds.height - 20)
            let t = min(56, floor(w - 6))           // seven themes still fit on a 320-pt screen
            b.viewWithTag(1)?.frame = CGRect(x: (w - t) / 2, y: 6 + (56 - t) / 2, width: t, height: t)
            b.viewWithTag(2)?.frame = CGRect(x: 0, y: 68, width: w, height: 16)
            (b.viewWithTag(2) as? UILabel)?.adjustsFontSizeToFitWidth = true
        }
    }
}
