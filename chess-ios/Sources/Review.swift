// Game Review: the engine goes through your game move by move, grades every move (Brilliant → Blunder),
// works out each side's accuracy, draws the evaluation graph, and lets you step through with the coach's
// comment and the better move as a green arrow. At any mistake you can "Retry" — find the better move
// yourself — and every mistake you made is added to your practice queue (Puzzles ▸ Practice) so it comes
// back on a spaced-repetition schedule. You can also export the whole game as an animated GIF.

import UIKit
import ImageIO
import UniformTypeIdentifiers

final class ReviewVC: UIViewController, BoardViewDelegate {

    private let startFEN: String
    private let moves: [Move]
    private let humanWhite: Bool?           // nil = pass & play (both sides are "you")
    private var positions: [Position] = []
    private var analyses: [Engine.Analysis?] = []
    private var grades: [Grade] = []
    private var accuracy: [Double] = [0, 0]
    private var done = false
    private var cancelled = false

    private let graph = EvalGraph()
    private let boardView = BoardView()
    private let comment = CoachBubble()
    private let controls = UIStackView()
    private let progress = UIProgressView(progressViewStyle: .bar)
    private let progressLabel = UILabel()
    private var ply = 0
    private var retrying = false
    private var playTimer: Timer?
    private let strip = MoveStrip()
    private var depth = Engine.Depth.quick
    private var deep = false
    private var keyMoments: [Int] = []             // plies (1-based: the position after the move)
    private var phaseAccuracy: [[Double?]] = [[nil, nil, nil], [nil, nil, nil]]   // [side][opening, middlegame, endgame]
    private var result: String
    private let names: (String, String)?
    // Explore: play any moves from the shown position, with a live evaluation.
    private var exploring = false
    private var explore: [Position] = []
    private var exploreMoves: [Move] = []
    private var exploreGen = 0
    private let startInExplore: Bool
    private let chess960: Bool
    /// Demo/screenshot helper: jump to the first key moment once analysis finishes.
    var jumpToKeyWhenDone = false

    init(startFEN: String, moves: [Move], humanWhite: Bool?, result: String = "*", names: (String, String)? = nil, explore: Bool = false,
         chess960: Bool = false) {
        self.chess960 = chess960
        self.startFEN = startFEN
        self.moves = moves
        self.humanWhite = humanWhite
        self.result = result
        self.names = names
        self.startInExplore = explore || moves.isEmpty
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = startInExplore ? "Analysis Board" : "Game Review"
        navigationItem.largeTitleDisplayMode = .never
        rebuildMenu()
        // Every position of the game.
        let p = Position(fen: startFEN, chess960: chess960)
        positions = [p.copy()]
        for m in moves { _ = p.make(m); positions.append(p.copy()) }
        analyses = Array(repeating: nil, count: positions.count)

        boardView.interactive = false
        boardView.delegate = self
        boardView.whiteBottom = humanWhite ?? true
        graph.onScrub = { [weak self] i in self?.go(to: i, animated: false) }
        for v in [graph, boardView, strip, comment, controls, progress, progressLabel] as [UIView] { view.addSubview(v) }
        strip.onSelect = { [weak self] i in self?.go(to: i) }
        strip.set(sans: sanList(), current: 0)
        progress.progressTintColor = Palette.accent
        progress.trackTintColor = Palette.card2
        progressLabel.font = .sf(12, .medium); progressLabel.textColor = Palette.subtext; progressLabel.textAlignment = .center

        let items: [(String, () -> Void)] = [
            ("backward.end.fill", { [weak self] in self?.go(to: 0) }),
            ("chevron.left", { [weak self] in self?.go(to: (self?.ply ?? 1) - 1) }),
            ("play.fill", { [weak self] in self?.togglePlay() }),
            ("chevron.right", { [weak self] in self?.go(to: (self?.ply ?? 0) + 1) }),
            ("forward.end.fill", { [weak self] in self?.go(to: self?.moves.count ?? 0) }),
        ]
        for (s, a) in items {
            let b = ToolButton(s, "", action: a)
            controls.addArrangedSubview(b)
        }
        controls.axis = .horizontal; controls.distribution = .fillEqually
        boardView.show(positions[0].board, lastMove: nil, check: nil, animated: false)
        if startInExplore && moves.isEmpty {
            done = true
            graph.isHidden = true; progress.isHidden = true; progressLabel.isHidden = true
            enterExplore()
            return
        }
        comment.show(text: "Analysing your game… you can step through the moves while I work.", tone: .neutral, busy: true)
        analyse(0)
    }

    private func sanList() -> [String] { moves.indices.map { positions[$0].san(moves[$0]) } }

    /// The ⋯ menu: deeper analysis, PGN out, GIF out.
    private func rebuildMenu() {
        var items: [UIMenuElement] = []
        if !moves.isEmpty && !deep {
            items.append(UIAction(title: "Deep analysis", image: .sym("scope", 15)) { [weak self] _ in self?.runDeep() })
        }
        items.append(UIAction(title: "Explore from here", image: .sym("arrow.triangle.branch", 15)) { [weak self] _ in self?.enterExplore() })
        if !moves.isEmpty {
            items.append(UIAction(title: "Share PGN", image: .sym("doc.text", 15)) { [weak self] _ in self?.sharePGN() })
            items.append(UIAction(title: "Copy PGN", image: .sym("doc.on.doc", 15)) { [weak self] _ in
                guard let self = self else { return }
                UIPasteboard.general.string = self.pgnText()
                Toast.show("PGN copied", symbol: "doc.on.doc", in: self.view)
            })
            items.append(UIAction(title: "Share as GIF", image: .sym("film", 15)) { [weak self] _ in self?.shareGIF() })
        }
        items.append(UIAction(title: "Copy FEN", image: .sym("number", 15)) { [weak self] _ in
            guard let self = self else { return }
            UIPasteboard.general.string = (self.exploring ? self.explore.last : self.positions[self.ply])?.fen()
            Toast.show("FEN copied", symbol: "number", in: self.view)
        })
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: .sym("ellipsis.circle", 18), menu: UIMenu(children: items))
    }

    private func pgnText() -> String {
        let n = names ?? {
            guard let hw = humanWhite else { return ("White", "Black") }
            return hw ? ("You", "yrs. chess bot") : ("yrs. chess bot", "You")
        }()
        return PGN.export(startFEN: startFEN, moves: moves, result: result, white: n.0, black: n.1, chess960: chess960)
    }

    private func sharePGN() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-chess-game.pgn")
        do { try pgnText().write(to: url, atomically: true, encoding: .utf8) } catch { return }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        vc.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(vc, animated: true)
    }

    /// Re-run the whole review at the deep depth (15, or 11 in Low Power Mode / when hot).
    private func runDeep() {
        guard done, !deep else { return }
        deep = true
        depth = Engine.Depth.deep
        done = false
        rebuildMenu()
        progress.isHidden = false; progressLabel.isHidden = false
        comment.show(text: "Deep analysis… this looks further ahead and takes a little longer.", tone: .neutral, busy: true)
        analyse(0)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent { cancelled = true; playTimer?.invalidate() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width, top = view.safeAreaInsets.top
        let H = view.bounds.height - view.safeAreaInsets.bottom
        let ctrlH: CGFloat = 50, graphH: CGFloat = startInExplore && moves.isEmpty ? 8 : 48, stripH: CGFloat = 32
        let side = floor(min(W, H - top - graphH - ctrlH - stripH - 90) / 8) * 8
        graph.frame = CGRect(x: 0, y: top, width: W, height: graphH)
        progress.frame = CGRect(x: 0, y: top + graphH - 2, width: W, height: 2)
        progressLabel.frame = CGRect(x: 0, y: top + graphH / 2 - 9, width: W, height: 18)
        boardView.frame = CGRect(x: (W - side) / 2, y: top + graphH, width: side, height: side)
        controls.frame = CGRect(x: 0, y: H - ctrlH, width: W, height: ctrlH)
        strip.frame = CGRect(x: 0, y: boardView.frame.maxY + 2, width: W, height: stripH)
        comment.frame = CGRect(x: 10, y: strip.frame.maxY + 4, width: W - 20, height: controls.frame.minY - strip.frame.maxY - 8)
    }

    // MARK: Analysis (one position at a time, so you can browse while it runs)

    private func analyse(_ i: Int) {
        guard !cancelled else { return }
        if i >= positions.count { finishAnalysis(); return }
        let pos = positions[i]
        progressLabel.text = "\(deep ? "Deep analysis" : "Analysing") \(i + 1) of \(positions.count)"
        progress.progress = Float(i) / Float(positions.count)
        let d = depth
        EngineService.shared.run({ $0.analyse(pos, depth: d) }) { [weak self] a in
            guard let self = self, !self.cancelled else { return }
            self.analyses[i] = a
            self.analyse(i + 1)
        }
    }

    private func finishAnalysis() {
        done = true
        progress.isHidden = true; progressLabel.isHidden = true
        var sum = [0.0, 0.0], count = [0, 0]
        var winsWhite: [Double] = []
        for (i, p) in positions.enumerated() {
            let s = analyses[i]?.score ?? 0
            winsWhite.append(p.side == .white ? Coach.winPercent(s) : 100 - Coach.winPercent(s))
        }
        grades = []
        var cards = 0
        for (i, m) in moves.enumerated() {
            let before = positions[i], after = positions[i + 1]
            let mover = before.side
            let wb = Coach.winPercent(analyses[i]?.score ?? 0)
            let wa = 100 - Coach.winPercent(analyses[i + 1]?.score ?? 0)
            let isBest = analyses[i]?.move == m
            let isBook = i < 30 && Openings.lookup(after) != nil
            var g = Coach.grade(before: wb, after: wa, isBest: isBest, isBook: isBook,
                                sacrifice: Coach.isSacrifice(m, in: before), onlyMove: false)
            g = Coach.refine(g, before: before, played: m, best: analyses[i]?.move, bestScore: analyses[i]?.score ?? 0)
            grades.append(g)
            let side = mover.rawValue
            sum[side] += Coach.moveAccuracy(before: wb, after: wa); count[side] += 1
            // Your mistakes go into the practice queue.
            let mine = humanWhite.map { (mover == .white) == $0 } ?? true
            if mine, g == .mistake || g == .blunder || g == .miss, let best = analyses[i]?.move {
                let fen = before.fen()
                Store.addCard(ReviewCard(id: "g-\(stableHash(fen))", fen: fen, moves: [best.uci],
                                         title: "From your game: find the better move", due: Date().addingTimeInterval(86_400),
                                         interval: 1, isPuzzle: false))
                cards += 1
            }
        }
        accuracy = [count[0] > 0 ? sum[0] / Double(count[0]) : 0, count[1] > 0 ? sum[1] / Double(count[1]) : 0]
        computePhases()
        computeKeyMoments(winsWhite: winsWhite)
        strip.setMarks(grades.map { g -> (String, UIColor)? in
            switch g { case .book, .excellent, .good: return nil; default: return (g.badge, g.color) }
        })
        rebuildMenu()
        graph.set(values: winsWhite, grades: grades)
        graph.current = ply
        showComment()
        if jumpToKeyWhenDone, let k = keyMoments.first { go(to: k, animated: false) }
        if cards > 0 && !deep && !jumpToKeyWhenDone { Toast.show("\(cards) mistake\(cards == 1 ? "" : "s") added to Practice", symbol: "brain.head.profile", in: view) }
    }

    // MARK: Navigation

    private func go(to target: Int, animated: Bool = true) {
        let i = max(0, min(moves.count, target))
        if retrying { retrying = false; boardView.interactive = false }
        if exploring { exitExplore(redraw: false) }
        ply = i
        let p = positions[i]
        let m: Move? = i > 0 ? moves[i - 1] : nil
        boardView.clearAnnotations()
        boardView.show(p.board, lastMove: m.map { ($0.from, $0.to) }, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil,
                       animated: animated)
        graph.current = i
        strip.set(sans: sanList(), current: i)
        showComment()
    }

    private func showComment() {
        guard done else {
            if ply > 0 { boardView.setBadges([]) }
            comment.show(text: ply == 0 ? "Analysing your game… step through the moves while I work." : "Move \((ply + 1) / 2): \(positions[ply - 1].san(moves[ply - 1])). Still analysing…",
                         tone: .neutral, busy: true)
            return
        }
        if ply == 0 {
            let names = sideNames()
            let w = String(format: "%.1f", accuracy[0]), b = String(format: "%.1f", accuracy[1])
            let counts = summaryCounts()
            var acts: [(String, Pill.Style, () -> Void)] = []
            if let k = firstKeyMoment() { acts.append(("Jump to key moments", .primary, { [weak self] in self?.go(to: k) })) }
            let phases = phaseLine()
            acts.append(("Explore", .secondary, { [weak self] in self?.enterExplore() }))
            comment.show(text: "Accuracy\(deep ? " (deep)" : "") — \(names.0): \(w)%  ·  \(names.1): \(b)%" + (phases.isEmpty ? "\n\(counts)" : "\n\(phases)"),
                         tone: .neutral, symbol: "chart.bar.xaxis", actions: acts)
            return
        }
        let i = ply - 1
        let g = grades[i], m = moves[i], before = positions[i]
        let san = before.san(m)
        boardView.setBadges([(m.to, g.badge, g.color)])
        var text = "\(san) is \(article(g)) \(g.label.lowercased())."
        if g == .best { text = "\(san) is the best move." }
        if g == .book { text = "\(san) is a book move." + (Openings.lookup(positions[ply]).map { " \($0.name)." } ?? "") }
        if g == .brilliant { text = "\(san) is brilliant — a sacrifice that works!" }
        var actions: [(String, Pill.Style, () -> Void)] = []
        if let best = analyses[i]?.move, best != m, g.isBad || g == .good {
            boardView.setArrows([Arrow(from: best.from, to: best.to, color: Arrow.green)])
            text += " Best was \(before.san(best))."
            if g.isBad, let reply = analyses[ply]?.move {
                let why = Coach.whyBad(after: positions[ply], reply: reply, replyScore: analyses[ply]?.score ?? 0,
                                       moverWinBefore: Coach.winPercent(analyses[i]?.score ?? 0),
                                       moverWinAfter: 100 - Coach.winPercent(analyses[ply]?.score ?? 0))
                text += " " + why
                actions.append(("Retry", .primary, { [weak self] in self?.retry() }))
            }
        }
        if let next = nextKeyMoment(after: ply) { actions.append(("Next key moment", .secondary, { [weak self] in self?.go(to: next) })) }
        if actions.count < 2 { actions.append(("Explore", .secondary, { [weak self] in self?.enterExplore() })) }
        comment.show(text: text, tone: g.isBad ? (g == .inaccuracy ? .warn : .bad) : .good, grade: g, actions: actions)
    }

    private func article(_ g: Grade) -> String { g == .excellent || g == .inaccuracy ? "an" : "a" }

    private func sideNames() -> (String, String) {
        guard let hw = humanWhite else { return ("White", "Black") }
        return hw ? ("You", "Bot") : ("Bot", "You")
    }

    private func summaryCounts() -> String {
        var parts: [String] = []
        for g in [Grade.brilliant, .great, .book, .best, .excellent, .good, .inaccuracy, .miss, .mistake, .blunder] {
            let w = grades.enumerated().filter { $0.offset % 2 == (positions[0].side == .white ? 0 : 1) && $0.element == g }.count
            let b = grades.enumerated().filter { $0.offset % 2 != (positions[0].side == .white ? 0 : 1) && $0.element == g }.count
            if w + b > 0 { parts.append("\(g.label) \(w)/\(b)") }
        }
        guard !parts.isEmpty else { return "" }
        let names = sideNames()
        return "Moves (\(names.0) / \(names.1)): " + parts.joined(separator: " · ")
    }

    private func firstKeyMoment() -> Int? { keyMoments.first }
    private func nextKeyMoment(after p: Int) -> Int? { keyMoments.first { $0 > p } }

    /// 3–5 turning points: the biggest swings in winning chances (brilliancies always count), in game order.
    private func computeKeyMoments(winsWhite: [Double]) {
        var cands: [(ply: Int, swing: Double)] = []
        for i in moves.indices where i + 1 < winsWhite.count {
            let swing = abs(winsWhite[i + 1] - winsWhite[i])
            let g = grades[i]
            if g == .brilliant || g == .great { cands.append((i + 1, 100)) }
            else if g == .blunder || g == .mistake || g == .miss || swing >= 12 { cands.append((i + 1, swing)) }
        }
        cands.sort { $0.swing > $1.swing }
        var picked = Array(cands.prefix(5)).map { $0.ply }
        if picked.count < 3 {          // a quiet game: take the largest swings anyway
            let extra = moves.indices.filter { !picked.contains($0 + 1) && $0 + 1 < winsWhite.count }
                .sorted { abs(winsWhite[$0 + 1] - winsWhite[$0]) > abs(winsWhite[$1 + 1] - winsWhite[$1]) }
                .prefix(3 - picked.count).map { $0 + 1 }
            picked += extra
        }
        keyMoments = picked.sorted()
    }

    /// Accuracy split into opening (first 12 moves each, until queens/minors come off), middlegame and endgame
    /// (both sides down to ≤ 13 points of pieces, or queens off with ≤ 2 minor/major pieces each).
    private func computePhases() {
        var sum = [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0]], n = [[0, 0, 0], [0, 0, 0]]
        for (i, _) in moves.enumerated() {
            let before = positions[i]
            let ph = phase(of: before, ply: i)
            let wb = Coach.winPercent(analyses[i]?.score ?? 0)
            let wa = 100 - Coach.winPercent(analyses[i + 1]?.score ?? 0)
            let side = before.side.rawValue
            sum[side][ph] += Coach.moveAccuracy(before: wb, after: wa); n[side][ph] += 1
        }
        phaseAccuracy = (0..<2).map { s in (0..<3).map { p in n[s][p] >= 2 ? sum[s][p] / Double(n[s][p]) : nil } }
    }

    private func phase(of p: Position, ply: Int) -> Int {
        var pieces = [0, 0], queens = 0
        for sq in 0..<64 {
            guard let pc = p.board[sq], pc.kind != .pawn, pc.kind != .king else { continue }
            pieces[pc.color.rawValue] += Coach.pieceValue[pc.kind.rawValue]
            if pc.kind == .queen { queens += 1 }
        }
        if (pieces[0] <= 13 && pieces[1] <= 13) || (queens == 0 && pieces[0] <= 10 && pieces[1] <= 10) { return 2 }
        if ply < 24 && pieces[0] + pieces[1] >= 50 { return 0 }
        return 1
    }

    private func phaseLine() -> String {
        let n = sideNames()
        var lines: [String] = []
        for (s, name) in [(0, n.0), (1, n.1)] {
            let parts = zip(["Opening", "Middlegame", "Endgame"], phaseAccuracy[s]).compactMap { lbl, v in v.map { "\(lbl) \(Int($0.rounded()))" } }
            if !parts.isEmpty { lines.append("\(name): " + parts.joined(separator: " · ")) }
        }
        return lines.joined(separator: "\n")
    }

    private func togglePlay() {
        if let t = playTimer { t.invalidate(); playTimer = nil; return }
        if ply >= moves.count { go(to: 0) }
        playTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            if self.ply >= self.moves.count { t.invalidate(); self.playTimer = nil; return }
            self.go(to: self.ply + 1)
        }
    }

    // MARK: Retry a mistake

    private func retry() {
        guard ply > 0 else { return }
        let i = ply - 1
        let p = positions[i]
        retrying = true
        boardView.clearAnnotations()
        boardView.whiteBottom = p.side == .white
        boardView.show(p.board, lastMove: i > 0 ? (moves[i - 1].from, moves[i - 1].to) : nil, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil, animated: true)
        boardView.interactive = true
        comment.show(text: "Your turn: find a better move than \(p.san(moves[i])).", tone: .neutral, symbol: "target")
    }

    func boardCanSelect(_ square: Int) -> Bool {
        if exploring, let cur = explore.last { return cur.board[square]?.color == cur.side }
        guard retrying, ply > 0 else { return false }
        return positions[ply - 1].board[square]?.color == positions[ply - 1].side
    }
    func boardTargets(from square: Int) -> [Int] {
        if exploring, let cur = explore.last { return cur.legalMoves().filter { $0.from == square }.map { $0.to } }
        return positions[ply - 1].legalMoves().filter { $0.from == square }.map { $0.to }
    }
    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        if exploring, let cur = explore.last {
            pickMove(in: cur, from: from, to: to, over: boardView) { [weak self] m in
                guard let self = self else { return }
                guard let m = m else { self.showExplore(animated: false); return }
                let next = cur.copy(); _ = next.make(m)
                self.explore.append(next); self.exploreMoves.append(m)
                Feedback.move.play()
                self.showExplore(animated: true)
            }
            return
        }
        let i = ply - 1
        pickMove(in: positions[i], from: from, to: to, over: boardView) { [weak self] m in
            guard let self = self else { return }
            guard let m = m else { self.boardView.show(self.positions[i].board, lastMove: nil, check: nil, animated: false); return }
            self.retryMove(m, at: i)
        }
    }

    private func retryMove(_ m: Move, at i: Int) {
        let p = positions[i].copy()
        _ = p.make(m)
        Feedback.move.play()
        boardView.show(p.board, lastMove: (m.from, m.to), check: nil, animated: true)
        boardView.interactive = false
        let best = analyses[i]?.move
        let pi = positions[i]
        if m == best {
            Feedback.correct.play()
            boardView.setBadges([(m.to, "★", Grade.best.color)])
            comment.show(text: "That's it! \(pi.san(m)) is the best move.", tone: .good, grade: .best,
                         actions: [("Continue review", .primary, { [weak self] in self?.endRetry() })])
            return
        }
        comment.show(text: "Checking \(pi.san(m))…", tone: .neutral, busy: true)
        let before = Coach.winPercent(analyses[i]?.score ?? 0)
        EngineService.shared.run({ $0.analyse(p, depth: Engine.Depth.hint) }) { [weak self] a in
            guard let self = self else { return }
            let after = 100 - Coach.winPercent(a.score)
            if before - after <= 4 {
                self.boardView.setBadges([(m.to, "✓", Grade.excellent.color)])
                self.comment.show(text: "Good — \(pi.san(m)) works too. The engine's top choice was \(best.map { pi.san($0) } ?? "").",
                                  tone: .good, grade: .excellent,
                                  actions: [("Continue review", .primary, { [weak self] in self?.endRetry() })])
            } else {
                Feedback.wrong.play()
                self.boardView.setBadges([(m.to, "✗", Grade.blunder.color)])
                self.comment.show(text: "Not quite — that still loses ground. Try again?", tone: .bad,
                                  actions: [("Try again", .primary, { [weak self] in self?.retry() }),
                                            ("Show me", .secondary, { [weak self] in self?.endRetry() })])
            }
        }
    }

    private func endRetry() {
        retrying = false
        boardView.interactive = false
        boardView.whiteBottom = humanWhite ?? true
        go(to: ply)
    }

    // MARK: Explore

    private func enterExplore() {
        guard done || moves.isEmpty else { return }
        playTimer?.invalidate(); playTimer = nil
        retrying = false
        exploring = true
        explore = [positions[ply].copy()]
        exploreMoves = []
        boardView.interactive = true
        strip.set(sans: [], current: 0)
        showExplore(animated: false)
    }

    private func exitExplore(redraw: Bool = true) {
        exploring = false
        exploreGen += 1
        boardView.interactive = false
        boardView.clearAnnotations()
        if redraw { go(to: ply) }
    }

    private func undoExplore() {
        guard explore.count > 1 else { return }
        explore.removeLast(); exploreMoves.removeLast()
        showExplore(animated: true)
    }

    /// Draw the explored position and ask the engine for a live evaluation (cached, capped like every search).
    private func showExplore(animated: Bool) {
        guard let cur = explore.last else { return }
        let last = exploreMoves.last.map { ($0.from, $0.to) }
        boardView.clearAnnotations()
        boardView.show(cur.board, lastMove: last, check: cur.isCheck ? cur.kingSquare[cur.side.rawValue] : nil, animated: animated)
        var sans: [String] = []
        let walk = explore[0].copy()
        for m in exploreMoves { sans.append(walk.san(m)); _ = walk.make(m) }
        strip.set(sans: sans, current: sans.count)
        var actions: [(String, Pill.Style, () -> Void)] = []
        if explore.count > 1 { actions.append(("Undo", .secondary, { [weak self] in self?.undoExplore() })) }
        if !moves.isEmpty { actions.append(("Back to game", .primary, { [weak self] in self?.exitExplore() })) }
        if let end = GameEnd(cur.result()) {
            comment.show(text: end.describe { $0 == .white ? "White" : "Black" }, tone: .neutral, symbol: "flag.checkered", actions: actions)
            return
        }
        comment.show(text: "Exploring — move pieces for either side. Evaluating…", tone: .neutral, busy: true, actions: actions)
        exploreGen += 1
        let gen = exploreGen
        let pos = cur.copy()
        EngineService.shared.run({ $0.analyse(pos, depth: Engine.Depth.hint) }) { [weak self] a in
            guard let self = self, self.exploring, gen == self.exploreGen else { return }
            let white = pos.side == .white ? a.score : -a.score
            let evalText: String
            if let n = Coach.mateIn(white) { evalText = n > 0 ? "White mates in \(n)" : "Black mates in \(-n)" }
            else { evalText = String(format: "%@%.1f", white >= 0 ? "+" : "−", abs(Double(Coach.cp(white))) / 100) }
            var text = (Coach.mateIn(white) == nil ? "Eval \(evalText)" : evalText) + "  ·  depth \(a.depth)"
            if let m = a.move {
                text += "\nBest: \(pos.san(m))"
                self.boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.green)])
            }
            self.comment.show(text: text, tone: .neutral, symbol: "scope", actions: actions)
        }
    }

    // MARK: GIF export

    private func shareGIF() {
        let item = navigationItem.rightBarButtonItem
        item?.isEnabled = false
        Toast.show("Making your GIF…", symbol: "film", tint: Palette.blue, in: view)
        GIFMaker.game(positions: positions, moves: moves, whiteBottom: humanWhite ?? true) { [weak self] url in
            item?.isEnabled = true
            guard let self = self, let url = url else { return }
            let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            vc.popoverPresentationController?.barButtonItem = item
            self.present(vc, animated: true)
        }
    }
}

// MARK: - Evaluation graph

final class EvalGraph: UIView {
    var onScrub: ((Int) -> Void)?
    var current = 0 { didSet { layoutCursor() } }
    private var values: [Double] = []
    private let area = CAShapeLayer()
    private let mid = CALayer()
    private let cursor = CALayer()
    private var dotLayers: [CALayer] = []
    private var grades: [Grade] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Palette.rgb(0x2B2C30)
        area.fillColor = UIColor(white: 0.93, alpha: 1).cgColor
        layer.addSublayer(area)
        mid.backgroundColor = UIColor(white: 0.5, alpha: 0.5).cgColor
        layer.addSublayer(mid)
        cursor.backgroundColor = Palette.accent.cgColor
        layer.addSublayer(cursor)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(scrub(_:)))
        let tap = UITapGestureRecognizer(target: self, action: #selector(scrub(_:)))
        addGestureRecognizer(pan); addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(values v: [Double], grades g: [Grade]) { values = v; grades = g; setNeedsLayout() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        area.frame = bounds
        mid.frame = CGRect(x: 0, y: bounds.midY, width: bounds.width, height: 0.5)
        for d in dotLayers { d.removeFromSuperlayer() }
        dotLayers.removeAll()
        if values.count > 1 {
            let w = bounds.width, h = bounds.height
            let step = w / CGFloat(values.count - 1)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: h))
            for (i, v) in values.enumerated() { path.addLine(to: CGPoint(x: CGFloat(i) * step, y: h * (1 - CGFloat(v) / 100))) }
            path.addLine(to: CGPoint(x: w, y: h)); path.close()
            area.path = path.cgPath
            for (i, g) in grades.enumerated() where g == .blunder || g == .mistake || g == .brilliant {
                let x = CGFloat(i + 1) * step, y = h * (1 - CGFloat(values[i + 1]) / 100)
                let d = CALayer()
                d.backgroundColor = g.color.cgColor
                d.cornerRadius = 3.5
                d.borderWidth = 1; d.borderColor = UIColor.black.withAlphaComponent(0.4).cgColor
                d.frame = CGRect(x: x - 3.5, y: min(max(1, y - 3.5), h - 8), width: 7, height: 7)
                layer.addSublayer(d); dotLayers.append(d)
            }
        }
        CATransaction.commit()
        layoutCursor()
    }

    private func layoutCursor() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let n = max(1, values.count - 1)
        let x = values.count > 1 ? CGFloat(current) / CGFloat(n) * bounds.width : 0
        cursor.frame = CGRect(x: min(max(0, x - 1), bounds.width - 2), y: 0, width: 2, height: bounds.height)
        cursor.isHidden = values.count < 2
        CATransaction.commit()
    }

    @objc private func scrub(_ g: UIGestureRecognizer) {
        guard values.count > 1 else { return }
        let x = g.location(in: self).x
        let i = Int((x / bounds.width * CGFloat(values.count - 1)).rounded())
        let c = max(0, min(values.count - 1, i))
        if c != current { current = c; onScrub?(c) }
    }
}

// MARK: - GIF export (ImageIO — built into iOS, no libraries)

enum GIFMaker {

    /// Frames → an animated GIF in the temporary folder. Runs off the main thread.
    static func write(_ frames: [(UIImage, Double)], name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else { return nil }
        let fileProps = [kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: 0]] as CFDictionary
        CGImageDestinationSetProperties(dest, fileProps)
        for (img, delay) in frames {
            guard let cg = img.cgImage else { continue }
            let props = [kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFDelayTime as String: delay,
                                                                   kCGImagePropertyGIFUnclampedDelayTime as String: delay]] as CFDictionary
            CGImageDestinationAddImage(dest, cg, props)
        }
        return CGImageDestinationFinalize(dest) ? url : nil
    }

    /// A move sequence with smooth in-between frames for each move.
    static func frames(positions: [Position], moves: [Move], whiteBottom: Bool, size: CGFloat,
                       arrowsAtStart: [Arrow] = [], hold: Double = 0.9, tweens: Int = 3) -> [(UIImage, Double)] {
        let theme = Settings.shared.theme
        var out: [(UIImage, Double)] = []
        out.append((BoardRenderer.image(board: positions[0].board, size: size, theme: theme, whiteBottom: whiteBottom,
                                        arrows: arrowsAtStart, coords: true, scale: 1), hold + 0.4))
        for (i, m) in moves.enumerated() {
            let before = positions[i], after = positions[i + 1]
            if let piece = before.board[m.from] {
                var mid = before.board
                mid[m.from] = nil
                for t in 1...tweens {
                    let f = CGFloat(t) / CGFloat(tweens + 1)
                    out.append((BoardRenderer.image(board: mid, size: size, theme: theme, whiteBottom: whiteBottom,
                                                    coords: true, moving: (piece, m.from, m.to, f), scale: 1), 0.05))
                }
            }
            out.append((BoardRenderer.image(board: after.board, size: size, theme: theme, whiteBottom: whiteBottom,
                                            lastMove: (m.from, m.to), coords: true, scale: 1), i == moves.count - 1 ? hold + 1.5 : hold))
        }
        return out
    }

    static func game(positions: [Position], moves: [Move], whiteBottom: Bool, done: @escaping (URL?) -> Void) {
        Pieces.preload(cell: 45)                // load the piece art on the main thread before going to the background
        for c in [Color.white, .black] { for k in Kind.allCases { _ = Pieces.master(Piece(color: c, kind: k)) } }
        let ps = positions.map { $0.copy() }
        DispatchQueue.global(qos: .userInitiated).async {
            let f = frames(positions: ps, moves: moves, whiteBottom: whiteBottom, size: 360, hold: 0.7, tweens: 2)
            let url = write(f, name: "yrs-chess-game.gif")
            DispatchQueue.main.async { done(url) }
        }
    }
}

/// A hash that stays the same between launches (Swift's own hashValue is randomised per run).
func stableHash(_ s: String) -> String {
    var h: UInt64 = 1469598103934665603
    for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
    return String(h, radix: 36)
}
