// Training: the opening trainer (a small repertoire drilled on a spaced-repetition schedule) and two
// board-vision drills — name-the-square coordinates, and "find every check / capture" in a position.
//
// Repertoire lines live in Data/repertoire.tsv (name, side, UCI moves). Every line was checked move by
// move with python-chess and ends in a position named in Data/openings.tsv. Schedules are kept in
// UserDefaults (a few bytes per line). All timers are the one-shot GameClock; nothing ticks when idle.

import UIKit

// MARK: - Repertoire + spaced repetition

enum Repertoire {
    struct Line { let name: String; let side: Color; let moves: [String] }
    struct Sched: Codable { var due: Date; var interval: Double; var reps: Int }

    private static var cached: [Line]?
    static var all: [Line] {
        if let c = cached { return c }
        var out: [Line] = []
        if let path = Bundle.main.path(forResource: "repertoire", ofType: "tsv"),
           let text = try? String(contentsOfFile: path, encoding: .utf8) {
            for row in text.split(separator: "\n") {
                let f = row.split(separator: "\t").map(String.init)
                guard f.count >= 3 else { continue }
                out.append(Line(name: f[0], side: f[1] == "b" ? .black : .white, moves: f[2].split(separator: " ").map(String.init)))
            }
        }
        cached = out
        return out
    }

    private static let key = "repertoire.srs.v1"
    static func schedules() -> [String: Sched] {
        guard let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode([String: Sched].self, from: d) else { return [:] }
        return s
    }
    static func sched(_ name: String) -> Sched? { schedules()[name] }

    /// Lines due now: never practised, or past their review date. Never-practised lines come last.
    static func due() -> [Line] {
        let s = schedules(), now = Date()
        let practised = all.filter { s[$0.name].map { $0.due <= now } ?? false }.sorted { s[$0.name]!.due < s[$1.name]!.due }
        return practised + all.filter { s[$0.name] == nil }
    }

    /// SM-2-lite: a clean run multiplies the interval (1 → 3 → 7.5 → …days); a slip resets it to 1 day.
    static func grade(_ name: String, clean: Bool) {
        var s = schedules()
        var e = s[name] ?? Sched(due: Date(), interval: 0, reps: 0)
        e.interval = clean ? (e.interval < 1 ? 1 : e.interval < 3 ? 3 : e.interval * 2.5) : 1
        e.reps += 1
        e.due = Date().addingTimeInterval(e.interval * 86_400)
        s[name] = e
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: key) }
    }
}

final class OpeningsVC: ScrollPage {
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Opening Trainer"
        navigationItem.largeTitleDisplayMode = .never
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); build() }

    private func build() {
        clearRows()
        let due = Repertoire.due()
        let s = Repertoire.schedules()
        let dueNow = due.filter { s[$0.name] != nil }.count
        add(RowCard(symbol: "repeat", title: "Drill due lines", subtitle: dueNow > 0 ? "\(dueNow) due now" : "Nothing due — learn a new line below",
                    tint: Palette.accent) { [weak self] in
            guard let first = Repertoire.due().first else { return }
            self?.navigationController?.pushViewController(OpeningDrillVC(line: first, queue: true), animated: true)
        }, height: 76, gap: 4)
        for side in [Color.white, .black] {
            add(sectionLabel(side == .white ? "Repertoire as White" : "Repertoire as Black"), height: 18, gap: 22)
            for line in Repertoire.all where line.side == side {
                let sub: String
                if let e = s[line.name] {
                    let days = Int(ceil(e.due.timeIntervalSinceNow / 86_400))
                    sub = days <= 0 ? "Due now · practised \(e.reps)×" : "Next review in \(days) day\(days == 1 ? "" : "s")"
                } else { sub = "New · \(line.moves.count / 2) moves" }
                let row = RowCard(symbol: "book.fill", title: line.name, subtitle: sub, tint: side == .white ? Palette.text : Palette.subtext) { [weak self] in
                    self?.navigationController?.pushViewController(OpeningDrillVC(line: line, queue: false), animated: true)
                }
                add(row, height: 64, gap: 8)
            }
        }
        view.setNeedsLayout()
    }
}

/// Play your side of a line from memory; the trainer plays the other side. A wrong move shows the book move.
final class OpeningDrillVC: UIViewController, BoardViewDelegate {
    private let line: Repertoire.Line
    private let queue: Bool
    private var pos = Position()
    private var index = 0
    private var slips = 0
    private var learning: Bool            // first time: show each move before you play it
    private let boardView = BoardView()
    private let bubble = CoachBubble()
    private let header = UILabel()
    private var gen = 0

    init(line: Repertoire.Line, queue: Bool) {
        self.line = line; self.queue = queue
        self.learning = Repertoire.sched(line.name) == nil
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = line.name
        navigationItem.largeTitleDisplayMode = .never
        header.font = .sf(15, .semibold); header.textColor = Palette.subtext
        boardView.delegate = self
        boardView.whiteBottom = line.side == .white
        for v in [header, boardView, bubble] as [UIView] { view.addSubview(v) }
        restart()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width, top = view.safeAreaInsets.top, H = view.bounds.height - view.safeAreaInsets.bottom
        let side = floor(min(W, H - top - 40 - 120) / 8) * 8
        header.frame = CGRect(x: 16, y: top + 8, width: W - 32, height: 22)
        boardView.frame = CGRect(x: (W - side) / 2, y: top + 36, width: side, height: side)
        bubble.frame = CGRect(x: 10, y: boardView.frame.maxY + 10, width: W - 20, height: H - boardView.frame.maxY - 20)
    }

    private func restart() {
        gen += 1
        pos = Position(); index = 0; slips = 0
        boardView.show(pos.board, lastMove: nil, check: nil, animated: false)
        boardView.clearAnnotations()
        step()
    }

    private func myTurn(_ i: Int) -> Bool { (i % 2 == 0) == (line.side == .white) }

    private func step() {
        header.text = "Move \(index / 2 + 1) · \(learning ? "learning" : "from memory")"
        guard index < line.moves.count else { finished(); return }
        if myTurn(index) {
            boardView.interactive = true
            if learning, let m = pos.move(uci: line.moves[index]) {
                boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.green)])
                bubble.show(text: "Play \(pos.san(m)).", tone: .neutral, symbol: "book.fill")
            } else {
                bubble.show(text: "Your move — what does the book say?", tone: .neutral, symbol: "brain.head.profile")
            }
        } else {
            boardView.interactive = false
            let g = gen
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self = self, g == self.gen, let m = self.pos.move(uci: self.line.moves[self.index]) else { return }
                self.play(m)
            }
        }
    }

    private func play(_ m: Move) {
        _ = pos.make(m); index += 1
        Feedback.move.play()
        boardView.clearAnnotations()
        boardView.show(pos.board, lastMove: (m.from, m.to), check: pos.isCheck ? pos.kingSquare[pos.side.rawValue] : nil, animated: true) { [weak self] in
            self?.step()
        }
    }

    private func finished() {
        boardView.interactive = false
        let clean = slips == 0 && !learning
        if !learning || slips == 0 { Repertoire.grade(line.name, clean: clean || learning) }
        Feedback.correct.play()
        let next = queue ? Repertoire.due().first(where: { $0.name != line.name && Repertoire.sched($0.name).map { $0.due <= Date() } ?? false }) : nil
        var actions: [(String, Pill.Style, () -> Void)] = [("Again", .secondary, { [weak self] in self?.learning = false; self?.restart() })]
        if let n = next {
            actions.insert(("Next line", .primary, { [weak self] in
                guard let self = self else { return }
                var stack = self.navigationController?.viewControllers ?? []
                stack.removeLast(); stack.append(OpeningDrillVC(line: n, queue: true))
                self.navigationController?.setViewControllers(stack, animated: true)
            }), at: 0)
        }
        let text = learning ? "That's the line. Next time you'll play it from memory."
                            : slips == 0 ? "Perfect — no slips. It'll come back in a few days." : "Done with \(slips) slip\(slips == 1 ? "" : "s"). It'll come back tomorrow."
        bubble.show(text: text, tone: .good, symbol: "checkmark.seal.fill", actions: actions)
    }

    func boardCanSelect(_ square: Int) -> Bool { index < line.moves.count && myTurn(index) && pos.board[square]?.color == pos.side }
    func boardTargets(from square: Int) -> [Int] { pos.legalMoves().filter { $0.from == square }.map { $0.to } }
    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        let here = pos.copy()
        pickMove(in: here, from: from, to: to, over: boardView) { [weak self] m in
            guard let self = self else { return }
            guard let m = m else { self.boardView.show(here.board, lastMove: nil, check: nil, animated: false); return }
            if m.uci == self.line.moves[self.index] { self.play(m); return }
            self.slips += 1
            Feedback.wrong.play()
            self.boardView.show(here.board, lastMove: nil, check: nil, animated: true)
            if let book = here.move(uci: self.line.moves[self.index]) {
                self.boardView.setArrows([Arrow(from: book.from, to: book.to, color: Arrow.green)])
                self.bubble.show(text: "\(here.san(m)) is playable, but this repertoire goes \(here.san(book)). Play it to continue.", tone: .warn, symbol: "book.fill")
            }
        }
    }
}

// MARK: - Coordinates

/// 30 seconds: a square name appears, tap it. Board orientation alternates between runs.
final class CoordinatesVC: UIViewController, BoardViewDelegate {
    private let boardView = BoardView()
    private let target = UILabel()
    private let info = UILabel()
    private lazy var startPill = Pill("Start", symbol: "play.fill", style: .primary) { [weak self] in self?.begin() }
    private var clock: GameClock?
    private var goal = 0
    private var score = 0
    private var misses = 0
    private var running = false
    private var whiteSide = true

    init() { super.init(nibName: nil, bundle: nil); hidesBottomBarWhenPushed = true }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = "Coordinates"
        navigationItem.largeTitleDisplayMode = .never
        target.font = .sfNum(44, .bold); target.textColor = Palette.text; target.textAlignment = .center
        info.font = .sfNum(15, .medium); info.textColor = Palette.subtext; info.textAlignment = .center; info.numberOfLines = 2
        boardView.delegate = self
        boardView.showCoords = false
        boardView.show(Array(repeating: nil, count: 64), lastMove: nil, check: nil, animated: false)
        for v in [target, info, boardView, startPill] as [UIView] { view.addSubview(v) }
        target.text = "—"
        info.text = "Tap the square that's named. 30 seconds.\nBest: \(UserDefaults.standard.integer(forKey: "coordBest"))"
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width, top = view.safeAreaInsets.top, H = view.bounds.height - view.safeAreaInsets.bottom
        let side = floor(min(W, H - top - 190) / 8) * 8
        target.frame = CGRect(x: 0, y: top + 8, width: W, height: 52)
        info.frame = CGRect(x: 16, y: top + 60, width: W - 32, height: 40)
        boardView.frame = CGRect(x: (W - side) / 2, y: top + 106, width: side, height: side)
        startPill.frame = CGRect(x: 32, y: min(H - 64, boardView.frame.maxY + 16), width: W - 64, height: 50)
    }

    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); clock?.stop() }

    private func begin() {
        score = 0; misses = 0; running = true
        whiteSide.toggle()
        boardView.whiteBottom = whiteSide
        boardView.show(Array(repeating: nil, count: 64), lastMove: nil, check: nil, animated: false)
        startPill.isHidden = true
        let c = GameClock(control: TimeControl(base: 30, inc: 0))
        c.onTick = { [weak self] in self?.updateInfo() }
        c.onFlag = { [weak self] _ in self?.end() }
        clock = c
        c.start(.white)
        nextTarget()
    }

    private func nextTarget() {
        var g = Int.random(in: 0..<64)
        while g == goal { g = Int.random(in: 0..<64) }
        goal = g
        target.text = squareName(g)
        updateInfo()
    }

    private func updateInfo() {
        guard running else { return }
        info.text = "\(GameClock.format(clock?.time(.white) ?? 0)) · \(score) right · \(misses) wrong\nPlaying as \(whiteSide ? "White" : "Black")"
    }

    private func end() {
        running = false
        let best = UserDefaults.standard.integer(forKey: "coordBest")
        if score > best { UserDefaults.standard.set(score, forKey: "coordBest") }
        target.text = "\(score)"
        info.text = score > best ? "New best! 🏆" : "Best: \(max(best, score)) · \(misses) wrong"
        boardView.setMarks([:])
        startPill.isHidden = false
        Feedback.end.play()
    }

    func boardCanSelect(_ square: Int) -> Bool {
        guard running else { return false }
        if square == goal {
            score += 1
            Feedback.correct.play()
            boardView.setMarks([square: Palette.accent.withAlphaComponent(0.55)])
        } else {
            misses += 1
            Feedback.wrong.play()
            boardView.setMarks([square: Palette.danger.withAlphaComponent(0.55), goal: Palette.accent.withAlphaComponent(0.35)])
        }
        nextTarget()
        return false
    }
    func boardTargets(from square: Int) -> [Int] { [] }
    func boardMove(from: Int, to: Int, wasDrag: Bool) {}
}

// MARK: - Find all checks / captures

/// A position from the puzzle bank: find every check (or every capture) for the side to move by making the
/// move on the board. Nothing is played; found moves stay as green arrows. "Done" shows what you missed.
final class VisionDrillVC: UIViewController, BoardViewDelegate {
    enum Kind { case checks, captures }
    private let kind: Kind
    private var pos = Position()
    private var answers: [Move] = []
    private var found: [Move] = []
    private var wrong = 0
    private var done = false
    private let boardView = BoardView()
    private let bubble = CoachBubble()
    private let header = UILabel()
    private var seen = Set<String>()

    init(kind: Kind) { self.kind = kind; super.init(nibName: nil, bundle: nil); hidesBottomBarWhenPushed = true }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = kind == .checks ? "Find All Checks" : "Find All Captures"
        navigationItem.largeTitleDisplayMode = .never
        header.font = .sf(15, .semibold); header.textColor = Palette.subtext
        boardView.delegate = self
        for v in [header, boardView, bubble] as [UIView] { view.addSubview(v) }
        nextPosition()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width, top = view.safeAreaInsets.top, H = view.bounds.height - view.safeAreaInsets.bottom
        let side = floor(min(W, H - top - 40 - 120) / 8) * 8
        header.frame = CGRect(x: 16, y: top + 8, width: W - 32, height: 22)
        boardView.frame = CGRect(x: (W - side) / 2, y: top + 36, width: side, height: side)
        bubble.frame = CGRect(x: 10, y: boardView.frame.maxY + 10, width: W - 20, height: H - boardView.frame.maxY - 20)
    }

    private func isAnswer(_ m: Move, in p: Position) -> Bool {
        switch kind {
        case .captures: return p.board[m.to] != nil || m.flag == .enPassant
        case .checks: let q = p.copy(); _ = q.make(m); return q.isCheck
        }
    }

    private func nextPosition() {
        // A middlegame-ish puzzle position with 2–8 answers (after its setup move).
        for _ in 0..<40 {
            guard let pz = PuzzleBank.pick(near: Double.random(in: 1000...1800), avoid: seen) else { break }
            seen.insert(pz.id)
            let p = Position(fen: pz.fen)
            if pz.setupMove, let m = p.move(uci: pz.moves.first ?? "") { _ = p.make(m) }
            let a = p.legalMoves().filter { isAnswer($0, in: p) }
            if a.count >= 2 && a.count <= 8 { pos = p; answers = a; break }
        }
        found = []; wrong = 0; done = false
        boardView.whiteBottom = pos.side == .white
        boardView.clearAnnotations()
        boardView.interactive = true
        boardView.show(pos.board, lastMove: nil, check: pos.isCheck ? pos.kingSquare[pos.side.rawValue] : nil, animated: false)
        update()
    }

    private func update() {
        let what = kind == .checks ? "check" : "capture"
        header.text = "\(pos.side == .white ? "White" : "Black") to move · \(found.count) of \(answers.count) \(what)s found"
        if found.count == answers.count { finish(); return }
        bubble.show(text: "Make every \(what) for \(pos.side == .white ? "White" : "Black") on the board — nothing is really played. There are \(answers.count).",
                    tone: .neutral, symbol: "eye.fill", actions: [("Done", .secondary, { [weak self] in self?.finish() })])
    }

    private func finish() {
        guard !done else { return }
        done = true
        boardView.interactive = false
        let missed = answers.filter { a in !found.contains(a) }
        var arrows = found.map { Arrow(from: $0.from, to: $0.to, color: Arrow.green) }
        arrows += missed.map { Arrow(from: $0.from, to: $0.to, color: Arrow.red) }
        boardView.setArrows(arrows)
        let text = missed.isEmpty ? "All \(answers.count) found\(wrong > 0 ? " (\(wrong) wrong tries)" : "")! 👀"
                                  : "Missed \(missed.count): " + missed.map { pos.san($0) }.joined(separator: ", ") + "."
        if missed.isEmpty { Feedback.correct.play() } else { Feedback.wrong.play() }
        bubble.show(text: text, tone: missed.isEmpty ? .good : .warn, symbol: "eye.fill",
                    actions: [("Next position", .primary, { [weak self] in self?.nextPosition() })])
    }

    func boardCanSelect(_ square: Int) -> Bool { !done && pos.board[square]?.color == pos.side }
    func boardTargets(from square: Int) -> [Int] { pos.legalMoves().filter { $0.from == square }.map { $0.to } }
    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        boardView.show(pos.board, lastMove: nil, check: pos.isCheck ? pos.kingSquare[pos.side.rawValue] : nil, animated: false)
        // Promotions: any promotion piece counts, so no picker is needed here.
        guard let m = pos.legalMoves().first(where: { $0.from == from && $0.to == to }) else { return }
        if let a = answers.first(where: { $0.from == m.from && $0.to == m.to && isAnswer($0, in: pos) && !found.contains($0) }) {
            found.append(a)
            // A promotion square counts once for all four pieces.
            for extra in answers where extra.from == a.from && extra.to == a.to && extra != a { found.append(extra) }
            Feedback.correct.play()
        } else if found.contains(where: { $0.from == m.from && $0.to == m.to }) {
            // already found
        } else {
            wrong += 1
            Feedback.wrong.play()
        }
        boardView.setArrows(found.map { Arrow(from: $0.from, to: $0.to, color: Arrow.green) })
        update()
    }
}
