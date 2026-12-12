// Puzzles: 3,800+ real positions from the Lichess puzzle database (CC0), bundled so they work offline,
// spread from 500 to 2600 and tagged by theme. Modes:
//   • Rated — puzzles near your puzzle rating, which moves up and down as you solve (Elo).
//   • Puzzle Streak — start easy, each one a bit harder; one mistake ends the run.
//   • Daily puzzle — the same puzzle for the whole day.
//   • Practice — spaced repetition of puzzles you missed and mistakes from your own games.
//   • By theme — forks, pins, smothered mates, rook endgames …
// A Lichess puzzle's first move is the opponent's: it is played for you, then you find the rest.

import UIKit

struct Puzzle {
    let id: String
    let fen: String
    let moves: [String]
    let rating: Int
    let themes: [String]
    var setupMove = true        // false for game mistakes (you move first)
    var title: String? = nil
}

enum PuzzleBank {
    private static var cached: [Puzzle]?
    static var all: [Puzzle] {
        lock.lock(); defer { lock.unlock() }
        if let c = cached { return c }
        var list: [Puzzle] = []
        if let path = Bundle.main.path(forResource: "puzzles", ofType: "tsv"),
           let text = try? String(contentsOfFile: path, encoding: .utf8) {
            list.reserveCapacity(4000)
            for line in text.split(separator: "\n") {
                let f = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard f.count >= 5, let r = Int(f[3]) else { continue }
                list.append(Puzzle(id: String(f[0]), fen: String(f[1]), moves: f[2].split(separator: " ").map(String.init),
                                   rating: r, themes: f[4].split(separator: " ").map(String.init)))
            }
        }
        cached = list
        return list
    }

    private static var themeCounts: [String: Int]?
    private static let lock = NSRecursiveLock()   // the bank may load on a background thread
    /// Thread-safe count, for callers off the main thread.
    static func countSafely(theme: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        return count(theme: theme)
    }

    static func count(theme: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        guard !theme.isEmpty else { return 0 }
        if themeCounts == nil {
            var c: [String: Int] = [:]
            for p in all { for t in p.themes { c[t, default: 0] += 1 } }
            themeCounts = c
        }
        return themeCounts?[theme] ?? 0
    }

    /// A fresh puzzle near `rating`, optionally of a theme, skipping ones you've solved.
    static func pick(near rating: Double, theme: String? = nil, avoid: Set<String>) -> Puzzle? {
        let pool = all.filter { (theme == nil || $0.themes.contains(theme!)) && !avoid.contains($0.id) }
        guard !pool.isEmpty else { return all.filter { theme == nil || $0.themes.contains(theme!) }.randomElement() }
        for spread in [100, 200, 350, 600, 3000] {
            let near = pool.filter { abs(Double($0.rating) - rating) <= Double(spread) }
            if !near.isEmpty { return near.randomElement() }
        }
        return pool.randomElement()
    }

    static func daily() -> Puzzle? {
        let pool = all.filter { $0.rating >= 1200 && $0.rating <= 1800 }
        guard !pool.isEmpty else { return all.first }
        let day = Int(Date().timeIntervalSince1970 / 86_400)
        return pool[(day &* 2654435761) % pool.count]
    }

    static let themeNames: [(String, String)] = [
        ("mateIn1", "Mate in 1"), ("mateIn2", "Mate in 2"), ("mateIn3", "Mate in 3"),
        ("fork", "Fork"), ("pin", "Pin"), ("skewer", "Skewer"), ("discoveredAttack", "Discovered attack"),
        ("doubleCheck", "Double check"), ("hangingPiece", "Hanging piece"), ("trappedPiece", "Trapped piece"),
        ("deflection", "Deflection"), ("attraction", "Attraction"), ("intermezzo", "In-between move"),
        ("interference", "Interference"), ("xRayAttack", "X-ray"), ("sacrifice", "Sacrifice"),
        ("backRankMate", "Back-rank mate"), ("smotheredMate", "Smothered mate"), ("anastasiaMate", "Anastasia's mate"),
        ("arabianMate", "Arabian mate"), ("bodenMate", "Boden's mate"), ("dovetailMate", "Dovetail mate"),
        ("hookMate", "Hook mate"), ("epauletteMate", "Epaulette mate"), ("killBoxMate", "Kill box mate"),
        ("vukovicMate", "Vuković mate"), ("doubleBishopMate", "Double bishop mate"),
        ("promotion", "Promotion"), ("opening", "Opening"), ("middlegame", "Middlegame"), ("endgame", "Endgame"),
        ("pawnEndgame", "Pawn endgame"), ("rookEndgame", "Rook endgame"), ("queenEndgame", "Queen endgame"),
    ]
}

// MARK: - The Puzzles tab

final class PuzzlesVC: ScrollPage {
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Puzzles"
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationItem.largeTitleDisplayMode = .always
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        build()
    }

    private func build() {
        clearRows()
        let st = Store.puzzles()
        add(TileRow([
            StatTile("\(Int(st.rating.rounded()))", "Puzzle rating", symbol: "chart.line.uptrend.xyaxis", tint: Palette.accent),
            StatTile("\(st.dayStreak)", "Day streak", symbol: "flame.fill", tint: Palette.orange),
            StatTile("\(st.bestStreak)", "Best run", symbol: "bolt.fill", tint: Palette.gold),
        ]), height: 88, gap: 4)

        let dailyDone = st.dailySolved == Store.today()
        let daily = RowCard(symbol: "calendar", title: "Daily puzzle", subtitle: dailyDone ? "Solved today ✓ — come back tomorrow" : "One new puzzle every day",
                            tint: Palette.blue) { [weak self] in self?.open(.daily) }
        add(daily, height: 76, gap: 16)
        add(RowCard(symbol: "target", title: "Rated puzzles", subtitle: "Matched to your rating of \(Int(st.rating.rounded()))", tint: Palette.accent) { [weak self] in
            self?.open(.rated) }, height: 76)
        add(RowCard(symbol: "bolt.fill", title: "Puzzle Streak", subtitle: "Easy to hard — one miss ends the run", tint: Palette.gold) { [weak self] in
            self?.open(.streak) }, height: 76)
        let due = Store.dueCards().count
        let total = st.cards.count
        let practice = RowCard(symbol: "brain.head.profile", title: "Practice your mistakes",
                               subtitle: total == 0 ? "Puzzles you miss and blunders from your games come back here" : "\(due) due now · \(total) in your queue",
                               tint: Palette.purple) { [weak self] in self?.open(.practice) }
        if due > 0 { practice.trailing.text = "\(due)"; practice.trailing.textColor = Palette.purple }
        add(practice, height: 76)

        add(sectionLabel("By theme"), height: 18, gap: 24)
        for (key, name) in PuzzleBank.themeNames {
            let n = PuzzleBank.count(theme: key)
            guard n > 0 else { continue }
            let row = RowCard(symbol: themeSymbol(key), title: name, subtitle: "", tint: Palette.subtext) { [weak self] in
                self?.open(.theme(key, name)) }
            row.trailing.text = "\(n)"
            add(row, height: 56, gap: 8)
        }
        view.setNeedsLayout()
    }

    private func themeSymbol(_ k: String) -> String {
        if k.hasPrefix("mate") || k.hasSuffix("Mate") { return "crown.fill" }
        if k.hasSuffix("Endgame") || k == "endgame" || k == "promotion" { return "flag.checkered" }
        if k == "opening" { return "book.fill" }
        return "bolt.fill"
    }

    private func open(_ m: PuzzleVC.Mode) { navigationController?.pushViewController(PuzzleVC(mode: m), animated: true) }
}

// MARK: - Solving a puzzle

final class PuzzleVC: UIViewController, BoardViewDelegate {

    enum Mode { case rated, streak, daily, practice, theme(String, String) }

    private let mode: Mode
    private var puzzle: Puzzle?
    private var card: ReviewCard?
    private var pos = Position()
    private var index = 0                 // next move in puzzle.moves
    private var failed = false
    private var solvedIt = false
    private var hintStep = 0
    private var streak = 0
    private var seen = Set<String>()

    private let header = UILabel()
    private let sub = UILabel()
    private let chip = UILabel()
    private let boardView = BoardView()
    private let bubble = CoachBubble()
    private let toolbar = UIStackView()

    init(mode: Mode) {
        self.mode = mode
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.largeTitleDisplayMode = .never
        switch mode {
        case .rated: navigationItem.title = "Rated puzzles"
        case .streak: navigationItem.title = "Puzzle Streak"
        case .daily: navigationItem.title = "Daily puzzle"
        case .practice: navigationItem.title = "Practice"
        case .theme(_, let name): navigationItem.title = name
        }
        header.font = .sf(20, .bold); header.textColor = Palette.text
        sub.font = .sf(14, .regular); sub.textColor = Palette.subtext
        chip.font = .sfNum(13, .bold); chip.textColor = Palette.text; chip.textAlignment = .center
        chip.backgroundColor = Palette.card2; chip.layer.cornerRadius = 13; chip.layer.masksToBounds = true
        boardView.delegate = self
        for v in [header, sub, chip, boardView, bubble, toolbar] as [UIView] { view.addSubview(v) }
        let items: [(String, String, () -> Void)] = [
            ("lightbulb", "Hint", { [weak self] in self?.hint() }),
            ("arrow.counterclockwise", "Retry", { [weak self] in self?.retry() }),
            ("eye", "Solution", { [weak self] in self?.showSolution() }),
            ("forward.fill", "Next", { [weak self] in self?.next() }),
        ]
        for (s, t, a) in items { toolbar.addArrangedSubview(ToolButton(s, t, action: a)) }
        toolbar.axis = .horizontal; toolbar.distribution = .fillEqually
        next()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width, top = view.safeAreaInsets.top
        let H = view.bounds.height - view.safeAreaInsets.bottom
        let toolH: CGFloat = 50
        let side = floor(min(W, H - top - 60 - toolH - 76) / 8) * 8
        header.frame = CGRect(x: 16, y: top + 6, width: W - 120, height: 26)
        sub.frame = CGRect(x: 16, y: top + 32, width: W - 120, height: 20)
        chip.frame = CGRect(x: W - 16 - 86, y: top + 14, width: 86, height: 26)
        boardView.frame = CGRect(x: (W - side) / 2, y: top + 60, width: side, height: side)
        toolbar.frame = CGRect(x: 0, y: H - toolH, width: W, height: toolH)
        bubble.frame = CGRect(x: 10, y: boardView.frame.maxY + 8, width: W - 20, height: toolbar.frame.minY - boardView.frame.maxY - 14)
    }

    // MARK: Loading

    private func next() {
        var st = Store.puzzles()
        card = nil
        var p: Puzzle?
        switch mode {
        case .rated: p = PuzzleBank.pick(near: st.rating, avoid: Set(st.solved).union(seen))
        case .streak: p = PuzzleBank.pick(near: Double(600 + streak * 70), avoid: seen)
        case .daily: p = PuzzleBank.daily()
        case .theme(let t, _): p = PuzzleBank.pick(near: st.rating, theme: t, avoid: Set(st.solved).union(seen))
        case .practice:
            if let c = Store.dueCards().first(where: { !seen.contains($0.id) }) {
                card = c
                p = Puzzle(id: c.id, fen: c.fen, moves: c.moves, rating: 0, themes: [], setupMove: c.isPuzzle, title: c.title)
            }
        }
        st = Store.puzzles()
        guard let puzzle = p else {
            header.text = "All caught up"
            sub.text = "Nothing due right now."
            chip.isHidden = true
            boardView.interactive = false
            bubble.show(text: "No practice positions are due. Miss a puzzle or review a game, and they'll show up here on a smart schedule.",
                        tone: .good, symbol: "checkmark.seal.fill")
            return
        }
        load(puzzle)
    }

    private func load(_ p: Puzzle) {
        puzzle = p
        seen.insert(p.id)
        failed = false; solvedIt = false; hintStep = 0
        pos = Position(fen: p.fen)
        index = 0
        let solver: Color = p.setupMove ? pos.side.other : pos.side
        boardView.whiteBottom = solver == .white
        boardView.clearAnnotations()
        boardView.interactive = false
        boardView.show(pos.board, lastMove: nil, check: nil, animated: false)
        header.text = "\(solver == .white ? "White" : "Black") to move"
        sub.text = p.title ?? (p.themes.contains("mateIn1") ? "Find the checkmate" : p.themes.contains(where: { $0.hasPrefix("mateIn") }) ? "Find the forced mate" : "Find the best move")
        updateChip()
        bubble.show(text: p.setupMove ? "Watch your opponent's move…" : "Your move.", tone: .neutral, symbol: "puzzlepiece.fill")
        if p.setupMove {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self = self, self.puzzle?.id == p.id else { return }
                self.autoPlay { self.yourTurn() }
            }
        } else { yourTurn() }
    }

    private func updateChip() {
        let st = Store.puzzles()
        chip.isHidden = false
        switch mode {
        case .streak: chip.text = "🔥 \(streak)"
        case .practice: chip.text = "\(Store.dueCards().count) due"
        default: chip.text = "★ \(Int(st.rating.rounded()))"
        }
    }

    private func yourTurn() {
        boardView.interactive = true
        bubble.show(text: "Your turn — \(sub.text ?? "find the best move").", tone: .neutral, symbol: "hand.point.up.left.fill")
    }

    /// Play the next move of the line (the opponent's) with a glide.
    private func autoPlay(then: (() -> Void)? = nil) {
        guard let p = puzzle, index < p.moves.count, let m = pos.move(uci: p.moves[index]) else { then?(); return }
        _ = pos.make(m)
        index += 1
        if pos.isCheck { Feedback.check.play() } else { Feedback.move.play() }
        boardView.show(pos.board, lastMove: (m.from, m.to), check: pos.isCheck ? pos.kingSquare[pos.side.rawValue] : nil, animated: true) { then?() }
    }

    // MARK: Board

    func boardCanSelect(_ square: Int) -> Bool { !solvedIt && pos.board[square]?.color == pos.side }
    func boardTargets(from square: Int) -> [Int] { pos.legalMoves().filter { $0.from == square }.map { $0.to } }

    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        guard let p = puzzle, index < p.moves.count else { return }
        let here = pos.copy()
        pickMove(in: here, from: from, to: to, over: boardView) { [weak self] m in
            guard let self = self else { return }
            guard let m = m else { self.boardView.show(here.board, lastMove: nil, check: nil, animated: false); return }
            self.puzzleMove(m)
        }
    }

    private func puzzleMove(_ move: Move) {
        guard let p = puzzle, index < p.moves.count else { return }
        let expected = p.moves[index]
        let probe = pos.copy(); _ = probe.make(move)
        let isLast = index == p.moves.count - 1
        boardView.clearAnnotations()
        if move.uci == expected || (isLast && probe.isCheckmate) {
            _ = pos.make(move)
            index += 1
            if pos.isCheck { Feedback.check.play() } else { Feedback.move.play() }
            boardView.show(pos.board, lastMove: (move.from, move.to), check: pos.isCheck ? pos.kingSquare[pos.side.rawValue] : nil, animated: true)
            boardView.setBadges([(move.to, "✓", Grade.best.color)])
            if index >= p.moves.count { success(); return }
            boardView.interactive = false
            bubble.show(text: "Correct! Keep going…", tone: .good, symbol: "checkmark.circle.fill")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self = self, self.puzzle?.id == p.id else { return }
                self.boardView.setBadges([])
                self.autoPlay { self.yourTurn() }
            }
        } else {
            Feedback.wrong.play()
            boardView.interactive = false
            boardView.show(probe.board, lastMove: (move.from, move.to), check: nil, animated: true)
            boardView.setBadges([(move.to, "✗", Grade.blunder.color)])
            fail()
            let san = pos.san(move)
            bubble.show(text: "\(san) isn't it. " + (isStreak ? "Streak over at \(streak)." : "Try again, or see the solution."),
                        tone: .bad, symbol: "xmark.circle.fill",
                        actions: isStreak ? [("New run", .primary, { [weak self] in self?.restartStreak() }), ("Solution", .secondary, { [weak self] in self?.showSolution() })]
                                          : [("Retry", .primary, { [weak self] in self?.retry() }), ("Solution", .secondary, { [weak self] in self?.showSolution() })])
        }
    }

    private var isStreak: Bool { if case .streak = mode { return true }; return false }

    private func success() {
        solvedIt = true
        boardView.interactive = false
        Feedback.correct.play()
        var st = Store.puzzles()
        var text = "Solved! "
        if let p = puzzle {
            if !st.solved.contains(p.id) { st.solved.append(p.id) }
            switch mode {
            case .rated, .theme:
                if !failed {
                    let d = eloDelta(rating: st.rating, puzzle: Double(p.rating), won: true, games: st.solved.count)
                    st.rating += d
                    text += "+\(Int(d.rounded())) · rating \(Int(st.rating.rounded()))"
                }
            case .streak:
                streak += 1
                st.bestStreak = max(st.bestStreak, streak)
                text += "Streak \(streak) 🔥"
            case .daily:
                st.dailySolved = Store.today()
                text += "See you tomorrow for the next one."
            case .practice:
                Store.savePuzzles(st)
                if let c = card { Store.gradeCard(c.id, correct: !failed) }
                st = Store.puzzles()
                text += failed ? "It'll come back tomorrow." : "Nice — you'll see it again in a while."
            }
            Store.touchStreak(&st)
        }
        Store.savePuzzles(st)
        updateChip()
        bubble.show(text: text, tone: .good, symbol: "checkmark.seal.fill",
                    actions: [("Next puzzle", .primary, { [weak self] in self?.next() })])
    }

    private func fail() {
        guard !failed, let p = puzzle else { return }
        failed = true
        var st = Store.puzzles()
        switch mode {
        case .rated, .theme:
            let d = eloDelta(rating: st.rating, puzzle: Double(p.rating), won: false, games: st.solved.count)
            st.rating = max(400, st.rating + d)
            if !st.failed.contains(p.id) { st.failed.append(p.id) }
            Store.savePuzzles(st)
            // Missed puzzles come back on a spaced-repetition schedule.
            Store.addCard(ReviewCard(id: p.id, fen: p.fen, moves: p.moves, title: "A puzzle you missed", due: Date().addingTimeInterval(86_400),
                                     interval: 1, isPuzzle: true))
        case .practice:
            if let c = card { Store.gradeCard(c.id, correct: false) }
        default: break
        }
        updateChip()
    }

    private func eloDelta(rating: Double, puzzle: Double, won: Bool, games: Int) -> Double {
        let k: Double = games < 20 ? 40 : 20
        let expected = 1 / (1 + pow(10, (puzzle - rating) / 400))
        return k * ((won ? 1 : 0) - expected)
    }

    // MARK: Toolbar

    private func hint() {
        guard let p = puzzle, !solvedIt, index < p.moves.count, let m = pos.move(uci: p.moves[index]) else { return }
        hintStep += 1
        if hintStep == 1 {
            boardView.setMarks([m.from: Palette.gold.withAlphaComponent(0.55)])
            bubble.show(text: "Hint: it starts with the piece on \(squareName(m.from)).", tone: .neutral, symbol: "lightbulb.fill")
        } else {
            boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.green)])
            bubble.show(text: "Play \(pos.san(m)).", tone: .neutral, symbol: "lightbulb.fill")
            fail()
        }
    }

    private func retry() {
        guard let p = puzzle else { return }
        let wasFailed = failed
        load(p)
        failed = wasFailed
    }

    private func restartStreak() {
        streak = 0
        seen.removeAll()
        next()
    }

    private func showSolution() {
        guard let p = puzzle, !solvedIt else { return }
        fail()
        boardView.interactive = false
        boardView.clearAnnotations()
        // Rewind to where you were to move, then play the rest of the line.
        pos = Position(fen: p.fen)
        let start = p.setupMove ? 1 : 0
        for u in p.moves.prefix(start) { if let m = pos.move(uci: u) { _ = pos.make(m) } }
        index = start
        boardView.show(pos.board, lastMove: nil, check: nil, animated: true)
        bubble.show(text: "Here's the solution…", tone: .neutral, symbol: "eye.fill")
        func stepThrough() {
            guard index < p.moves.count else {
                solvedIt = true
                bubble.show(text: "That's the line. Want another?", tone: .neutral, symbol: "eye.fill",
                            actions: [("Next puzzle", .primary, { [weak self] in self?.next() })])
                if isStreak { restartStreakLabel() }
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self = self, self.puzzle?.id == p.id else { return }
                self.autoPlay { stepThrough() }
            }
        }
        stepThrough()
    }

    private func restartStreakLabel() { streak = 0; updateChip() }
}
