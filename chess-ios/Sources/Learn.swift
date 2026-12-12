// Learn: the study section. Lessons on the classic checkmate patterns, the basic mates, tactics, opening
// traps and endgame essentials (Data/lessons.json — every position and move checked with python-chess).
//
// Each lesson is a short explanation, an animated diagram that plays the idea move by move and loops like
// a GIF (arrows show the key idea, captions explain every move), then "Your turn": a fresh position where
// you find the winning moves yourself. Then practise the pattern on real Lichess puzzles of that theme.
// Any lesson can be exported as a real animated GIF.

import UIKit

struct Lesson: Codable {
    struct Try: Codable { let fen: String; let moves: [String]; let prompt: String }
    let id: String
    let cat: String
    let title: String
    let summary: String
    let explain: [String]
    let fen: String
    let moves: [String]
    let notes: [String]
    let arrows: [[String]]?
    let marks: [String]?
    let exercise: Try?
    let theme: String?

    enum CodingKeys: String, CodingKey {
        case id, cat, title, summary, explain, fen, moves, notes, arrows, marks, theme
        case exercise = "try"
    }
}

enum Lessons {
    private static var cached: [Lesson]?
    static var all: [Lesson] {
        if let c = cached { return c }
        var list: [Lesson] = []
        if let path = Bundle.main.path(forResource: "lessons", ofType: "json"),
           let data = FileManager.default.contents(atPath: path),
           let l = try? JSONDecoder().decode([Lesson].self, from: data) { list = l }
        cached = list
        return list
    }
    static var categories: [String] {
        var seen: [String] = []
        for l in all where !seen.contains(l.cat) { seen.append(l.cat) }
        return seen
    }
    static func symbol(for cat: String) -> (String, UIColor) {
        switch cat {
        case "Checkmate patterns": return ("crown.fill", Palette.gold)
        case "Basic checkmates": return ("checkerboard.rectangle", Palette.accent)
        case "Tactics": return ("bolt.fill", Palette.blue)
        case "Opening traps": return ("exclamationmark.triangle.fill", Palette.orange)
        default: return ("flag.checkered", Palette.purple)
        }
    }
}

/// Parse a square name like "e4".
func squareIndex(_ s: String) -> Int? {
    let c = Array(s.utf8)
    guard c.count == 2, c[0] >= 97, c[0] <= 104, c[1] >= 49, c[1] <= 56 else { return nil }
    return squareOf(file: Int(c[0]) - 97, rank: Int(c[1]) - 49)
}


// MARK: - The Learn tab

final class LearnVC: ScrollPage {
    private var thumbs: [String: UIImage] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Learn"
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationItem.largeTitleDisplayMode = .always
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        build()
    }

    private func build() {
        clearRows()
        let lessons = Lessons.all
        let done = Store.lessonsDone()
        let header = ProgressHeader(done: lessons.filter { done.contains($0.id) }.count, total: lessons.count,
                                    streak: Store.puzzles().dayStreak)
        add(header, height: 96, gap: 4)
        if lessons.isEmpty {
            let l = UILabel(); l.text = "Lessons are missing from this build."; l.textColor = Palette.subtext
            add(l, height: 40)
            return
        }
        if let next = lessons.first(where: { !done.contains($0.id) }) {
            let card = RowCard(symbol: "play.fill", title: "Up next: \(next.title)", subtitle: next.summary, tint: Palette.accent) { [weak self] in
                self?.open(next)
            }
            add(card, height: 76, gap: 12)
        }
        add(sectionLabel("Training"), height: 18, gap: 22)
        let dueLines = Repertoire.due().filter { Repertoire.sched($0.name) != nil }.count
        let trainers: [(String, String, String, UIColor, () -> UIViewController)] = [
            ("book.fill", "Opening Trainer", dueLines > 0 ? "\(dueLines) line\(dueLines == 1 ? "" : "s") due for review" : "Learn a repertoire, drilled on a schedule", Palette.gold, { OpeningsVC() }),
            ("square.grid.3x3.fill", "Coordinates", "Name-the-square, 30 seconds · best \(UserDefaults.standard.integer(forKey: "coordBest"))", Palette.blue, { CoordinatesVC() }),
            ("exclamationmark.triangle.fill", "Find All Checks", "Board vision: spot every check", Palette.danger, { VisionDrillVC(kind: .checks) }),
            ("scope", "Find All Captures", "Board vision: spot every capture", Palette.orange, { VisionDrillVC(kind: .captures) }),
        ]
        for (sym, title, sub, tint, make) in trainers {
            add(RowCard(symbol: sym, title: title, subtitle: sub, tint: tint) { [weak self] in
                self?.navigationController?.pushViewController(make(), animated: true) }, height: 72, gap: 8)
        }

        var pending: [(LessonRow, Lesson)] = []
        for cat in Lessons.categories {
            add(sectionLabel(cat), height: 18, gap: 22)
            for lesson in lessons where lesson.cat == cat {
                let row = LessonRow(lesson: lesson, done: done.contains(lesson.id), thumb: thumbs[lesson.id])
                row.addAction(UIAction { [weak self] _ in self?.open(lesson) }, for: .touchUpInside)
                add(row, height: 72, gap: 8)
                if thumbs[lesson.id] == nil { pending.append((row, lesson)) }
            }
        }
        view.setNeedsLayout()
        fillThumbs(pending)
    }

    /// Board thumbnails are drawn a few at a time after the screen is up, so opening Learn never stalls.
    private func fillThumbs(_ list: [(LessonRow, Lesson)]) {
        guard !list.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            for (row, l) in list.prefix(4) { row.setThumb(self.thumb(l)) }
            self.fillThumbs(Array(list.dropFirst(4)))
        }
    }

    private func thumb(_ l: Lesson) -> UIImage {
        if let t = thumbs[l.id] { return t }
        // The final position of the demo — the pattern itself.
        let p = Position(fen: l.fen)
        var last: (Int, Int)?
        for u in l.moves { if let m = p.move(uci: u) { _ = p.make(m); last = (m.from, m.to) } }
        let img = BoardRenderer.image(board: p.board, size: 52, whiteBottom: Position(fen: l.fen).side == .white,
                                      lastMove: last, cornerRadius: 8)
        thumbs[l.id] = img
        return img
    }

    private func open(_ l: Lesson) { navigationController?.pushViewController(LessonVC(lesson: l), animated: true) }
}

final class ProgressHeader: UIView {
    init(done: Int, total: Int, streak: Int) {
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(20)
        let ring = ProgressRing(fraction: total > 0 ? CGFloat(done) / CGFloat(total) : 0)
        ring.frame = CGRect(x: 18, y: 16, width: 64, height: 64)
        addSubview(ring)
        let pct = UILabel(); pct.text = total > 0 ? "\(Int((Double(done) / Double(total) * 100).rounded()))%" : "–"
        pct.font = .sfNum(15, .bold); pct.textColor = Palette.text; pct.textAlignment = .center
        pct.frame = ring.frame; addSubview(pct)
        let t = UILabel(); t.text = "\(done) of \(total) lessons"; t.font = .sf(20, .bold); t.textColor = Palette.text
        t.frame = CGRect(x: 98, y: 22, width: 220, height: 24); addSubview(t)
        let s = UILabel(); s.font = .sf(15, .medium); s.textColor = Palette.subtext
        s.text = streak > 0 ? "🔥 \(streak)-day streak — keep it going" : "Learn the patterns the masters use"
        s.frame = CGRect(x: 98, y: 50, width: 240, height: 20); addSubview(s)
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class ProgressRing: UIView {
    init(fraction: CGFloat, color: UIColor = Palette.accent) {
        super.init(frame: .zero)
        let track = CAShapeLayer(), bar = CAShapeLayer()
        for l in [track, bar] { l.fillColor = UIColor.clear.cgColor; l.lineWidth = 7; l.lineCap = .round; layer.addSublayer(l) }
        track.strokeColor = Palette.card2.cgColor
        bar.strokeColor = color.cgColor
        bar.strokeEnd = max(0.001, min(1, fraction))
        self.track = track; self.bar = bar
    }
    private var track: CAShapeLayer!, bar: CAShapeLayer!
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let p = UIBezierPath(arcCenter: CGPoint(x: bounds.midX, y: bounds.midY), radius: bounds.width / 2 - 4,
                             startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
        track.path = p; bar.path = p
        track.frame = bounds; bar.frame = bounds
    }
}

final class LessonRow: PressControl {
    private let iv = UIImageView()
    func setThumb(_ img: UIImage) { iv.image = img }

    init(lesson: Lesson, done: Bool, thumb: UIImage?) {
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(16)
        iv.image = thumb; iv.frame = CGRect(x: 10, y: 10, width: 52, height: 52)
        iv.backgroundColor = Palette.card2; iv.layer.cornerRadius = 8; iv.layer.masksToBounds = true
        let t = UILabel(); t.text = lesson.title; t.font = .sf(16, .semibold); t.textColor = Palette.text
        let s = UILabel(); s.text = lesson.summary; s.font = .sf(13, .regular); s.textColor = Palette.subtext
        let check = UIImageView(image: .sym(done ? "checkmark.circle.fill" : "chevron.right", done ? 20 : 13, .bold))
        check.tintColor = done ? Palette.accent : Palette.tertiary
        check.contentMode = .center
        for v in [iv, t, s, check] as [UIView] { v.isUserInteractionEnabled = false; addSubview(v) }
        self.t = t; self.s = s; self.check = check
    }
    private var t: UILabel!, s: UILabel!, check: UIImageView!
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        t.frame = CGRect(x: 74, y: 16, width: bounds.width - 74 - 40, height: 20)
        s.frame = CGRect(x: 74, y: 38, width: bounds.width - 74 - 40, height: 17)
        check.frame = CGRect(x: bounds.width - 38, y: 0, width: 28, height: bounds.height)
    }
}

// MARK: - One lesson

final class LessonVC: UIViewController, BoardViewDelegate {

    private let lesson: Lesson
    private var positions: [Position] = []
    private var moves: [Move] = []
    private var step = 0
    private var timer: Timer?
    private var playing = true
    private var loops = 0

    // "Your turn"
    private var trying = false
    private var tryPos: Position?
    private var tryMoves: [String] = []
    private var tryIndex = 0
    private var hintShown = false

    private let scroll = UIScrollView()
    private let boardView = BoardView()
    private let caption = CoachBubble()
    private let controls = UIStackView()
    private var playButton: ToolButton!
    private let body = UIStackView()
    private let tryButton = Pill("Your turn", symbol: "hand.point.up.left.fill", style: .primary)
    private let practiceButton = Pill("Practice", symbol: "puzzlepiece.fill")

    init(lesson: Lesson) {
        self.lesson = lesson
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = lesson.title
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: .sym("square.and.arrow.up", 17), style: .plain,
                                                            target: self, action: #selector(shareGIF))
        let p = Position(fen: lesson.fen)
        positions = [p.copy()]
        for u in lesson.moves {
            guard let m = p.move(uci: u) else { break }
            moves.append(m); _ = p.make(m); positions.append(p.copy())
        }

        view.addSubview(scroll)
        scroll.alwaysBounceVertical = true
        boardView.delegate = self
        boardView.interactive = false
        boardView.whiteBottom = positions[0].side == .white
        for v in [boardView, caption, controls, tryButton, practiceButton, body] as [UIView] { scroll.addSubview(v) }

        let items: [(String, () -> Void)] = [
            ("backward.end.fill", { [weak self] in self?.pause(); self?.go(0) }),
            ("chevron.left", { [weak self] in self?.pause(); self?.go((self?.step ?? 1) - 1) }),
            ("pause.fill", { [weak self] in self?.togglePlay() }),
            ("chevron.right", { [weak self] in self?.pause(); self?.go((self?.step ?? 0) + 1) }),
        ]
        for (i, (s, a)) in items.enumerated() {
            let b = ToolButton(s, "", action: a)
            if i == 2 { playButton = b }
            controls.addArrangedSubview(b)
        }
        controls.axis = .horizontal; controls.distribution = .fillEqually
        controls.backgroundColor = Palette.card; controls.roundCorners(14)

        tryButton.setAction { [weak self] in self?.startTry() }
        practiceButton.setAction { [weak self] in self?.practice() }
        // Counting puzzles parses the bundled puzzle file: do it off the main thread so the lesson appears at once.
        practiceButton.isEnabled = false
        practiceButton.alpha = 0.4
        let theme = lesson.theme ?? ""
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let count = PuzzleBank.countSafely(theme: theme)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.practiceButton.label.text = count > 0 ? "Practice (\(count))" : "Practice"
                self.practiceButton.isEnabled = count > 0
                self.practiceButton.alpha = count > 0 ? 1 : 0.4
                self.practiceButton.setNeedsLayout()
            }
        }
        tryButton.isHidden = lesson.exercise == nil

        body.axis = .vertical; body.spacing = 12
        let tag = UILabel(); tag.text = lesson.cat.uppercased(); tag.font = .sf(12, .semibold); tag.textColor = Lessons.symbol(for: lesson.cat).1
        body.addArrangedSubview(tag)
        for para in lesson.explain {
            let l = UILabel(); l.numberOfLines = 0
            let style = NSMutableParagraphStyle(); style.lineSpacing = 4
            l.attributedText = NSAttributedString(string: para, attributes: [.font: UIFont.sf(16, .regular), .foregroundColor: Palette.text, .paragraphStyle: style])
            body.addArrangedSubview(l)
        }

        boardView.show(positions[0].board, lastMove: nil, check: nil, animated: false)
        go(0)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if playing && !trying { schedule() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate(); timer = nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scroll.frame = view.bounds
        let W = view.bounds.width
        let side = floor((W - 24) / 8) * 8
        var y: CGFloat = 8
        boardView.frame = CGRect(x: (W - side) / 2, y: y, width: side, height: side); y += side + 10
        caption.frame = CGRect(x: 12, y: y, width: W - 24, height: 72); y += 72 + 10
        controls.frame = CGRect(x: 12, y: y, width: W - 24, height: 50); y += 50 + 12
        let half = (W - 24 - 10) / 2
        tryButton.frame = CGRect(x: 12, y: y, width: lesson.exercise == nil ? 0 : half, height: 48)
        practiceButton.frame = lesson.exercise == nil ? CGRect(x: 12, y: y, width: W - 24, height: 48) : CGRect(x: 12 + half + 10, y: y, width: half, height: 48)
        y += 48 + 20
        let bodyH = body.systemLayoutSizeFitting(CGSize(width: W - 32, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        body.frame = CGRect(x: 16, y: y, width: W - 32, height: bodyH); y += bodyH + 30
        scroll.contentSize = CGSize(width: W, height: y)
    }

    // MARK: Demo (loops like a GIF)

    private func go(_ s: Int) {
        if trying { endTry() }
        step = max(0, min(moves.count, s))
        let p = positions[step]
        let m: Move? = step > 0 ? moves[step - 1] : nil
        boardView.clearAnnotations()
        boardView.show(p.board, lastMove: m.map { ($0.from, $0.to) }, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil,
                       animated: true, duration: 0.42)
        if step == 0 {
            let arrows = (lesson.arrows ?? []).compactMap { a -> Arrow? in
                guard a.count == 2, let f = squareIndex(a[0]), let t = squareIndex(a[1]) else { return nil }
                return Arrow(from: f, to: t, color: Arrow.gold)
            }
            boardView.setArrows(arrows)
            caption.show(text: "Watch the idea: \(lesson.summary)", tone: .neutral, symbol: "eye.fill")
        } else {
            let before = positions[step - 1]
            let num = before.fullmove
            let san = before.san(moves[step - 1])
            var shown = san
            var note = step - 1 < lesson.notes.count ? lesson.notes[step - 1] : ""
            // Notes begin with the move itself ("Rd8+! White offers…"); show it once, keeping any !/? mark.
            if let sp = note.firstIndex(of: " ") {
                let first = String(note[..<sp])
                if first.trimmingCharacters(in: CharacterSet(charactersIn: "!?")) == san {
                    shown = first
                    note = String(note[note.index(after: sp)...])
                }
            }
            let label = before.side == .white ? "\(num). \(shown)" : "\(num)… \(shown)"
            caption.show(text: "\(label) — \(note)", tone: p.isCheckmate ? .good : .neutral,
                         symbol: p.isCheckmate ? "crown.fill" : "\(min(step, 50)).circle.fill")
            if step == moves.count {
                var marks: [Int: UIColor] = [:]
                for s in lesson.marks ?? [] { if let i = squareIndex(s) { marks[i] = Palette.danger.withAlphaComponent(0.45) } }
                boardView.setMarks(marks)
            }
        }
    }

    private func schedule() {
        timer?.invalidate()
        let delay: TimeInterval = step == moves.count ? 2.8 : (step == 0 ? 2.2 : 1.7)
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self, self.playing, !self.trying else { return }
            // Play the idea twice, then rest on the final position: a static screen uses no CPU.
            if self.step >= self.moves.count {
                self.loops += 1
                if self.loops >= 2 || Power.saving { self.pause(); return }
                self.go(0)
            } else {
                self.go(self.step + 1)
            }
            self.schedule()
        }
    }

    private func togglePlay() {
        playing.toggle()
        playButton.set(symbol: playing ? "pause.fill" : "play.fill", title: "")
        if playing { loops = 0; if step >= moves.count { go(0) }; schedule() } else { timer?.invalidate() }
    }

    private func pause() {
        playing = false
        timer?.invalidate()
        playButton.set(symbol: "play.fill", title: "")
    }

    // MARK: Your turn

    private func startTry() {
        guard let t = lesson.exercise else { return }
        pause()
        trying = true
        hintShown = false
        let p = Position(fen: t.fen)
        tryPos = p; tryMoves = t.moves; tryIndex = 0
        boardView.whiteBottom = p.side == .white
        boardView.clearAnnotations()
        boardView.show(p.board, lastMove: nil, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil, animated: true)
        boardView.interactive = true
        caption.show(text: "Your turn: \(t.prompt)", tone: .neutral, symbol: "hand.point.up.left.fill",
                     actions: [("Hint", .secondary, { [weak self] in self?.hint() })])
        tryButton.label.text = "Restart"
        scroll.setContentOffset(.zero, animated: true)
    }

    private func endTry() {
        trying = false
        boardView.interactive = false
        boardView.whiteBottom = positions[0].side == .white
        tryButton.label.text = "Your turn"
    }

    private func hint() {
        guard let p = tryPos, tryIndex < tryMoves.count, let m = p.move(uci: tryMoves[tryIndex]) else { return }
        if !hintShown {
            hintShown = true
            boardView.setMarks([m.from: Palette.gold.withAlphaComponent(0.55)])
            caption.show(text: "Hint: move the piece on \(squareName(m.from)).", tone: .neutral, symbol: "lightbulb.fill",
                         actions: [("Show move", .secondary, { [weak self] in self?.hint() })])
        } else {
            boardView.setMarks([:])
            boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.green)])
            caption.show(text: "Play \(p.san(m)).", tone: .neutral, symbol: "lightbulb.fill")
        }
    }

    func boardCanSelect(_ square: Int) -> Bool {
        guard trying, let p = tryPos else { return false }
        return p.board[square]?.color == p.side
    }
    func boardTargets(from square: Int) -> [Int] { tryPos?.legalMoves().filter { $0.from == square }.map { $0.to } ?? [] }

    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        guard trying, let p = tryPos, tryIndex < tryMoves.count else { return }
        pickMove(in: p, from: from, to: to, over: boardView) { [weak self] m in
            guard let self = self else { return }
            guard let m = m else { self.boardView.show(p.board, lastMove: nil, check: nil, animated: false); return }
            self.tryMove(m, in: p)
        }
    }

    private func tryMove(_ m: Move, in p: Position) {
        guard trying, tryIndex < tryMoves.count else { return }
        let expected = tryMoves[tryIndex]
        // Accept the book move, or any move that mates on the last step.
        let isLast = tryIndex == tryMoves.count - 1
        let probe = p.copy(); _ = probe.make(m)
        let ok = m.uci == expected || (isLast && probe.isCheckmate)
        boardView.clearAnnotations()
        if !ok {
            // Not the lesson's move — but it might work just as well. Ask Stockfish before saying "wrong".
            boardView.show(probe.board, lastMove: (m.from, m.to), check: probe.isCheck ? probe.kingSquare[probe.side.rawValue] : nil, animated: true)
            boardView.interactive = false
            caption.show(text: "Checking \(p.san(m))…", tone: .neutral, busy: true)
            guard let exp = p.move(uci: expected) else { return }
            let viaExpected = p.copy(); _ = viaExpected.make(exp)
            let alt = probe.copy()
            let san = p.san(m), expSan = p.san(exp)
            EngineService.shared.run({ e -> (Int, Int) in
                (e.analyse(alt, depth: Engine.Depth.hint).score, e.analyse(viaExpected, depth: Engine.Depth.hint).score)
            }) { [weak self] scores in
                guard let self = self, self.trying else { return }
                // Both scores are from the opponent's side; lower is better for you.
                let (altScore, expScore) = (-scores.0, -scores.1)
                let altMate = Coach.mateIn(altScore) ?? 0, expMate = Coach.mateIn(expScore) ?? 0
                let alsoWorks = expMate > 0 ? (altMate > 0 && altMate <= expMate) : (altScore >= expScore - 60 && (altScore > 150 || expScore <= 150))
                if alsoWorks {
                    Feedback.move.play()
                    self.boardView.setBadges([(m.to, "✓", Grade.excellent.color)])
                    self.caption.show(text: "\(san) works too! This lesson's idea is \(expSan) — let's see it.", tone: .good, symbol: "checkmark.circle.fill",
                                      actions: [("Show \(expSan)", .primary, { [weak self] in
                                          guard let self = self else { return }
                                          self.undoWrong()
                                          DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.tryMove(exp, in: p) }
                                      })])
                } else {
                    Feedback.wrong.play()
                    self.boardView.setBadges([(m.to, "✗", Grade.blunder.color)])
                    self.caption.show(text: "Not quite — \(san) doesn't do it. Look again!", tone: .bad,
                                      actions: [("Try again", .primary, { [weak self] in self?.undoWrong() }), ("Hint", .secondary, { [weak self] in self?.undoWrong(); self?.hint() })])
                }
            }
            return
        }
        _ = p.make(m)
        tryIndex += 1
        hintShown = false
        playFeedback(p)
        boardView.show(p.board, lastMove: (m.from, m.to), check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil, animated: true)
        boardView.setBadges([(m.to, "✓", Grade.best.color)])
        if tryIndex >= tryMoves.count { solved(); return }
        // The reply.
        boardView.interactive = false
        caption.show(text: "Good! Now watch the reply…", tone: .good, symbol: "checkmark.circle.fill")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
            guard let self = self, self.trying, let r = p.move(uci: self.tryMoves[self.tryIndex]) else { return }
            _ = p.make(r)
            self.tryIndex += 1
            self.playFeedback(p)
            self.boardView.setBadges([])
            self.boardView.show(p.board, lastMove: (r.from, r.to), check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil, animated: true)
            if self.tryIndex >= self.tryMoves.count { self.solved(); return }
            self.boardView.interactive = true
            self.caption.show(text: "Your move again — keep going!", tone: .neutral, symbol: "hand.point.up.left.fill",
                              actions: [("Hint", .secondary, { [weak self] in self?.hint() })])
        }
    }

    private func undoWrong() {
        guard let p = tryPos else { return }
        boardView.clearAnnotations()
        boardView.show(p.board, lastMove: nil, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil, animated: true)
        boardView.interactive = true
        caption.show(text: "Your turn: \(lesson.exercise?.prompt ?? "find the best move")", tone: .neutral, symbol: "hand.point.up.left.fill",
                     actions: [("Hint", .secondary, { [weak self] in self?.hint() })])
    }

    private func playFeedback(_ p: Position) {
        if p.isCheck { Feedback.check.play() } else { Feedback.move.play() }
    }

    private func solved() {
        boardView.interactive = false
        Feedback.correct.play()
        Store.markLesson(lesson.id)
        var ps = Store.puzzles(); Store.touchStreak(&ps); Store.savePuzzles(ps)
        var acts: [(String, Pill.Style, () -> Void)] = []
        if PuzzleBank.count(theme: lesson.theme ?? "") > 0 { acts.append(("Practice puzzles", .primary, { [weak self] in self?.practice() })) }
        if let next = nextLesson() { acts.append(("Next lesson", .secondary, { [weak self] in self?.openNext(next) })) }
        caption.show(text: "Solved! Lesson complete. ✨", tone: .good, symbol: "crown.fill", actions: acts)
    }

    private func nextLesson() -> Lesson? {
        let all = Lessons.all
        guard let i = all.firstIndex(where: { $0.id == lesson.id }), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    private func openNext(_ l: Lesson) {
        guard var stack = navigationController?.viewControllers else { return }
        stack.removeLast(); stack.append(LessonVC(lesson: l))
        navigationController?.setViewControllers(stack, animated: true)
    }

    private func practice() {
        guard let theme = lesson.theme, !theme.isEmpty else { return }
        pause()
        navigationController?.pushViewController(PuzzleVC(mode: .theme(theme, lesson.title)), animated: true)
    }

    // MARK: GIF

    @objc private func shareGIF() {
        pause()
        let item = navigationItem.rightBarButtonItem
        item?.isEnabled = false
        Toast.show("Making your GIF…", symbol: "film", tint: Palette.blue, in: view)
        Pieces.preload(cell: 45)
        for c in [Color.white, .black] { for k in Kind.allCases { _ = Pieces.master(Piece(color: c, kind: k)) } }
        let ps = positions.map { $0.copy() }, ms = moves, wb = positions[0].side == .white
        let arrows = (lesson.arrows ?? []).compactMap { a -> Arrow? in
            guard a.count == 2, let f = squareIndex(a[0]), let t = squareIndex(a[1]) else { return nil }
            return Arrow(from: f, to: t, color: Arrow.gold)
        }
        let name = lesson.id
        DispatchQueue.global(qos: .userInitiated).async {
            let frames = GIFMaker.frames(positions: ps, moves: ms, whiteBottom: wb, size: 400, arrowsAtStart: arrows, hold: 1.1, tweens: 3)
            let url = GIFMaker.write(frames, name: "yrs-chess-\(name).gif")
            DispatchQueue.main.async { [weak self] in
                item?.isEnabled = true
                guard let self = self, let url = url else { return }
                let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                vc.popoverPresentationController?.barButtonItem = item
                self.present(vc, animated: true)
            }
        }
    }
}
