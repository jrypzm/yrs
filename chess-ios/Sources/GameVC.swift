// The game screen.
//
//   nav bar ─ title · ••• menu
//   opponent card (avatar · name · captured pieces · thinking dots)
//   the board, full width
//   your card
//   the move list (tap any move to look back; the board glides there)
//   the coach bubble (feedback, opening names, hints, threats)
//   toolbar ─ Undo · Hint · Threat · Flip
//
// Smoothness rules for the iPhone 6s: a move only animates one piece; every label, save and engine call
// happens after the glide has finished; the bot starts thinking only once your piece has landed, and
// then waits a calm, human 1–2.5 s (Settings ▸ Bot speed) — Extreme included, never longer.

import UIKit

final class GameVC: UIViewController, BoardViewDelegate {

    private let game: Game
    private var whiteBottom: Bool
    private var coachOn: Bool

    private let boardView = BoardView()
    private let topCard = PlayerCard()
    private let bottomCard = PlayerCard()
    private let moveStrip = MoveStrip()
    private let bubble = CoachBubble()
    private let toolbar = UIStackView()
    private var hintButton: ToolButton!
    private var threatButton: ToolButton!

    private var botThinking = false
    private var gameOver = false
    private var busy = false                 // a move is gliding / being graded
    private var generation = 0               // bumped to cancel stale engine results
    private var viewPly: Int?                // looking back at an earlier move
    private var pre: (ply: Int, a: Engine.Analysis)?    // the coach's look at the position you're about to move in
    private var hintStep = 0
    private var lastOpening: String?
    private var resultSheet: UIView?

    init(game: Game, whiteBottom: Bool, coach: Bool = Settings.shared.coachOn) {
        self.game = game
        self.whiteBottom = whiteBottom
        self.coachOn = coach
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError() }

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
        for v in [topCard, bottomCard, boardView, moveStrip, bubble] as [UIView] { view.addSubview(v) }
        moveStrip.onSelect = { [weak self] ply in self?.jump(to: ply) }

        let undo = ToolButton("arrow.uturn.backward", "Undo") { [weak self] in self?.undoTapped() }
        hintButton = ToolButton("lightbulb", "Hint") { [weak self] in self?.hintTapped() }
        threatButton = ToolButton("exclamationmark.shield", "Threat") { [weak self] in self?.threatTapped() }
        let flip = ToolButton("arrow.up.arrow.down", "Flip") { [weak self] in self?.flipTapped() }
        for b in [undo, hintButton!, threatButton!, flip] { toolbar.addArrangedSubview(b) }
        toolbar.axis = .horizontal
        toolbar.distribution = .fillEqually
        view.addSubview(toolbar)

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
        let toolH: CGFloat = 50, cardH: CGFloat = 46, stripH: CGFloat = 34
        let minBubble: CGFloat = 54
        let maxBoard = H - top - toolH - 2 * cardH - stripH - minBubble
        let side = floor(min(W, maxBoard) / 8) * 8      // whole-point squares: crisp edges, no seams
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
        guard !started else { return }
        started = true
        if case .ongoing = game.result() {
            if game.humanToMove { prepareCoach() } else { startBotTurn() }
        } else { finish(game.result(), recorded: true) }
    }

    // MARK: Board delegate

    func boardCanSelect(_ square: Int) -> Bool {
        guard !gameOver, !botThinking, !busy, viewPly == nil, game.humanToMove else { return false }
        return game.position.board[square]?.color == game.sideToMove
    }

    func boardTargets(from square: Int) -> [Int] { game.targets(from: square) }

    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        guard !gameOver, !busy, game.humanToMove else { return }
        if game.isPromotion(from: from, to: to) {
            presentPromotion(color: game.sideToMove) { [weak self] kind in
                guard let self = self else { return }
                guard let kind = kind else { self.showLive(animated: true); return }
                self.humanMove(from: from, to: to, promo: kind)
            }
        } else {
            humanMove(from: from, to: to, promo: nil)
        }
    }

    // MARK: Moves

    private func humanMove(from: Int, to: Int, promo: Kind?) {
        let before = game.position.copy()
        guard let move = game.play(from: from, to: to, promo: promo) else { showLive(animated: true); return }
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
        let r = game.result()
        if case .ongoing = r {} else { busy = false; finish(r); return }

        guard coachOn else {
            busy = false
            if game.botLevel != nil { startBotTurn() } else { prepareCoach() }
            return
        }
        // The coach grades your move with a quick honest search of the new position (that same search is
        // the coach's preparation for whoever moves next). The bot's pause starts now, so this costs nothing.
        let ply = game.moveCount
        let gen = generation
        let started = Date()
        let after = game.position.copy()
        bubble.show(text: "Coach is looking at your move…", tone: .neutral, busy: true)
        EngineService.shared.run({ $0.analyse(after, timeMs: 450) }) { [weak self] a in
            guard let self = self, gen == self.generation, ply == self.game.moveCount else { return }
            self.busy = false
            let verdict = self.grade(move, before: before, after: a, ply: ply)
            if self.game.botLevel == nil { self.pre = (ply, a) }           // pass & play: ready for the next player
            if verdict.isBad && verdict != .inaccuracy {
                self.offerTakeBack(verdict, move: move, before: before, after: a)
            } else if self.game.botLevel != nil {
                self.startBotTurn(since: started)
            }
        }
    }

    /// Judge the move just played (ply = moves so far) and say so in the bubble. Returns the grade.
    @discardableResult
    private func grade(_ move: Move, before: Position, after: Engine.Analysis, ply: Int) -> Grade {
        let moverAfter = Coach.winPercent(-after.score)
        let isBook = Openings.lookup(game.position) != nil && ply <= 24
        guard let p = pre, p.ply == ply - 1 else {
            // No preparation (you moved instantly): judge from the result alone.
            if isBook { say(.book, move: move, before: before, best: nil, after: after); return .book }
            bubble.show(text: openingLine() ?? "\(before.san(move)) played.", tone: .neutral)
            return .good
        }
        let moverBefore = Coach.winPercent(p.a.score)
        let isBest = p.a.move == move
        let g = Coach.grade(before: moverBefore, after: moverAfter, isBest: isBest, isBook: isBook,
                            sacrifice: Coach.isSacrifice(move, in: before), onlyMove: false)
        say(g, move: move, before: before, best: p.a.move, after: after)
        return g
    }

    private func say(_ g: Grade, move: Move, before: Position, best: Move?, after: Engine.Analysis) {
        let san = before.san(move)
        let bestSan = best.map { before.san($0) } ?? ""
        boardView.setBadges([(move.to, g.badge, g.color)])
        let text: String
        switch g {
        case .brilliant: text = "Brilliant! \(san) is a real sacrifice — and it works."
        case .great: text = "Great move! \(san) was the only good option."
        case .best: text = "Best move. \(san) is exactly what I'd play."
        case .excellent: text = "Excellent. \(san) keeps everything under control."
        case .good: text = bestSan.isEmpty ? "Good move." : "Good move. \(bestSan) was a touch stronger."
        case .book: text = "Book move. " + (openingLine() ?? "A well-known opening move.")
        case .inaccuracy: text = bestSan.isEmpty ? "Inaccuracy." : "Inaccuracy — \(bestSan) was better."
        case .mistake, .blunder: text = "\(g.label): \(san)."
        }
        bubble.show(text: text, tone: g.isBad ? .warn : .good, grade: g)
    }

    /// A mistake or blunder: show what goes wrong and offer to take it back.
    private func offerTakeBack(_ g: Grade, move: Move, before: Position, after: Engine.Analysis) {
        let moverBefore = pre.map { Coach.winPercent($0.a.score) } ?? 50
        let why = Coach.whyBad(after: game.position, reply: after.move, replyScore: after.score,
                               moverWinBefore: moverBefore, moverWinAfter: Coach.winPercent(-after.score))
        var arrows: [Arrow] = []
        if let r = after.move { arrows.append(Arrow(from: r.from, to: r.to, color: Arrow.red)) }
        boardView.setArrows(arrows)
        let better = pre?.a.move.map { "Better was \(before.san($0))." } ?? ""
        Feedback.illegal.play()
        bubble.show(text: "\(g.label). \(why) \(better)", tone: .bad, grade: g,
                    actions: [("Take back", .primary, { [weak self] in self?.takeBack() }),
                              ("Keep playing", .secondary, { [weak self] in self?.keepPlaying() })])
    }

    private func takeBack() {
        boardView.setArrows([]); boardView.setBadges([])
        generation += 1
        game.undo()
        Store.save(game.saved(whiteBottom: whiteBottom, coach: coachOn))
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: true)
        refreshAfterMove(save: false)
        bubble.show(text: "Taken back. Have another look — the coach is ready with a hint.", tone: .neutral)
        prepareCoach()
    }

    private func keepPlaying() {
        boardView.setArrows([])
        updateBubbleIdle()
        if game.botLevel != nil { startBotTurn() } else { prepareCoach() }
    }

    /// Run the coach's search on the position you're about to move in (for grading, hints, threats).
    private func prepareCoach() {
        updateBubbleIdleIfQuiet()
        guard coachOn, !gameOver, game.humanToMove else { return }
        let ply = game.moveCount
        if let p = pre, p.ply == ply { return }
        let gen = generation
        let pos = game.position.copy()
        EngineService.shared.run({ $0.analyse(pos, timeMs: 600) }) { [weak self] a in
            guard let self = self, gen == self.generation, ply == self.game.moveCount else { return }
            self.pre = (ply, a)
        }
    }

    // MARK: Bot

    /// The bot's turn: search off the main thread, then wait out a calm "thinking" pause so the reply never
    /// snaps back instantly — 1–2.5 s on Normal, whatever the level.
    private func startBotTurn(since: Date = Date()) {
        guard !gameOver, let level = game.botLevel, !game.humanToMove else { return }
        botThinking = true
        refreshCards()
        let gen = generation
        let pos = game.position.copy()
        let legalCount = pos.legalMoves().count
        let target = thinkTime(level, forced: legalCount <= 1)
        EngineService.shared.run({ $0.bestMove(for: pos, level: level) }) { [weak self] mv in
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

    private func playBotMove(_ mv: Move) {
        guard game.play(mv) != nil else { return }
        if viewPly != nil { viewPly = nil; bubble.clearFeedback() }    // snap back to the live game
        busy = true
        boardView.setBadges([])
        playMoveFeedback()
        refreshCards()
        boardView.show(game.position.board, lastMove: lastMovePair(), check: checkSquare(), animated: true) { [weak self] in
            guard let self = self else { return }
            self.busy = false
            self.refreshAfterMove()
            let r = self.game.result()
            if case .ongoing = r { self.updateBubbleIdleIfQuiet(); self.prepareCoach() } else { self.finish(r) }
        }
    }

    private func playMoveFeedback() {
        if game.position.isCheck { Feedback.check.play() }
        else if game.history.last?.captured != nil { Feedback.capture.play() }
        else { Feedback.move.play() }
    }

    // MARK: After a move: cards, list, save (all after the glide)

    private func refreshAfterMove(save: Bool = true) {
        refreshCards()
        moveStrip.set(sans: game.sans, current: game.moveCount)
        refreshMenu()
        if save { Store.save(game.saved(whiteBottom: whiteBottom, coach: coachOn)) }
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
    }

    private func playerInfo(_ c: Color) -> (String, String, String, UIColor) {
        switch game.mode {
        case .passPlay:
            return (c == .white ? "White" : "Black", "Pass & play", c == .white ? "circle" : "circle.fill", Palette.text)
        case .bot(let level, let humanWhite):
            if c == (humanWhite ? .white : .black) { return ("You", c == .white ? "Playing White" : "Playing Black", "person.fill", Palette.accent) }
            return (level.botName, level.blurb, level.symbol, level.tint)
        }
    }

    // MARK: Bubble

    private func updateBubbleIdle() {
        if gameOver { bubble.show(text: game.result().description, tone: .neutral); return }
        if let line = openingLine() { bubble.show(text: line, tone: .neutral, symbol: "book.closed.fill"); return }
        let who: String
        switch game.mode {
        case .passPlay: who = game.sideToMove == .white ? "White to move." : "Black to move."
        case .bot: who = game.humanToMove ? "Your move." : "The bot is thinking…"
        }
        let extra = coachOn ? " Coach is on — tap Hint any time." : ""
        bubble.show(text: (game.position.isCheck ? "Check! " : "") + who + extra, tone: game.position.isCheck ? .warn : .neutral)
    }

    /// Only replace the bubble if it isn't showing coach feedback for the last move.
    private func updateBubbleIdleIfQuiet() { if !bubble.hasFeedback { updateBubbleIdle() } }

    private func openingLine() -> String? {
        if let o = Openings.lookup(game.position) { lastOpening = "\(o.eco) · \(o.name)" }
        return game.moveCount > 0 && game.moveCount <= 30 ? lastOpening : nil
    }

    // MARK: Controls

    private func undoTapped() {
        guard game.moveCount > 0, !busy else { return }
        if viewPly != nil { showLive(animated: true) }
        generation += 1
        botThinking = false
        if gameOver { gameOver = false; dismissResult() }
        game.undo()
        if case .bot = game.mode, !game.humanToMove, game.moveCount > 0 { game.undo() }
        hintStep = 0; pre = nil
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
        guard let p = pre, p.ply == ply, let m = p.a.move else {
            // Not prepared yet (coach off, or still thinking): look now.
            bubble.show(text: "Looking for a good move…", tone: .neutral, busy: true)
            let gen = generation
            let pos = game.position.copy()
            EngineService.shared.run({ $0.analyse(pos, timeMs: 700) }) { [weak self] a in
                guard let self = self, gen == self.generation, ply == self.game.moveCount else { return }
                self.pre = (ply, a)
                self.hintTapped()
            }
            return
        }
        hintStep += 1
        if hintStep == 1 {
            boardView.setMarks([m.from: Palette.gold.withAlphaComponent(0.55)])
            bubble.show(text: "Hint: " + Coach.nudge(m, in: game.position, score: p.a.score) + " Tap Hint again for the move.",
                        tone: .neutral, symbol: "lightbulb.fill")
        } else {
            boardView.setMarks([:])
            boardView.setArrows([Arrow(from: m.from, to: m.to, color: Arrow.green)])
            bubble.show(text: "Try " + Coach.describe(m, in: game.position, score: p.a.score) + ".", tone: .good, symbol: "lightbulb.fill")
            hintStep = 0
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
        EngineService.shared.run({ engine -> (Engine.Analysis, Engine.Analysis) in
            (engine.analyse(q, timeMs: 380), engine.analyse(pos, timeMs: 250, maxDepth: 4))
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
        Store.save(game.saved(whiteBottom: whiteBottom, coach: coachOn))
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
        items.append(UIAction(title: "New game", image: .sym("plus", 15)) { [weak self] _ in self?.navigationController?.popViewController(animated: true) })
        items.append(UIAction(title: coachOn ? "Turn coach off" : "Turn coach on", image: .sym("graduationcap", 15)) { [weak self] _ in
            guard let self = self else { return }
            self.coachOn.toggle()
            self.refreshMenu()
            self.bubble.clearFeedback()
            self.updateBubbleIdle()
            if self.coachOn { self.prepareCoach() }
        })
        if !gameOver, game.position.isThreefold || game.position.isFiftyMove {
            items.append(UIAction(title: "Claim draw", image: .sym("equal.circle", 15)) { [weak self] _ in self?.claimDraw() })
        }
        if case .bot = game.mode, !gameOver, game.moveCount > 0 {
            items.append(UIAction(title: "Resign", image: .sym("flag", 15), attributes: .destructive) { [weak self] _ in self?.resign() })
        }
        items.append(UIAction(title: "Settings", image: .sym("gearshape", 15)) { [weak self] _ in
            self?.navigationController?.pushViewController(SettingsVC(), animated: true)
        })
        navigationItem.rightBarButtonItem?.menu = UIMenu(children: items)
    }

    private func resign() {
        guard case .bot(_, let humanWhite) = game.mode else { return }
        generation += 1; botThinking = false
        finish(.checkmate(winner: humanWhite ? .black : .white), resigned: true)
    }

    private func claimDraw() {
        generation += 1; botThinking = false
        finish(.threefold)
    }

    // MARK: End of the game

    private func finish(_ r: Position.Result, resigned: Bool = false, recorded: Bool = false) {
        gameOver = true
        botThinking = false
        refreshCards(); refreshMenu()
        hintButton.set(symbol: "chart.line.uptrend.xyaxis", title: "Review")
        threatButton.isEnabled = false
        Store.save(nil)
        let (title, subtitle, symbol, tint) = resultWords(r, resigned: resigned)
        bubble.show(text: subtitle, tone: .neutral, symbol: "flag.checkered")
        if !recorded {
            recordStats(r)
            let res: String
            switch r { case .checkmate(let w): res = w == .white ? "1-0" : "0-1"; default: res = "1/2-1/2" }
            var humanWhite = true
            if case .bot(_, let hw) = game.mode { humanWhite = hw }
            Store.recordGame(GameRecord(date: Date(), mode: game.botLevel == nil ? "pass" : "bot", level: game.botLevel?.rawValue,
                                        humanWhite: humanWhite, moves: game.ucis, result: res, summary: subtitle))
            if case .checkmate = r { Feedback.win.play() }
        }
        showResult(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
    }

    private func resultWords(_ r: Position.Result, resigned: Bool) -> (String, String, String, UIColor) {
        let desc = resigned ? "You resigned." : r.description
        switch game.mode {
        case .passPlay:
            if case .checkmate(let w) = r { return ("\(w == .white ? "White" : "Black") wins", desc, "crown.fill", Palette.gold) }
            return ("Draw", desc, "equal.circle.fill", Palette.subtext)
        case .bot(_, let humanWhite):
            let me: Color = humanWhite ? .white : .black
            if case .checkmate(let w) = r {
                return w == me ? ("You won!", desc, "crown.fill", Palette.gold) : ("You lost", desc, "flag.fill", Palette.danger)
            }
            return ("Draw", desc, "equal.circle.fill", Palette.subtext)
        }
    }

    private func showResult(title: String, subtitle: String, symbol: String, tint: UIColor) {
        dismissResult()
        let host = UIView(frame: view.bounds)
        let dim = UIControl(frame: host.bounds)
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        dim.addAction(UIAction { [weak self] _ in self?.dismissResult() }, for: .touchUpInside)
        dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(dim)

        let card = UIView()
        card.backgroundColor = Palette.card
        card.roundCorners(24)
        card.layer.borderWidth = 1; card.layer.borderColor = Palette.stroke.cgColor
        host.addSubview(card)

        let badge = UIView(); badge.backgroundColor = tint.withAlphaComponent(0.16); badge.roundCorners(30)
        let icon = UIImageView(image: .sym(symbol, 28, .bold)); icon.tintColor = tint; icon.contentMode = .center
        let t = UILabel(); t.text = title; t.font = .sf(26, .bold); t.textColor = Palette.text; t.textAlignment = .center
        let s = UILabel(); s.text = subtitle; s.font = .sf(15, .regular); s.textColor = Palette.subtext; s.textAlignment = .center; s.numberOfLines = 2
        let review = Pill("Game Review", symbol: "chart.line.uptrend.xyaxis", style: .primary) { [weak self] in self?.openReview() }
        let again = Pill("Rematch", symbol: "arrow.clockwise") { [weak self] in self?.rematch() }
        let home = Pill("Home", symbol: "house") { [weak self] in self?.navigationController?.popViewController(animated: true) }
        for v in [badge, icon, t, s, review, again, home] as [UIView] { card.addSubview(v) }

        let w = min(330, view.bounds.width - 40)
        card.frame = CGRect(x: (view.bounds.width - w) / 2, y: 0, width: w, height: 300)
        card.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        badge.frame = CGRect(x: (w - 60) / 2, y: 22, width: 60, height: 60); icon.frame = badge.frame
        t.frame = CGRect(x: 16, y: 92, width: w - 32, height: 32)
        s.frame = CGRect(x: 16, y: 124, width: w - 32, height: 40)
        review.frame = CGRect(x: 18, y: 176, width: w - 36, height: 48)
        let half = (w - 36 - 10) / 2
        again.frame = CGRect(x: 18, y: 234, width: half, height: 46)
        home.frame = CGRect(x: 18 + half + 10, y: 234, width: half, height: 46)

        host.alpha = 0
        card.transform = CGAffineTransform(scaleX: 0.88, y: 0.88)
        view.addSubview(host)
        resultSheet = host
        UIView.animate(withDuration: 0.4, delay: 0.15, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.5, options: []) {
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
        navigationController?.pushViewController(ReviewVC(startFEN: game.startFEN, moves: game.moves, humanWhite: humanWhite), animated: true)
    }

    private func rematch() {
        let fresh: Game
        var wb = whiteBottom
        switch game.mode {
        case .passPlay: fresh = Game(mode: .passPlay); wb = true
        case .bot(let level, let humanWhite):
            fresh = Game(mode: .bot(level: level, humanWhite: !humanWhite)); wb = !humanWhite   // swap colours
        }
        let vc = GameVC(game: fresh, whiteBottom: wb, coach: coachOn)
        if var stack = navigationController?.viewControllers { stack.removeLast(); stack.append(vc); navigationController?.setViewControllers(stack, animated: true) }
    }

    private func recordStats(_ r: Position.Result) {
        switch game.mode {
        case .passPlay:
            Store.recordPassPlay()
        case .bot(let level, let humanWhite):
            let humanColor: Color = humanWhite ? .white : .black
            var outcome = 2
            if case .checkmate(let winner) = r { outcome = winner == humanColor ? 0 : 1 }
            Store.recordBot(level: level.rawValue, outcome: outcome)
        }
    }

    // MARK: Helpers

    private func modeTitle() -> String {
        switch game.mode {
        case .passPlay: return "Pass & Play"
        case .bot(let level, _): return "vs \(level.botName)"
        }
    }

    private func lastMovePair() -> (Int, Int)? { game.history.last.map { ($0.move.from, $0.move.to) } }
    private func checkSquare() -> Int? { game.position.isCheck ? game.position.kingSquare[game.sideToMove.rawValue] : nil }

    // MARK: Promotion

    private func presentPromotion(color: Color, completion: @escaping (Kind?) -> Void) {
        let overlay = UIView(frame: view.bounds)
        overlay.alpha = 0
        let dimmer = UIControl(frame: overlay.bounds)
        dimmer.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        dimmer.addAction(UIAction { [weak self] _ in self?.dismissOverlay(overlay); completion(nil) }, for: .touchUpInside)
        overlay.addSubview(dimmer)

        let card = UIView()
        card.backgroundColor = Palette.card
        card.roundCorners(20)
        card.layer.borderWidth = 1; card.layer.borderColor = Palette.stroke.cgColor
        overlay.addSubview(card)
        let title = UILabel()
        title.text = "Promote to"
        title.textColor = Palette.text
        title.font = .sf(17, .semibold)
        title.textAlignment = .center
        card.addSubview(title)

        let cardW: CGFloat = min(320, view.bounds.width - 40)
        let cellW = (cardW - 24 - 30) / 4
        for (i, k) in [Kind.queen, .rook, .bishop, .knight].enumerated() {
            let b = PressControl()
            b.backgroundColor = Palette.card2
            b.roundCorners(14)
            let iv = UIImageView(image: Pieces.image(for: Piece(color: color, kind: k), cell: cellW - 8))
            iv.frame = CGRect(x: 4, y: 4, width: cellW - 8, height: cellW - 8)
            b.addSubview(iv)
            b.frame = CGRect(x: 12 + CGFloat(i) * (cellW + 10), y: 50, width: cellW, height: cellW)
            b.addAction(UIAction { [weak self] _ in self?.dismissOverlay(overlay); completion(k) }, for: .touchUpInside)
            card.addSubview(b)
        }
        card.frame = CGRect(x: (view.bounds.width - cardW) / 2, y: 0, width: cardW, height: 62 + cellW)
        card.center = boardView.center
        title.frame = CGRect(x: 12, y: 14, width: cardW - 24, height: 24)
        view.addSubview(overlay)
        UIView.animate(withDuration: 0.18) { overlay.alpha = 1 }
    }

    private func dismissOverlay(_ overlay: UIView) {
        UIView.animate(withDuration: 0.15, animations: { overlay.alpha = 0 }) { _ in overlay.removeFromSuperview() }
    }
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

// Describe a game result in words (used by the status line and the end card).
extension Position.Result {
    var description: String {
        switch self {
        case .ongoing: return ""
        case .checkmate(let w): return "Checkmate — \(w == .white ? "White" : "Black") wins."
        case .stalemate: return "Stalemate — it's a draw."
        case .threefold: return "Draw by repetition."
        case .fiftyMove: return "Draw by the fifty-move rule."
        case .insufficient: return "Draw — not enough material to mate."
        }
    }
}
