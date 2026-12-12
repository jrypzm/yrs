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

    init(startFEN: String, moves: [Move], humanWhite: Bool?) {
        self.startFEN = startFEN
        self.moves = moves
        self.humanWhite = humanWhite
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = "Game Review"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: .sym("square.and.arrow.up", 17), style: .plain,
                                                            target: self, action: #selector(shareGIF))
        // Every position of the game.
        let p = Position(fen: startFEN)
        positions = [p.copy()]
        for m in moves { _ = p.make(m); positions.append(p.copy()) }
        analyses = Array(repeating: nil, count: positions.count)

        boardView.interactive = false
        boardView.delegate = self
        boardView.whiteBottom = humanWhite ?? true
        graph.onScrub = { [weak self] i in self?.go(to: i, animated: false) }
        for v in [graph, boardView, comment, controls, progress, progressLabel] as [UIView] { view.addSubview(v) }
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
        comment.show(text: "Analysing your game… you can step through the moves while I work.", tone: .neutral, busy: true)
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
        let ctrlH: CGFloat = 50, graphH: CGFloat = 56
        let side = floor(min(W, H - top - graphH - ctrlH - 96) / 8) * 8
        graph.frame = CGRect(x: 0, y: top, width: W, height: graphH)
        progress.frame = CGRect(x: 0, y: top + graphH - 2, width: W, height: 2)
        progressLabel.frame = CGRect(x: 0, y: top + graphH / 2 - 9, width: W, height: 18)
        boardView.frame = CGRect(x: (W - side) / 2, y: top + graphH, width: side, height: side)
        controls.frame = CGRect(x: 0, y: H - ctrlH, width: W, height: ctrlH)
        comment.frame = CGRect(x: 10, y: boardView.frame.maxY + 8, width: W - 20, height: controls.frame.minY - boardView.frame.maxY - 14)
    }

    // MARK: Analysis (one position at a time, so you can browse while it runs)

    private func analyse(_ i: Int) {
        guard !cancelled else { return }
        if i >= positions.count { finishAnalysis(); return }
        let pos = positions[i]
        progressLabel.text = "Analysing \(i + 1) of \(positions.count)"
        progress.progress = Float(i) / Float(positions.count)
        EngineService.shared.run({ $0.analyse(pos, depth: Engine.Depth.quick) }) { [weak self] a in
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
            let g = Coach.grade(before: wb, after: wa, isBest: isBest, isBook: isBook,
                                sacrifice: Coach.isSacrifice(m, in: before), onlyMove: false)
            grades.append(g)
            let side = mover.rawValue
            sum[side] += Coach.moveAccuracy(before: wb, after: wa); count[side] += 1
            // Your mistakes go into the practice queue.
            let mine = humanWhite.map { (mover == .white) == $0 } ?? true
            if mine, g == .mistake || g == .blunder, let best = analyses[i]?.move {
                let fen = before.fen()
                Store.addCard(ReviewCard(id: "g-\(stableHash(fen))", fen: fen, moves: [best.uci],
                                         title: "From your game: find the better move", due: Date().addingTimeInterval(86_400),
                                         interval: 1, isPuzzle: false))
                cards += 1
            }
        }
        accuracy = [count[0] > 0 ? sum[0] / Double(count[0]) : 0, count[1] > 0 ? sum[1] / Double(count[1]) : 0]
        graph.set(values: winsWhite, grades: grades)
        graph.current = ply
        showComment()
        if cards > 0 { Toast.show("\(cards) mistake\(cards == 1 ? "" : "s") added to Practice", symbol: "brain.head.profile", in: view) }
    }

    // MARK: Navigation

    private func go(to target: Int, animated: Bool = true) {
        let i = max(0, min(moves.count, target))
        if retrying { retrying = false; boardView.interactive = false }
        ply = i
        let p = positions[i]
        let m: Move? = i > 0 ? moves[i - 1] : nil
        boardView.clearAnnotations()
        boardView.show(p.board, lastMove: m.map { ($0.from, $0.to) }, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil,
                       animated: animated)
        graph.current = i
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
            comment.show(text: "Accuracy — \(names.0): \(w)%  ·  \(names.1): \(b)%\n\(counts)", tone: .neutral, symbol: "chart.bar.xaxis",
                         actions: acts)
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
        comment.show(text: text, tone: g.isBad ? (g == .inaccuracy ? .warn : .bad) : .good, grade: g, actions: actions)
    }

    private func article(_ g: Grade) -> String { g == .excellent || g == .inaccuracy ? "an" : "a" }

    private func sideNames() -> (String, String) {
        guard let hw = humanWhite else { return ("White", "Black") }
        return hw ? ("You", "Bot") : ("Bot", "You")
    }

    private func summaryCounts() -> String {
        var parts: [String] = []
        for g in [Grade.brilliant, .great, .book, .best, .excellent, .good, .inaccuracy, .mistake, .blunder] {
            let w = grades.enumerated().filter { $0.offset % 2 == (positions[0].side == .white ? 0 : 1) && $0.element == g }.count
            let b = grades.enumerated().filter { $0.offset % 2 != (positions[0].side == .white ? 0 : 1) && $0.element == g }.count
            if w + b > 0 { parts.append("\(g.label) \(w)/\(b)") }
        }
        guard !parts.isEmpty else { return "" }
        let names = sideNames()
        return "Moves (\(names.0) / \(names.1)): " + parts.joined(separator: " · ")
    }

    private func isKey(_ i: Int) -> Bool { i < grades.count && (grades[i] == .mistake || grades[i] == .blunder || grades[i] == .brilliant) }
    private func firstKeyMoment() -> Int? { grades.indices.first(where: isKey).map { $0 + 1 } }
    private func nextKeyMoment(after p: Int) -> Int? { grades.indices.first(where: { $0 + 1 > p && isKey($0) }).map { $0 + 1 } }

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
        guard retrying, ply > 0 else { return false }
        return positions[ply - 1].board[square]?.color == positions[ply - 1].side
    }
    func boardTargets(from square: Int) -> [Int] {
        positions[ply - 1].legalMoves().filter { $0.from == square }.map { $0.to }
    }
    func boardMove(from: Int, to: Int, wasDrag: Bool) {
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

    // MARK: GIF export

    @objc private func shareGIF() {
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
