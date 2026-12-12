// The game screen.
//
//   nav bar ─ title · ••• menu
//   opponent card (avatar · name · captured pieces · thinking dots · clock)
//   the board (as wide as fits)
//   your card
//   the move list (tap any move to look back; the board glides there)
//   the coach bubble (a FIXED slot: it never grows over anything; long text steps down a size)
//   toolbar ─ Undo · Hint · Threat · Flip
//
// Every region has a fixed height and the board takes what's left, so nothing can overlap at 375×667
// (iPhone 6s) or at 320 points wide.
//
// Smoothness rules for the iPhone 6s: a move only animates one piece; every label, save and engine call
// happens after the glide has finished; the bot starts thinking only once your piece has landed, and
// then waits a calm, human 1–2.5 s (Settings ▸ Bot speed), never longer — and never longer than its clock.
//
// Coach grading is consistent: the position before and after your move are analysed to the SAME fixed
// depth (Engine.Depth.coach) and cached by position. If the "before" look isn't ready yet, grading waits
// for it on the engine queue (with a short busy state) instead of guessing.

import UIKit

/// How a game ended, with the real reason.
struct GameEnd {
    enum Reason { case checkmate, resign, flag, flagDraw, stalemate, repetition, fifty, insufficient, agreed }
    var winner: Color?
    var reason: Reason
    var loser: Color? { winner?.other }

    init(winner: Color?, reason: Reason) { self.winner = winner; self.reason = reason }

    init?(_ r: Position.Result) {
        switch r {
        case .ongoing: return nil
        case .checkmate(let w): self.init(winner: w, reason: .checkmate)
        case .stalemate: self.init(winner: nil, reason: .stalemate)
        case .threefold: self.init(winner: nil, reason: .repetition)
        case .fiftyMove: self.init(winner: nil, reason: .fifty)
        case .insufficient: self.init(winner: nil, reason: .insufficient)
        }
    }

    var pgnResult: String { winner.map { $0 == .white ? "1-0" : "0-1" } ?? "1/2-1/2" }

    /// Words for the end card. `names` gives each colour's name ("You", "Vega", "White"…).
    func describe(_ name: (Color) -> String) -> String {
        func n(_ c: Color) -> String { name(c) }
        switch reason {
        case .checkmate: return "Checkmate — \(n(winner ?? .white)) \(n(winner ?? .white) == "You" ? "win" : "wins")."
        case .resign:
            let l = loser ?? .white
            return n(l) == "You" ? "You resigned." : "\(n(l)) resigned."
        case .flag:
            let l = loser ?? .white
            return n(l) == "You" ? "You ran out of time." : "\(n(l)) ran out of time."
        case .flagDraw: return "Out of time — but the other side can't checkmate, so it's a draw."
        case .stalemate: return "Stalemate — it's a draw."
        case .repetition: return "Draw by threefold repetition."
        case .fifty: return "Draw by the fifty-move rule."
        case .insufficient: return "Draw — not enough material to checkmate."
        case .agreed: return "Draw agreed."
        }
    }
}

final class GameVC: UIViewController, BoardViewDelegate {

    private let game: Game
    private var whiteBottom: Bool
    private var coachOn: Bool
    private var clock: GameClock?

    private let boardView = BoardView()
    private let topCard = PlayerCard()
    private let speech = SpeechBubble()
    private var botMood = 0                 // 1 = it said it's winning, -1 = losing
    private var lastBotView: Int?           // the bot's own eval before its last move (its point of view)
    private var lastSpokePly = -10
    private let bottomCard = PlayerCard()
    private let moveStrip = MoveStrip()
    private let bubble = CoachBubble()
    private let toolbar = UIStackView()
    private var undoButton: ToolButton!
    private var hintButton: ToolButton!
    private var threatButton: ToolButton!

    private var botThinking = false
    private var gameOver = false
    private var busy = false                 // a move is gliding / being graded
    private var generation = 0               // bumped to cancel stale engine results
    private var viewPly: Int?                // looking back at an earlier move
    private var hintStep = 0
    private var lastOpening: String?
    private var resultSheet: UIView?
    private var lastEnd: GameEnd?
    private var pausedForBackground = false

    init(game: Game, whiteBottom: Bool, coach: Bool = Settings.shared.coachOn, clockLeft: [Double]? = nil) {
        self.game = game
        self.whiteBottom = whiteBottom
        self.coachOn = coach
        if game.timeControl.isTimed { clock = GameClock(control: game.timeControl, remaining: clockLeft) }
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        clock?.stop()
        NotificationCenter.default.removeObserver(self)
    }

    private var timed: Bool { clock != nil }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        navigationItem.title = modeTitle()
        navigationItem.largeTitleDisplayMode = .never
        let more = UIBarButtonItem(image: .sym("ellipsis.circle", 18), style: .plain, target: nil, action: nil)
        navigationItem.rightBarButtonItem = more
        refreshMenu()

        boardView.delegate = self
        boardView.whiteBottom = whiteBottom
        for v in [topCard, bottomCard, boardView, moveStrip, bubble, speech] as [UIView] { view.addSubview(v) }
        moveStrip.onSelect = { [weak self] ply in self?.jump(to: ply) }

        undoButton = ToolButton("arrow.uturn.backward", "Undo") { [weak self] in self?.undoTapped() }
        hintButton = ToolButton("lightbulb", "Hint") { [weak self] in self?.hintTapped() }
        threatButton = ToolButton("exclamationmark.shield", "Threat") { [weak self] in self?.threatTapped() }
        let flip = ToolButton("arrow.up.arrow.down", "Flip") { [weak self] in self?.flipTapped() }
        for b in [undoButton!, hintButton!, threatButton!, flip] { toolbar.addArrangedSubview(b) }
        toolbar.axis = .horizontal
        toolbar.distribution = .fillEqually
        view.addSubview(toolbar)
        setToolbar(over: false)

        clock?.onTick = { [weak self] in self?.refreshClocks() }
        clock?.onLowTime = { [weak self] c in self?.lowTime(c) }
        clock?.onFlag = { [weak self] c in self?.flagged(c) }

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(appPaused), name: UIApplication.willResignActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(appResumed), name: UIApplication.didBecomeActiveNotification, object: nil)

        Openings.load()
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: false)
        refreshCards(); moveStrip.set(sans: game.sans, current: game.moveCount)
        updateBubbleIdle()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width
        let top = view.safeAreaInsets.top, bottom = view.safeAreaInsets.bottom
        let H = view.bounds.height - bottom
        let toolH: CGFloat = 48, cardH: CGFloat = 44, stripH: CGFloat = 32
        let minBubble: CGFloat = 78
        let maxBoard = H - top - toolH - 2 * cardH - stripH - minBubble - 8
        let side = max(160, floor(min(W, maxBoard) / 8) * 8)      // whole-point squares: crisp edges, no seams
        var y = top
        topCard.frame = CGRect(x: 0, y: y, width: W, height: cardH); y += cardH
        boardView.frame = CGRect(x: (W - side) / 2, y: y, width: side, height: side); y += side
        bottomCard.frame = CGRect(x: 0, y: y, width: W, height: cardH); y += cardH
        moveStrip.frame = CGRect(x: 0, y: y, width: W, height: stripH); y += stripH
        let toolY = H - toolH
        bubble.frame = CGRect(x: 10, y: y + 4, width: W - 20, height: max(minBubble - 8, toolY - y - 8))
        toolbar.frame = CGRect(x: 0, y: toolY, width: W, height: toolH)
        resultSheet?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        boardView.theme = Settings.shared.theme
        boardView.showCoords = Settings.shared.coordsOn
        boardView.showDots = Settings.shared.legalDots
    }

    private var started = false
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if started { resumeClock(); return }
        started = true
        if let end = GameEnd(game.result()) { finish(end); return }
        if game.moveCount == 0 { botSay("greeting", delay: 0.5, force: true) }
        resumeClock()
        if game.humanToMove { prepareCoach() } else { startBotTurn() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clock?.pause()          // never tick while you're in Settings or Review
        CoachSpeech.stop()
        saveGame()
    }

    @objc private func appPaused() {
        guard let c = clock, c.running != nil else { return }
        c.pause(); pausedForBackground = true; saveGame()
    }

    @objc private func appResumed() {
        guard pausedForBackground else { return }
        pausedForBackground = false
        resumeClock()
    }

    /// The clock runs for the side to move once the first move has been played.
    private func resumeClock() {
        guard let c = clock, !gameOver, game.moveCount > 0, viewIfLoaded?.window != nil else { refreshClocks(); return }
        c.start(game.sideToMove)
        refreshClocks()
    }

    // MARK: Board delegate

    func boardCanSelect(_ square: Int) -> Bool {
        guard !gameOver, !botThinking, !busy, viewPly == nil, game.humanToMove else { return false }
        return game.position.board[square]?.color == game.sideToMove
    }

    func boardTargets(from square: Int) -> [Int] { game.targets(from: square) }

    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        guard !gameOver, !busy, game.humanToMove else { return }
        let gen = generation
        pickMove(in: game.position, from: from, to: to, over: boardView) { [weak self] m in
            guard let self = self, gen == self.generation, !self.gameOver else { return }
            guard let m = m else { self.showLive(animated: true); return }
            self.humanMove(m)
        }
    }

    // MARK: Moves

    private func humanMove(_ m: Move) {
        CoachSpeech.stop()                       // the voice stops the moment you move
        let before = game.position.copy()
        let mover = game.sideToMove
        guard let move = game.play(m) else { showLive(animated: true); return }
        clock?.moved(mover)
        refreshClocks()
        hintStep = 0
        boardView.setArrows([]); boardView.setMarks([:])
        busy = true
        playMoveFeedback()
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: true) { [weak self] in
            self?.afterHumanMove(move, before: before)
        }
    }

    private func afterHumanMove(_ move: Move, before: Position) {
        refreshAfterMove()
        if let end = GameEnd(game.result()) { busy = false; finish(end); return }

        guard coachOn else {
            busy = false
            if game.botLevel != nil { startBotTurn() } else { prepareCoach() }
            return
        }
        let ply = game.moveCount
        let gen = generation
        let after = game.position.copy()
        let depth = Engine.Depth.coach
        let started = Date()
        // Timed games: the bot's clock is running, so its search goes first on the engine queue and the
        // grade follows; no take-backs with a clock.
        if timed, game.botLevel != nil {
            busy = false
            startBotTurn(since: started)
        }
        bubble.show(text: "Coach is looking at your move…", tone: .neutral, busy: true)
        EngineService.shared.run({ e -> (Engine.Analysis, Engine.Analysis) in
            (e.analyse(before, depth: depth), e.analyse(after, depth: depth))
        }) { [weak self] pair in
            guard let self = self, gen == self.generation, ply <= self.game.moveCount else { return }
            let (pre, post) = pair
            let verdict = self.grade(move, before: before, pre: pre, post: post, ply: ply)
            guard !self.timed || self.game.botLevel == nil else { return }       // the bot is already on it
            self.busy = false
            if verdict.isBad && verdict != .inaccuracy && !self.timed {
                self.offerTakeBack(verdict, move: move, before: before, pre: pre, post: post)
            } else if self.game.botLevel != nil {
                self.startBotTurn(since: started)
            } else {
                self.prepareCoach()
            }
        }
    }

    /// Judge the move just played and say so in the bubble. Returns the grade.
    @discardableResult
    private func grade(_ move: Move, before: Position, pre: Engine.Analysis, post: Engine.Analysis, ply: Int) -> Grade {
        let afterPos = before.copy(); _ = afterPos.make(move)
        let moverBefore = Coach.winPercent(pre.score)
        let moverAfter = Coach.winPercent(-post.score)
        let isBook = !game.chess960 && Openings.lookup(afterPos) != nil && ply <= 24
        var g = Coach.grade(before: moverBefore, after: moverAfter, isBest: pre.move == move, isBook: isBook,
                            sacrifice: Coach.isSacrifice(move, in: before), onlyMove: false)
        g = Coach.refine(g, before: before, played: move, best: pre.move, bestScore: pre.score)
        botReacts(to: g, pre: pre, post: post)
        guard ply == game.moveCount || timed else { return g }      // you already moved on; stay quiet
        if g.isBad && g != .inaccuracy && !timed { return g }       // offerTakeBack does the talking
        say(g, move: move, before: before, pre: pre, post: post)
        return g
    }

    // MARK: Talking bots

    /// A line from the bot (Settings ▸ Talking bots). Rate-limited to one every few moves unless `force`.
    private func botSay(_ key: String, delay: Double = 0, force: Bool = false) {
        guard Settings.shared.talkingBots, case .bot(let level, let humanWhite) = game.mode else { return }
        guard force || game.moveCount - lastSpokePly >= 4 else { return }
        guard let line = CoachVoice.botLine(level.botName.lowercased(), key) else { return }
        lastSpokePly = game.moveCount
        let botColor: Color = humanWhite ? .black : .white
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, self.view.window != nil else { return }
            let atTop = (self.whiteBottom ? Color.white : .black) != botColor
            let W = self.view.bounds.width
            if atTop {
                self.speech.say(line, at: CGPoint(x: 52, y: self.topCard.frame.maxY - 2), maxWidth: W - 68, above: false)
            } else {
                self.speech.say(line, at: CGPoint(x: 52, y: self.bottomCard.frame.minY + 2), maxWidth: W - 68, above: true)
            }
        }
    }

    /// React to your graded move: notice its own blunder, praise a strong move, or say how it feels.
    private func botReacts(to g: Grade, pre: Engine.Analysis, post: Engine.Analysis) {
        guard game.botLevel != nil, !gameOver else { return }
        let botNow = -pre.score                     // the bot's view after its own last move
        defer { lastBotView = post.score }
        if let before = lastBotView, Coach.mateIn(before) == nil, before - botNow >= 200 { botSay("own_blunder", force: true); return }
        if (g == .brilliant || g == .great || g == .best) && Double.random(in: 0..<1) < 0.3 { botSay("your_good_move"); return }
        let feel = post.score
        if feel > 250 && botMood != 1 { botMood = 1; botSay("winning") }
        else if feel < -250 && botMood != -1 { botMood = -1; botSay("losing") }
    }

    /// The coach's words for a graded move, in the chosen coach's voice, built from the facts on the board.
    private func coachWords(_ g: Grade, move: Move, before: Position, pre: Engine.Analysis, post: Engine.Analysis) -> String? {
        let opening = Openings.lookup(game.position)?.name
        let (sit, slots) = CoachVoice.situation(grade: g.key, before: before, move: move, best: pre.move, preScore: pre.score,
                                                reply: post.move, replyScore: post.score, opening: opening)
        return CoachVoice.line(sit, slots) ?? (sit != g.key ? CoachVoice.line(g.key, slots) : nil)
    }

    private func say(_ g: Grade, move: Move, before: Position, pre: Engine.Analysis, post: Engine.Analysis) {
        let san = before.san(move)
        let best = pre.move
        let bestSan = best.map { before.san($0) } ?? ""
        if before.side == game.sideToMove.other { boardView.setBadges([(move.to, g.badge, g.color)]) }
        if let words = coachWords(g, move: move, before: before, pre: pre, post: post) {
            bubble.show(text: words, tone: g.isBad ? .warn : .good, grade: g)
            CoachSpeech.speak(words)
            return
        }
        let text: String
        switch g {
        case .brilliant: text = "Brilliant! \(san) is a real sacrifice — and it works."
        case .great: text = "Great move! \(san) was the only good option."
        case .best: text = "Best move. \(san) is exactly what I'd play."
        case .excellent: text = "Excellent. \(san) keeps everything under control."
        case .good: text = bestSan.isEmpty || bestSan == san ? "Good move." : "Good move. \(bestSan) was a touch stronger."
        case .book: text = "Book move. " + (openingLine() ?? "A well-known opening move.")
        case .inaccuracy: text = bestSan.isEmpty ? "Inaccuracy." : "Inaccuracy — \(bestSan) was better."
        case .miss: text = bestSan.isEmpty ? "A miss." : "A miss — \(bestSan) would have punished that."
        case .mistake, .blunder: text = bestSan.isEmpty ? "\(g.label): \(san)." : "\(g.label): \(san). \(bestSan) was the move."
        }
        bubble.show(text: text, tone: g.isBad ? .warn : .good, grade: g)
    }

    /// A mistake or blunder: show what goes wrong and offer to take it back.
    private func offerTakeBack(_ g: Grade, move: Move, before: Position, pre: Engine.Analysis, post: Engine.Analysis) {
        let why = Coach.whyBad(after: game.position, reply: post.move, replyScore: post.score,
                               moverWinBefore: Coach.winPercent(pre.score), moverWinAfter: Coach.winPercent(-post.score))
        var arrows: [Arrow] = []
        if let r = post.move { arrows.append(Arrow(from: r.from, to: r.to, color: Arrow.red)) }
        boardView.setArrows(arrows)
        let better = pre.move.map { "Better was \(before.san($0))." } ?? ""
        if before.side == game.sideToMove.other { boardView.setBadges([(move.to, g.badge, g.color)]) }
        Feedback.illegal.play()
        let text = coachWords(g, move: move, before: before, pre: pre, post: post) ?? "\(g.label). \(why) \(better)"
        CoachSpeech.speak(text)
        bubble.show(text: text, tone: .bad, grade: g,
                    actions: [("Why?", .secondary, { [weak self] in self?.explainWhy(step: 0, move: move, before: before, pre: pre, post: post) }),
                              ("Take back", .primary, { [weak self] in self?.takeBack() }),
                              ("Play on", .secondary, { [weak self] in self?.keepPlaying() })])
    }

    /// "Why?": walk through what goes wrong, one arrow at a time — their reply, what it hits, then the better
    /// move on the board as it was. Every step is a fact from the fact engine, not a guess.
    private func explainWhy(step: Int, move: Move, before: Position, pre: Engine.Analysis, post: Engine.Analysis) {
        let after = before.copy(); _ = after.make(move)
        let next: [(String, Pill.Style, () -> Void)] = [
            ("Next", .secondary, { [weak self] in self?.explainWhy(step: step + 1, move: move, before: before, pre: pre, post: post) }),
            ("Take back", .primary, { [weak self] in self?.takeBack() }),
            ("Play on", .secondary, { [weak self] in self?.keepPlaying() })]
        let last: [(String, Pill.Style, () -> Void)] = [
            ("Take back", .primary, { [weak self] in self?.takeBack() }),
            ("Play on", .secondary, { [weak self] in self?.keepPlaying() })]
        switch step {
        case 0:
            guard let r = post.move else { explainWhy(step: 2, move: move, before: before, pre: pre, post: post); return }
            boardView.show(after.board, lastMove: (move.from, move.to), check: nil, animated: false)
            boardView.setArrows([Arrow(from: r.from, to: r.to, color: Arrow.red)])
            let a = FactEngine.allowed(before: before, played: move, reply: r, replyScore: post.score)
            var text = "Step 1: they answer \(after.san(r))"
            if let a = a {
                if a.targets.isEmpty, a.value > 0 { text += a.value == 1 ? " — and that's checkmate." : " — starting a forced mate in \(a.value)." }
                else if let t = a.targets.first { text += after.board[r.to] != nil ? " and win your \(Fact.names[t.rawValue])." : ", hitting your \(Fact.names[t.rawValue])." }
                else { text += "." }
            } else { text += "." }
            bubble.show(text: text, tone: .bad, symbol: "questionmark.circle.fill", actions: next)
            CoachSpeech.speak(text)
        case 1:
            guard let r = post.move else { explainWhy(step: 2, move: move, before: before, pre: pre, post: post); return }
            let probe = after.copy(); _ = probe.make(r)
            // What the replying piece attacks once it lands (forks, the follow-up capture…).
            let hits = FactEngine.attacks(from: r.to, in: probe).filter { sq in
                guard let v = probe.board[sq], v.color == before.side else { return false }
                return v.kind == .king || FactEngine.value(v.kind) >= 3
            }
            guard !hits.isEmpty else { explainWhy(step: 2, move: move, before: before, pre: pre, post: post); return }
            boardView.show(probe.board, lastMove: (r.from, r.to), check: probe.isCheck ? probe.kingSquare[probe.side.rawValue] : nil, animated: true)
            boardView.setArrows(hits.prefix(3).map { Arrow(from: r.to, to: $0, color: Arrow.red) })
            let list = hits.prefix(3).compactMap { sq in probe.board[sq].map { "\(Fact.names[$0.kind.rawValue]) on \(squareName(sq))" } }
            let piece = probe.board[r.to].map { Fact.names[$0.kind.rawValue] } ?? "piece"
            let text = "Step 2: from \(squareName(r.to)) their \(piece) attacks your " + list.joined(separator: " and ") + "."
            bubble.show(text: text, tone: .bad, symbol: "questionmark.circle.fill", actions: next)
            CoachSpeech.speak(text)
        default:
            boardView.show(before.board, lastMove: nil, check: nil, animated: true)
            guard let b = pre.move else {
                bubble.show(text: "There was no clean way out — but this move made it worse.", tone: .neutral, actions: last); return
            }
            boardView.setArrows([Arrow(from: b.from, to: b.to, color: Arrow.green)])
            var text = "Instead: \(before.san(b))"
            if let w = FactEngine.bestWins(before: before, best: b, score: pre.score) {
                if w.targets.isEmpty, w.value > 0 { text += w.value == 1 ? " is checkmate." : " forces mate in \(w.value)." }
                else if let t = w.targets.first { text += " wins the \(Fact.names[t.rawValue])." }
                else { text += " keeps you safe." }
            } else { text += " keeps everything protected." }
            bubble.show(text: text, tone: .good, symbol: "lightbulb.fill", actions: last)
            CoachSpeech.speak(text)
        }
    }

    private func takeBack() {
        boardView.setArrows([]); boardView.setBadges([])
        generation += 1
        game.undo()
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: true)
        refreshAfterMove()
        bubble.show(text: "Taken back. Have another look — the coach is ready with a hint.", tone: .neutral)
        prepareCoach()
    }

    private func keepPlaying() {
        boardView.setArrows([])
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: false)
        bubble.clearFeedback()
        updateBubbleIdle()
        if game.botLevel != nil { startBotTurn() } else { prepareCoach() }
    }

    /// Analyse the position you're about to move in (for grading, hints, threats). Skipped in Low Power Mode
    /// / when the phone is hot — grading then simply waits for the search when you move.
    private func prepareCoach() {
        updateBubbleIdleIfQuiet()
        guard coachOn, !gameOver, game.humanToMove, !Power.saving else { return }
        let pos = game.position.copy()
        EngineService.shared.run({ $0.analyse(pos, depth: Engine.Depth.coach) }) { _ in }
    }

    // MARK: Bot

    /// The bot's turn: search off the main thread, then wait out a calm "thinking" pause so the reply never
    /// snaps back instantly — 1–2.5 s on Normal, whatever the level, and never more than its clock allows.
    private func startBotTurn(since: Date = Date()) {
        guard !gameOver, let level = game.botLevel, !game.humanToMove, !botThinking else { return }
        botThinking = true
        refreshCards()
        let gen = generation
        let pos = game.position.copy()
        let legalCount = pos.legalMoves().count
        var target = thinkTime(level, forced: legalCount <= 1) * humanPace(pos)
        var budget: Int? = nil
        if let c = clock {
            // Spend about 1/30 of what's left plus most of the increment; never flag on purpose.
            let left = c.time(game.sideToMove)
            let alloc = max(0.1, min(left / 30 + Double(c.control.inc) * 0.7, left * 0.5))
            target = min(target, alloc)
            budget = max(50, Int(alloc * 700))
        }
        EngineService.shared.run({ $0.bestMove(for: pos, level: level, budgetMs: budget) }) { [weak self] mv in
            guard let self = self, gen == self.generation else { return }
            let wait = max(0, target - Date().timeIntervalSince(since))
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self = self, gen == self.generation, self.botThinking else { return }
                self.botThinking = false
                guard let mv = mv else { self.refreshCards(); return }
                self.playBotMove(mv)
            }
        }
    }

    private func thinkTime(_ level: Engine.Level, forced: Bool) -> TimeInterval {
        let base: ClosedRange<Double>
        switch level {
        case .easy: base = 0.9...1.5
        case .medium: base = 1.0...1.8
        case .hard: base = 1.1...2.1
        case .extreme: base = 1.3...2.4
        }
        let mult = [1.45, 1.0, 0.45][Settings.shared.botSpeed]
        var t = Double.random(in: base) * mult
        if forced { t *= 0.6 }
        return t
    }

    /// People answer obvious moves fast and stop to think when the position is sharp: recaptures, the first
    /// few moves and nearly forced positions are quicker; checks and many captures on the board slower.
    private func humanPace(_ pos: Position) -> Double {
        let legal = pos.legalMoves()
        if let last = game.history.last, last.captured != nil,
           legal.contains(where: { $0.to == last.move.to }) { return 0.55 }            // a recapture
        if pos.fullmove <= 5 { return 0.6 }
        if legal.count <= 3 { return 0.7 }
        let captures = legal.filter { pos.board[$0.to] != nil }.count
        var f = 1.0
        if pos.isCheck { f += 0.15 }
        if captures >= 4 { f += 0.25 }
        return min(1.35, f) * Double.random(in: 0.85...1.15)
    }

    private func playBotMove(_ mv: Move) {
        guard !gameOver else { return }
        let mover = game.sideToMove
        guard game.play(mv) != nil else { return }
        clock?.moved(mover)
        refreshClocks()
        if viewPly != nil { viewPly = nil; bubble.clearFeedback() }    // snap back to the live game
        busy = true
        boardView.setBadges([])
        playMoveFeedback()
        refreshCards()
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: true) { [weak self] in
            guard let self = self else { return }
            self.busy = false
            self.refreshAfterMove()
            if let end = GameEnd(self.game.result()) { self.finish(end) } else { self.updateBubbleIdleIfQuiet(); self.prepareCoach() }
        }
    }

    private func playMoveFeedback() {
        guard let last = game.history.last else { return }
        if game.position.isCheck { Feedback.check.play() }
        else if last.move.promo != nil { Feedback.promote.play() }
        else if last.move.flag == .castle { Feedback.castle.play() }
        else if last.captured != nil { Feedback.capture.play() }
        else { Feedback.move.play() }
    }

    // MARK: Clock

    private func refreshClocks() {
        guard let c = clock else { topCard.setClock(nil, running: false, low: false); bottomCard.setClock(nil, running: false, low: false); return }
        let bottomColor: Color = whiteBottom ? .white : .black
        for (card, color) in [(bottomCard, bottomColor), (topCard, bottomColor.other)] {
            let t = c.time(color)
            card.setClock(t, running: c.running == color, low: t <= c.lowThreshold)
        }
    }

    private func isHumanColor(_ c: Color) -> Bool {
        if case .bot(_, let hw) = game.mode { return c == (hw ? .white : .black) }
        return true
    }

    private func lowTime(_ c: Color) {
        guard isHumanColor(c) else { return }
        Feedback.lowTime.play()
    }

    private func flagged(_ c: Color) {
        guard !gameOver else { return }
        generation += 1
        let winner = c.other
        // FIDE: if the side with time left can't possibly checkmate, running out of time is a draw.
        if game.position.cannotMate(winner) { finish(GameEnd(winner: nil, reason: .flagDraw)) }
        else { finish(GameEnd(winner: winner, reason: .flag)) }
    }

    // MARK: After a move: cards, list, save (all after the glide)

    private func refreshAfterMove() {
        refreshCards()
        moveStrip.set(sans: game.sans, current: game.moveCount)
        refreshMenu()
        saveGame()
    }

    private func saveGame() {
        guard !gameOver else { return }
        var s = game.saved(whiteBottom: whiteBottom, coach: coachOn)
        s.clock = clock?.snapshot
        Store.save(s)
    }

    private func refreshCards() {
        let cap = game.captured()
        let bottomColor: Color = whiteBottom ? .white : .black
        let topColor = bottomColor.other
        let adv = cap.materialForWhite
        func lost(_ c: Color) -> [Kind: Int] { c == .white ? cap.whiteLost : cap.blackLost }
        let live = viewPly == nil
        for (card, color) in [(topCard, topColor), (bottomCard, bottomColor)] {
            let (name, sub, symbol, tint) = playerInfo(color)
            let myAdv = color == .white ? adv : -adv
            let toMove = live && !gameOver && game.sideToMove == color
            let thinking = botThinking && game.sideToMove == color
            card.configure(name: name, sub: sub, symbol: symbol, tint: tint, pieceColor: color,
                           captured: lost(color.other), capturedColor: color.other, advantage: myAdv,
                           active: toMove, thinking: thinking)
        }
        refreshClocks()
    }

    private func playerInfo(_ c: Color) -> (String, String, String, UIColor) {
        let tc = game.timeControl.isTimed ? " · \(game.timeControl.label)" : ""
        switch game.mode {
        case .passPlay:
            return (c == .white ? "White" : "Black", "Pass & play" + tc, c == .white ? "circle" : "circle.fill", Palette.text)
        case .bot(let level, let humanWhite):
            if c == (humanWhite ? .white : .black) { return ("You", (c == .white ? "Playing White" : "Playing Black") + tc, "person.fill", Palette.accent) }
            return (level.botName, level.blurb, level.symbol, level.tint)
        }
    }

    private func name(_ c: Color) -> String {
        switch game.mode {
        case .passPlay: return c == .white ? "White" : "Black"
        case .bot(let level, let hw): return c == (hw ? .white : .black) ? "You" : level.botName
        }
    }

    // MARK: Bubble

    private func updateBubbleIdle() {
        if gameOver, let e = lastEnd { bubble.show(text: e.describe(name), tone: .neutral, symbol: "flag.checkered"); return }
        if let line = openingLine() { bubble.show(text: line, tone: .neutral, symbol: "book.closed.fill"); return }
        let who: String
        switch game.mode {
        case .passPlay: who = game.sideToMove == .white ? "White to move." : "Black to move."
        case .bot: who = game.humanToMove ? "Your move." : "\(game.botLevel?.botName ?? "The bot") is thinking…"
        }
        let extra = coachOn && game.humanToMove ? " Coach is on — tap Hint any time." : ""
        bubble.show(text: (game.position.isCheck ? "Check! " : "") + who + extra, tone: game.position.isCheck ? .warn : .neutral)
    }

    /// Only replace the bubble if it isn't showing coach feedback for the last move.
    private func updateBubbleIdleIfQuiet() { if !bubble.hasFeedback { updateBubbleIdle() } }

    private func openingLine() -> String? {
        if let o = Openings.lookup(game.position) { lastOpening = "\(o.eco) · \(o.name)" }
        return game.moveCount > 0 && game.moveCount <= 30 ? lastOpening : nil
    }

    // MARK: Controls

    private func setToolbar(over: Bool) {
        if over {
            hintButton.set(symbol: "chart.line.uptrend.xyaxis", title: "Review")
            threatButton.isEnabled = false
        } else {
            hintButton.set(symbol: "lightbulb", title: "Hint")
            threatButton.isEnabled = true
        }
        hintButton.isEnabled = true
        undoButton.isEnabled = !timed          // no take-backs against a running clock
    }

    private func undoTapped() {
        guard !timed, game.moveCount > 0, !busy else { return }
        if viewPly != nil { showLive(animated: true) }
        generation += 1
        botThinking = false
        if gameOver { gameOver = false; lastEnd = nil; dismissResult(); setToolbar(over: false) }
        game.undo()
        if case .bot = game.mode, !game.humanToMove, game.moveCount > 0 { game.undo() }
        hintStep = 0
        boardView.clearAnnotations()
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: true)
        refreshAfterMove()
        bubble.clearFeedback()
        updateBubbleIdle()
        if game.humanToMove { prepareCoach() } else { startBotTurn() }
    }

    private func hintTapped() {
        if gameOver { openReview(); return }
        guard !botThinking, !busy, viewPly == nil, game.humanToMove else { return }
        let ply = game.moveCount
        let gen = generation
        let pos = game.position.copy()
        bubble.show(text: "Looking for a good move…", tone: .neutral, busy: true)
        EngineService.shared.run({ $0.analyse(pos, depth: Engine.Depth.hint) }) { [weak self] a in
            guard let self = self, gen == self.generation, ply == self.game.moveCount, let m = a.move else { return }
            self.hintStep += 1
            if self.hintStep == 1 {
                self.boardView.setMarks([m.from: Palette.gold.withAlphaComponent(0.55)])
                self.bubble.show(text: "Hint: " + Coach.nudge(m, in: self.game.position, score: a.score) + " Tap Hint again for the move.",
                                 tone: .neutral, symbol: "lightbulb.fill")
            } else {
                self.boardView.setMarks([:])
                self.boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.green)])
                self.bubble.show(text: "Try " + Coach.describe(m, in: self.game.position, score: a.score) + ".", tone: .good, symbol: "lightbulb.fill")
                self.hintStep = 0
            }
        }
    }

    private func threatTapped() {
        guard !gameOver, !busy, viewPly == nil else { return }
        let me = game.sideToMove
        guard let q = Coach.sidePosition(game.position, toMove: me.other) else {
            bubble.show(text: "You're in check — deal with that first!", tone: .warn, symbol: "exclamationmark.shield.fill")
            return
        }
        bubble.show(text: "Checking what your opponent wants…", tone: .neutral, busy: true)
        let gen = generation
        let pos = game.position.copy()
        let d = Engine.Depth.threat
        EngineService.shared.run({ engine -> (Engine.Analysis, Engine.Analysis) in
            (engine.analyse(q, depth: d), engine.analyse(pos, depth: d))
        }) { [weak self] pair in
            guard let self = self, gen == self.generation else { return }
            let (threat, now) = pair
            guard let m = threat.move else { self.updateBubbleIdle(); return }
            // How much better off they'd be if they could move again right now.
            let gain = Coach.cp(threat.score) + Coach.cp(now.score)
            let san = q.san(m)
            if let n = Coach.mateIn(threat.score), n > 0 {
                self.boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.red)])
                self.bubble.show(text: "Danger! They threaten mate\(n == 1 ? "" : " in \(n)"), starting \(san).", tone: .bad, symbol: "exclamationmark.shield.fill")
            } else if gain >= 120 {
                self.boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.red)])
                var what = "\(san) is their idea"
                if let v = q.board[m.to] { what = "\(san) would win your \(Coach.pieceNames[v.kind.rawValue]) on \(squareName(m.to))" }
                self.bubble.show(text: "Threat: \(what).", tone: .warn, symbol: "exclamationmark.shield.fill")
            } else {
                self.boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.blue)])
                self.bubble.show(text: "No real threat. Their best idea is \(san) — you're free to make a plan.", tone: .good, symbol: "checkmark.shield.fill")
            }
        }
    }

    private func flipTapped() {
        whiteBottom.toggle()
        boardView.whiteBottom = whiteBottom
        refreshCards()
        saveGame()
    }

    // MARK: Looking back through the moves

    private func jump(to ply: Int) {
        guard !busy else { return }
        if ply >= game.moveCount { showLive(animated: true); return }
        viewPly = ply
        boardView.clearAnnotations()
        let p = game.position(atPly: ply)
        let m = game.move(atPly: ply)
        boardView.show(p.board, lastMove: m.map { ($0.from, $0.to) }, check: p.isCheck ? p.kingSquare[p.side.rawValue] : nil, animated: true)
        moveStrip.set(sans: game.sans, current: ply)
        refreshCards()
        bubble.show(text: ply == 0 ? "Start position." : "Looking at move \((ply + 1) / 2)\(ply % 2 == 1 ? "" : "…").",
                    tone: .neutral, symbol: "clock.arrow.circlepath",
                    actions: [("Back to game", .primary, { [weak self] in self?.showLive(animated: true) })])
    }

    private func showLive(animated: Bool) {
        viewPly = nil
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: animated)
        moveStrip.set(sans: game.sans, current: game.moveCount)
        refreshCards()
        bubble.clearFeedback()
        updateBubbleIdle()
    }

    // MARK: Menu

    private func refreshMenu() {
        var items: [UIMenuElement] = []
        items.append(UIAction(title: "New game", image: .sym("plus", 15)) { [weak self] _ in self?.newGame(swap: false) })
        items.append(UIAction(title: coachOn ? "Turn coach off" : "Turn coach on", image: .sym("graduationcap", 15)) { [weak self] _ in
            guard let self = self else { return }
            self.coachOn.toggle()
            self.refreshMenu()
            self.bubble.clearFeedback()
            self.updateBubbleIdle()
            self.saveGame()
            if self.coachOn { self.prepareCoach() }
        })
        if !gameOver, game.moveCount > 0 {
            switch game.mode {
            case .bot:
                items.append(UIAction(title: "Offer a draw", image: .sym("equal.circle", 15)) { [weak self] _ in self?.offerDrawToBot() })
                items.append(UIAction(title: "Resign", image: .sym("flag", 15), attributes: .destructive) { [weak self] _ in self?.resign() })
            case .passPlay:
                items.append(UIAction(title: "Agree to a draw", image: .sym("equal.circle", 15)) { [weak self] _ in self?.agreeDrawPassPlay() })
                let side = game.sideToMove == .white ? "White" : "Black"
                items.append(UIAction(title: "\(side) resigns", image: .sym("flag", 15), attributes: .destructive) { [weak self] _ in self?.resign() })
            }
        }
        items.append(UIAction(title: "Settings", image: .sym("gearshape", 15)) { [weak self] _ in
            self?.navigationController?.pushViewController(SettingsVC(), animated: true)
        })
        navigationItem.rightBarButtonItem?.menu = UIMenu(children: items)
    }

    /// Resign: in a bot game you resign; in pass & play the side to move resigns.
    private func resign() {
        guard !gameOver else { return }
        let loser: Color
        switch game.mode {
        case .bot(_, let humanWhite): loser = humanWhite ? .white : .black
        case .passPlay: loser = game.sideToMove
        }
        generation += 1; botThinking = false
        finish(GameEnd(winner: loser.other, reason: .resign))
    }

    private func agreeDrawPassPlay() {
        let offerer = game.sideToMove == .white ? "White" : "Black"
        let other = game.sideToMove == .white ? "Black" : "White"
        let a = UIAlertController(title: "\(offerer) offers a draw", message: "\(other), do you accept?", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Decline", style: .cancel))
        a.addAction(UIAlertAction(title: "Accept draw", style: .default) { [weak self] _ in
            guard let self = self, !self.gameOver else { return }
            self.generation += 1
            self.finish(GameEnd(winner: nil, reason: .agreed))
        })
        present(a, animated: true)
    }

    /// The bot accepts a draw only when it isn't better: it's clearly losing, or the game is level and long.
    private func offerDrawToBot() {
        guard !gameOver, let level = game.botLevel else { return }
        let gen = generation
        let pos = game.position.copy()
        let botColor = game.humanToMove ? game.sideToMove.other : game.sideToMove
        let moves = game.moveCount
        bubble.show(text: "\(level.botName) is considering your draw offer…", tone: .neutral, busy: true)
        EngineService.shared.run({ $0.analyse(pos, depth: Engine.Depth.threat) }) { [weak self] a in
            guard let self = self, gen == self.generation, !self.gameOver else { return }
            let botScore = pos.side == botColor ? a.score : -a.score
            if botScore < -150 || (abs(botScore) <= 40 && moves >= 40) {
                self.generation += 1; self.botThinking = false
                self.finish(GameEnd(winner: nil, reason: .agreed))
            } else {
                self.bubble.show(text: "\(level.botName) declines the draw — \(botScore > 40 ? "it thinks it's better." : "it wants to play on.")",
                                 tone: .neutral, symbol: "equal.circle")
            }
        }
    }

    private func newGame(swap: Bool) {
        clock?.stop()
        let fresh = game.fresh(swapColours: swap)
        var wb = whiteBottom
        switch fresh.mode {
        case .passPlay: wb = true
        case .bot(_, let hw): wb = hw
        }
        Store.save(nil)
        let vc = GameVC(game: fresh, whiteBottom: wb, coach: coachOn)
        if var stack = navigationController?.viewControllers { stack.removeLast(); stack.append(vc); navigationController?.setViewControllers(stack, animated: true) }
    }

    // MARK: End of the game

    private func finish(_ end: GameEnd) {
        gameOver = true
        lastEnd = end
        botThinking = false
        clock?.pause()
        refreshCards(); refreshMenu()
        setToolbar(over: true)
        Store.save(nil)
        let text = end.describe(name)
        bubble.show(text: text, tone: .neutral, symbol: "flag.checkered")
        if !game.recorded {
            game.recorded = true
            recordStats(end)
            var humanWhite = true
            if case .bot(_, let hw) = game.mode { humanWhite = hw }
            Store.recordGame(GameRecord(date: Date(), mode: game.botLevel == nil ? "pass" : "bot", level: game.botLevel?.rawValue,
                                        humanWhite: humanWhite, moves: game.ucis, result: end.pgnResult, summary: text,
                                        fen: game.startFEN == Position.startFEN ? nil : game.startFEN, chess960: game.chess960 ? true : nil))
            if end.winner != nil { Feedback.end.play() }
        }
        let (title, symbol, tint) = resultWords(end)
        showResult(title: title, subtitle: text, symbol: symbol, tint: tint, pep: pepTalk(end))
        if case .bot(_, let hw) = game.mode {
            let botColor: Color = hw ? .black : .white
            botSay(end.winner == nil ? "after_draw" : end.winner == botColor ? "after_win" : "after_loss", delay: 0.7, force: true)
        }
    }

    private func resultWords(_ e: GameEnd) -> (String, String, UIColor) {
        guard let w = e.winner else { return ("Draw", "equal.circle.fill", Palette.subtext) }
        switch game.mode {
        case .passPlay: return ("\(w == .white ? "White" : "Black") wins", "crown.fill", Palette.gold)
        case .bot(_, let humanWhite):
            let me: Color = humanWhite ? .white : .black
            return w == me ? ("You won!", "crown.fill", Palette.gold) : ("You lost", "flag.fill", Palette.danger)
        }
    }

    /// The coach's few words after a bot game, in the chosen coach's voice.
    private func pepTalk(_ e: GameEnd) -> String? {
        guard case .bot(let level, let hw) = game.mode else { return nil }
        let me: Color = hw ? .white : .black
        let won = e.winner == me
        let sit: String
        switch e.reason {
        case .checkmate: sit = won ? "checkmate_win" : "checkmate_loss"
        case .flag: sit = won ? "flag_win" : "flag_loss"
        case .resign: if won { return nil }; sit = "resigned"
        case .stalemate: sit = "stalemate"
        case .repetition: sit = "draw_repetition"
        case .fifty: sit = "draw_fifty"
        case .agreed, .flagDraw, .insufficient: sit = "draw_agreed"
        }
        var slots = ["bot": level.botName]
        if let san = game.sans.last { slots["move"] = san }
        return CoachVoice.line(sit, slots).map { "\(CoachVoice.character(CoachVoice.current).name): “\($0)”" }
    }

    private func showResult(title: String, subtitle: String, symbol: String, tint: UIColor, pep: String? = nil) {
        dismissResult()
        let host = UIView(frame: view.bounds)
        let dim = UIControl(frame: host.bounds)
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        dim.addAction(UIAction { [weak self] _ in self?.dismissResult() }, for: .touchUpInside)
        dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(dim)

        let card = UIView()
        card.backgroundColor = Palette.card
        card.roundCorners(20)
        card.layer.borderWidth = .hairline; card.layer.borderColor = Palette.stroke.cgColor
        host.addSubview(card)

        let badge = UIView(); badge.backgroundColor = tint.withAlphaComponent(0.16); badge.roundCorners(30)
        let icon = UIImageView(image: .sym(symbol, 28, .bold)); icon.tintColor = tint; icon.contentMode = .center
        let t = UILabel(); t.text = title; t.font = .sf(20, .bold); t.textColor = Palette.text; t.textAlignment = .center
        let s = UILabel(); s.text = subtitle; s.font = .sf(15, .regular); s.textColor = Palette.subtext; s.textAlignment = .center; s.numberOfLines = 2
        s.adjustsFontSizeToFitWidth = true; s.minimumScaleFactor = 0.8
        let review = Pill("Game Review", symbol: "chart.line.uptrend.xyaxis", style: .primary) { [weak self] in self?.openReview() }
        let again = Pill("Rematch", symbol: "arrow.clockwise") { [weak self] in self?.newGame(swap: true) }
        let home = Pill("Home", symbol: "house") { [weak self] in self?.navigationController?.popViewController(animated: true) }
        let pepLabel = UILabel()
        pepLabel.text = pep; pepLabel.font = .sf(15, .regular); pepLabel.textColor = Palette.text
        pepLabel.numberOfLines = 3; pepLabel.textAlignment = .center
        pepLabel.adjustsFontSizeToFitWidth = true; pepLabel.minimumScaleFactor = 0.85
        for v in [badge, icon, t, s, pepLabel, review, again, home] as [UIView] { card.addSubview(v) }

        let w = min(330, view.bounds.width - 32)
        let pepH: CGFloat = pep == nil ? 0 : 62
        card.frame = CGRect(x: (view.bounds.width - w) / 2, y: 0, width: w, height: 300 + pepH)
        card.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        badge.frame = CGRect(x: (w - 60) / 2, y: 22, width: 60, height: 60); icon.frame = badge.frame
        t.frame = CGRect(x: 16, y: 92, width: w - 32, height: 32)
        s.frame = CGRect(x: 16, y: 124, width: w - 32, height: 40)
        pepLabel.frame = CGRect(x: 20, y: 166, width: w - 40, height: pepH - 6)
        review.frame = CGRect(x: 18, y: 176 + pepH, width: w - 36, height: 48)
        let half = (w - 36 - 10) / 2
        again.frame = CGRect(x: 18, y: 234 + pepH, width: half, height: 46)
        home.frame = CGRect(x: 18 + half + 10, y: 234 + pepH, width: half, height: 46)

        host.alpha = 0
        if !Power.saving { card.transform = CGAffineTransform(scaleX: 0.9, y: 0.9) }   // no pop when saving power
        view.addSubview(host)
        resultSheet = host
        UIView.animate(withDuration: 0.3, delay: 0.1, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            host.alpha = 1; card.transform = .identity
        }
    }

    private func dismissResult() {
        guard let r = resultSheet else { return }
        resultSheet = nil
        UIView.animate(withDuration: 0.2, animations: { r.alpha = 0 }) { _ in r.removeFromSuperview() }
    }

    private func openReview() {
        dismissResult()
        var humanWhite: Bool? = nil
        if case .bot(_, let hw) = game.mode { humanWhite = hw }
        let names: (String, String) = {
            guard case .bot(let level, let hw) = game.mode else { return ("White", "Black") }
            return hw ? ("You", level.botName) : (level.botName, "You")
        }()
        navigationController?.pushViewController(ReviewVC(startFEN: game.startFEN, moves: game.moves, humanWhite: humanWhite,
                                                          result: lastEnd?.pgnResult ?? "*", names: names, chess960: game.chess960), animated: true)
    }

    private func recordStats(_ e: GameEnd) {
        switch game.mode {
        case .passPlay:
            Store.recordPassPlay()
        case .bot(let level, let humanWhite):
            let humanColor: Color = humanWhite ? .white : .black
            var outcome = 2
            if let w = e.winner { outcome = w == humanColor ? 0 : 1 }
            Store.recordBot(level: level.rawValue, outcome: outcome)
        }
    }

    // MARK: Helpers

    private func modeTitle() -> String {
        switch game.mode {
        case .passPlay: return game.chess960 ? "Pass & Play · 960" : "Pass & Play"
        case .bot(let level, _): return game.chess960 ? "\(level.botName) · 960" : "vs \(level.botName)"
        }
    }

    private func lastMovePair() -> (Int, Int)? { game.history.last.map { ($0.move.from, $0.move.to) } }
    private func checkSquare() -> Int? { game.position.isCheck ? game.position.kingSquare[game.sideToMove.rawValue] : nil }
}

// MARK: - Bot personalities (names and blurbs for the four levels)

extension Engine.Level {
    var botName: String {
        switch self { case .easy: return "Pip"; case .medium: return "Rook"; case .hard: return "Vega"; case .extreme: return "Titan" }
    }
    var blurb: String {
        switch self {
        case .easy: return "Easy · still learning"
        case .medium: return "Medium · knows tactics"
        case .hard: return "Hard · Stockfish at ~1800"
        case .extreme: return "Extreme · full-strength Stockfish"
        }
    }
    var symbol: String {
        switch self { case .easy: return "leaf.fill"; case .medium: return "bolt.fill"; case .hard: return "flame.fill"; case .extreme: return "crown.fill" }
    }
    var tint: UIColor {
        switch self { case .easy: return Palette.teal; case .medium: return Palette.blue; case .hard: return Palette.orange; case .extreme: return Palette.purple }
    }
}

extension Game {
    func saved(whiteBottom: Bool, coach: Bool) -> SavedGame {
        var s = saved(whiteBottom: whiteBottom)
        s.coach = coach
        return s
    }
}

extension Position {
    /// True if `c` has nothing left that could ever deliver checkmate (a bare king, or king + one minor piece
    /// against a bare king). Used for the "flag but can't win" draw rule.
    func cannotMate(_ c: Color) -> Bool {
        var minors = 0, others = 0, opponentPieces = 0
        for sq in 0..<64 {
            guard let p = board[sq], p.kind != .king else { continue }
            if p.color == c {
                if p.kind == .knight || p.kind == .bishop { minors += 1 } else { others += 1 }
            } else { opponentPieces += 1 }
        }
        if others > 0 || minors > 1 { return false }
        return minors == 0 || opponentPieces == 0
    }
}

// Describe a game result in words (used by Review and saved summaries).
extension Position.Result {
    var description: String {
        switch self {
        case .ongoing: return ""
        case .checkmate(let w): return "Checkmate — \(w == .white ? "White" : "Black") wins."
        case .stalemate: return "Stalemate — it's a draw."
        case .threefold: return "Draw by threefold repetition."
        case .fiftyMove: return "Draw by the fifty-move rule."
        case .insufficient: return "Draw — not enough material to checkmate."
        }
    }
}
