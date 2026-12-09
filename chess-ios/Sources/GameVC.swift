// The game screen: the board with a status line, captured-piece strips with the material score, a move
// list, and the controls (undo, hint, flip). It drives one Game, runs the bot on a background thread so
// the board never freezes on the 6s, asks which piece to promote to, and handles the end of the game.

import UIKit

final class GameVC: UIViewController, BoardViewDelegate {

    private let game: Game
    private var whiteBottom: Bool
    // Engine is heavy (a transposition table of a few MB). Build it only when a bot or a hint first
    // needs it, so a pass-and-play game never pays for it. All engine work runs on one serial queue so
    // the shared engine is never entered from two threads at once (a stale search simply finishes first).
    private lazy var engine = Engine()
    private let engineQueue = DispatchQueue(label: "yrs.chess.engine", qos: .userInitiated)

    private let boardView = BoardView()
    private let boardShadow = UIView()
    private let statusLabel = UILabel()
    private let topStrip = UIStackView()
    private let bottomStrip = UIStackView()
    private let moveScroll = UIScrollView()
    private let moveLabel = UILabel()
    private var controls = UIStackView()

    private var botThinking = false
    private var hintBusy = false
    private var gameOver = false
    private var generation = 0          // bumped to cancel stale bot/hint results
    private var banner: UIView?

    init(game: Game, whiteBottom: Bool) {
        self.game = game
        self.whiteBottom = whiteBottom
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        title = modeTitle()

        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), style: .plain, target: nil, action: nil)
        navigationItem.rightBarButtonItem?.menu = buildMenu()

        statusLabel.font = .rounded(16, .semibold)
        statusLabel.textColor = Palette.text
        statusLabel.textAlignment = .center
        view.addSubview(statusLabel)

        // Behind the board (and behind the strips, so it never darkens the player bars).
        boardShadow.backgroundColor = .clear
        boardShadow.layer.shadowColor = UIColor.black.cgColor
        boardShadow.layer.shadowOpacity = 0.45
        boardShadow.layer.shadowRadius = 16
        boardShadow.layer.shadowOffset = CGSize(width: 0, height: 8)
        view.addSubview(boardShadow)

        for s in [topStrip, bottomStrip] { s.axis = .horizontal; s.alignment = .center; s.spacing = 2; view.addSubview(s) }

        boardView.delegate = self
        boardView.whiteBottom = whiteBottom
        view.addSubview(boardView)

        moveLabel.font = .rounded(14, .regular)
        moveLabel.textColor = Palette.subtext
        moveScroll.showsHorizontalScrollIndicator = false
        moveScroll.addSubview(moveLabel)
        view.addSubview(moveScroll)

        controls = UIStackView(arrangedSubviews: [
            makeControl("arrow.uturn.backward", "Undo", #selector(undoTapped)),
            makeControl("lightbulb", "Hint", #selector(hintTapped)),
            makeControl("arrow.up.arrow.down", "Flip", #selector(flipTapped)),
        ])
        controls.axis = .horizontal
        controls.distribution = .fillEqually
        view.addSubview(controls)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let W = view.bounds.width, H = view.bounds.height
        let safeTop = view.safeAreaInsets.top, safeBottom = view.safeAreaInsets.bottom

        var y = safeTop + 6
        statusLabel.frame = CGRect(x: 16, y: y, width: W - 32, height: 24); y += 28
        topStrip.frame = CGRect(x: 16, y: y, width: W - 32, height: 18); y += 22

        let controlsH: CGFloat = 60
        let controlsY = H - safeBottom - controlsH - 4
        let reserve: CGFloat = 18 + 6 + 24 + 10        // bottom strip + gap + move list + gap
        let maxBoardBottom = controlsY - reserve
        let boardSize = max(0, min(W - 12, maxBoardBottom - y))
        let boardX = (W - boardSize) / 2
        boardView.frame = CGRect(x: boardX, y: y, width: boardSize, height: boardSize)
        boardShadow.frame = boardView.frame
        if boardSize > 0 { boardShadow.layer.shadowPath = UIBezierPath(roundedRect: boardShadow.bounds, cornerRadius: 8).cgPath }

        bottomStrip.frame = CGRect(x: 16, y: boardView.frame.maxY + 4, width: W - 32, height: 18)
        moveScroll.frame = CGRect(x: 0, y: bottomStrip.frame.maxY + 6, width: W, height: 24)
        controls.frame = CGRect(x: 0, y: controlsY, width: W, height: controlsH)

        if boardSize > 0 { Pieces.preload(cell: boardSize / 8) }
        layoutMoveLabel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        boardView.theme = Settings.shared.theme        // pick up theme / coordinate changes from Settings
        boardView.showCoords = Settings.shared.coordsOn
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refreshBoard(animating: nil)
        updateStatus(); updateStrips(); updateMoveList()
        triggerBotIfNeeded()        // in case the bot plays first (you chose Black)
    }

    // MARK: Board delegate

    func boardCanSelect(_ square: Int) -> Bool {
        guard !gameOver, !botThinking, game.humanToMove else { return false }
        return game.position.board[square]?.color == game.sideToMove
    }

    func boardTargets(from square: Int) -> [Int] { game.targets(from: square) }

    func boardMove(from: Int, to: Int, wasDrag: Bool) {
        guard !gameOver, game.humanToMove else { return }
        if game.isPromotion(from: from, to: to) {
            presentPromotion(color: game.sideToMove) { [weak self] kind in
                guard let self = self else { return }
                guard let kind = kind else { self.refreshBoard(animating: nil); return }   // cancelled
                self.humanMove(from: from, to: to, promo: kind, animated: !wasDrag)
            }
        } else {
            humanMove(from: from, to: to, promo: nil, animated: !wasDrag)
        }
    }

    // MARK: Making moves

    private func humanMove(from: Int, to: Int, promo: Kind?, animated: Bool) {
        guard let move = game.play(from: from, to: to, promo: promo) else { refreshBoard(animating: nil); return }
        afterMove(move, animated: animated)
    }

    private func afterMove(_ move: Move, animated: Bool) {
        refreshBoard(animating: animated ? move : nil)
        updateStrips(); updateMoveList()
        // Feedback: check > capture > move.
        if game.position.isCheck { Feedback.check.play() }
        else if game.history.last?.captured != nil { Feedback.capture.play() }
        else { Feedback.move.play() }
        Store.save(game.saved(whiteBottom: whiteBottom))
        checkEndOrContinue()
    }

    private func checkEndOrContinue() {
        let r = game.result()
        if case .ongoing = r {
            updateStatus()
            triggerBotIfNeeded()
        } else {
            gameOver = true
            Store.save(nil)
            recordStats(r)
            updateStatus()
            Feedback.win.play()
            showBanner(resultText(r))
        }
    }

    private func triggerBotIfNeeded() {
        guard !gameOver, case .bot(let level, _) = game.mode, !game.humanToMove else { return }
        botThinking = true
        updateStatus()
        let gen = generation
        let snapshot = game.position.copy()
        engineQueue.async { [weak self] in
            guard let self = self else { return }
            let mv = self.engine.bestMove(for: snapshot, level: level)
            DispatchQueue.main.async {
                guard gen == self.generation, self.botThinking else { return }    // undone / new game
                self.botThinking = false
                guard let mv = mv else { self.updateStatus(); return }
                _ = self.game.play(mv)
                self.afterMove(mv, animated: true)
            }
        }
    }

    // MARK: Controls

    @objc private func undoTapped() {
        guard game.moveCount > 0 else { return }
        generation += 1                      // cancel any in-flight bot/hint
        botThinking = false
        gameOver = false
        removeBanner()
        game.undo()
        if case .bot = game.mode, !game.humanToMove, game.moveCount > 0 { game.undo() }
        refreshBoard(animating: nil)
        updateStatus(); updateStrips(); updateMoveList()
        Store.save(game.saved(whiteBottom: whiteBottom))
        triggerBotIfNeeded()
    }

    @objc private func hintTapped() {
        guard !gameOver, !botThinking, !hintBusy, game.humanToMove else { return }
        hintBusy = true
        statusLabel.text = "Thinking of a hint…"
        let snapshot = game.position.copy()
        let gen = generation
        engineQueue.async { [weak self] in
            guard let self = self else { return }
            let mv = self.engine.hint(for: snapshot)
            DispatchQueue.main.async {
                self.hintBusy = false
                guard gen == self.generation, !self.gameOver else { self.updateStatus(); return }
                self.updateStatus()
                if let mv = mv {
                    self.boardView.setSelection(mv.from, targets: [mv.to])
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
                        self?.boardView.setSelection(nil, targets: [])
                    }
                }
            }
        }
    }

    @objc private func flipTapped() {
        whiteBottom.toggle()
        boardView.whiteBottom = whiteBottom
        updateStrips()
        Store.save(game.saved(whiteBottom: whiteBottom))
    }

    // MARK: Menu

    private func buildMenu() -> UIMenu {
        var items: [UIMenuElement] = []
        items.append(UIAction(title: "New game", image: UIImage(systemName: "plus.circle")) { [weak self] _ in self?.newGame() })
        if case .bot = game.mode, !gameOver {
            items.append(UIAction(title: "Resign", image: UIImage(systemName: "flag"), attributes: .destructive) { [weak self] _ in self?.resign() })
        }
        if !gameOver, game.position.isThreefold || game.position.isFiftyMove {
            items.append(UIAction(title: "Claim draw", image: UIImage(systemName: "equal.circle")) { [weak self] _ in self?.claimDraw() })
        }
        items.append(UIAction(title: "Settings", image: UIImage(systemName: "gearshape")) { [weak self] _ in
            self?.navigationController?.pushViewController(SettingsVC(), animated: true)
        })
        return UIMenu(children: items)
    }

    private func refreshMenu() { navigationItem.rightBarButtonItem?.menu = buildMenu() }

    private func newGame() {
        navigationController?.popViewController(animated: true)
    }

    private func resign() {
        guard case .bot(let level, _) = game.mode else { return }
        gameOver = true
        generation += 1; botThinking = false
        Store.save(nil)
        Store.recordBot(level: level.rawValue, outcome: 1)   // a loss
        updateStatus()
        showBanner("You resigned")
    }

    private func claimDraw() {
        gameOver = true
        generation += 1; botThinking = false
        Store.save(nil)
        recordStats(.threefold)
        updateStatus()
        showBanner("Draw claimed")
    }

    // MARK: Status / strips / move list

    private func modeTitle() -> String {
        switch game.mode {
        case .passPlay: return "Pass & Play"
        case .bot(let level, _): return "vs \(level.label) bot"
        }
    }

    private func updateStatus() {
        if gameOver {
            statusLabel.text = game.result().description
        } else if botThinking {
            statusLabel.text = "Bot is thinking…"
        } else {
            let who = game.sideToMove == .white ? "White" : "Black"
            statusLabel.text = game.position.isCheck ? "\(who) to move — Check!" : "\(who) to move"
        }
        refreshMenu()
    }

    private func refreshBoard(animating: Move?) {
        let check = game.position.isCheck ? game.position.kingSquare[game.sideToMove.rawValue] : nil
        let last = game.history.last.map { ($0.move.from, $0.move.to) }
        boardView.update(board: game.position.board, lastMove: last, check: check, animating: animating)
    }

    private func updateStrips() {
        let cap = game.captured()
        // Top strip shows what the top player captured (the bottom colour's lost pieces); bottom strip the reverse.
        let bottomColor: Color = whiteBottom ? .white : .black
        let topColor = bottomColor.other
        // pieces the top player captured = bottomColor's lost pieces
        let topLost = bottomColor == .white ? cap.whiteLost : cap.blackLost
        let bottomLost = topColor == .white ? cap.whiteLost : cap.blackLost
        let adv = cap.materialForWhite
        let whiteAdv = adv                    // + = white ahead
        let topAdv = (topColor == .white) ? whiteAdv : -whiteAdv
        let bottomAdv = (bottomColor == .white) ? whiteAdv : -whiteAdv
        populate(topStrip, name: playerName(topColor), lost: topLost, lostColor: bottomColor, advantage: topAdv)
        populate(bottomStrip, name: playerName(bottomColor), lost: bottomLost, lostColor: topColor, advantage: bottomAdv)
    }

    /// Who sits on a given colour: the two names in pass & play, or "You" vs "<level> bot".
    private func playerName(_ color: Color) -> String {
        switch game.mode {
        case .passPlay: return color == .white ? "White" : "Black"
        case .bot(let level, let humanWhite):
            return color == (humanWhite ? .white : .black) ? "You" : "\(level.label) bot"
        }
    }

    private func populate(_ strip: UIStackView, name: String, lost: [Kind: Int], lostColor: Color, advantage: Int) {
        strip.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let nameL = UILabel()
        nameL.text = name
        nameL.font = .rounded(13, .semibold)
        nameL.textColor = Palette.text
        nameL.setContentHuggingPriority(.required, for: .horizontal)
        nameL.setContentCompressionResistancePriority(.required, for: .horizontal)
        strip.addArrangedSubview(nameL)
        strip.setCustomSpacing(8, after: nameL)

        for k in [Kind.queen, .rook, .bishop, .knight, .pawn] {
            for _ in 0..<(lost[k] ?? 0) {
                let iv = UIImageView(image: Pieces.image(for: Piece(color: lostColor, kind: k), cell: 18))
                iv.contentMode = .scaleAspectFit                       // never distort a piece, even if squeezed
                iv.translatesAutoresizingMaskIntoConstraints = false
                iv.setContentHuggingPriority(.required, for: .horizontal)
                iv.widthAnchor.constraint(equalToConstant: 15).isActive = true
                iv.heightAnchor.constraint(equalToConstant: 18).isActive = true
                strip.addArrangedSubview(iv)
            }
        }
        if advantage > 0 {
            let lbl = UILabel()
            lbl.text = "  +\(advantage)"
            lbl.textColor = Palette.subtext
            lbl.font = .rounded(13, .semibold)
            lbl.setContentHuggingPriority(.required, for: .horizontal)
            strip.addArrangedSubview(lbl)
        }
        // A flexible trailing spacer absorbs the leftover width, so the name and a handful of pieces stay
        // packed at the leading edge at their true size instead of being stretched across the strip.
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        strip.addArrangedSubview(spacer)
    }

    private func updateMoveList() {
        var parts: [String] = []
        for (i, san) in game.sans.enumerated() {
            if i % 2 == 0 { parts.append("\(i / 2 + 1). \(san)") } else { parts.append(san) }
        }
        moveLabel.text = parts.joined(separator: "  ")
        layoutMoveLabel()
        // scroll to the latest move
        let maxX = max(0, moveScroll.contentSize.width - moveScroll.bounds.width)
        if maxX > 0 { moveScroll.setContentOffset(CGPoint(x: maxX, y: 0), animated: true) }
    }

    private func layoutMoveLabel() {
        moveLabel.sizeToFit()
        let w = max(moveLabel.frame.width + 32, moveScroll.bounds.width)
        moveLabel.frame = CGRect(x: 16, y: 0, width: moveLabel.frame.width, height: moveScroll.bounds.height)
        moveScroll.contentSize = CGSize(width: w, height: moveScroll.bounds.height)
    }

    // MARK: Promotion overlay

    private func presentPromotion(color: Color, completion: @escaping (Kind?) -> Void) {
        let overlay = UIView(frame: view.bounds)
        overlay.alpha = 0

        // Tapping outside the card cancels.
        let dimmer = UIButton(type: .custom)
        dimmer.frame = overlay.bounds
        dimmer.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        dimmer.addAction(UIAction { [weak self] _ in self?.dismissPromotion(overlay); completion(nil) }, for: .touchUpInside)
        overlay.addSubview(dimmer)

        let card = UIView()
        card.backgroundColor = Palette.panel
        card.layer.cornerRadius = 16
        card.layer.cornerCurve = .continuous
        overlay.addSubview(card)

        let title = UILabel()
        title.text = "Promote to"
        title.textColor = Palette.text
        title.font = .rounded(15, .semibold)
        title.textAlignment = .center
        card.addSubview(title)

        let row = UIStackView()
        row.axis = .horizontal; row.distribution = .fillEqually; row.spacing = 8
        card.addSubview(row)

        let kinds: [Kind] = [.queen, .rook, .bishop, .knight]
        for k in kinds {
            let b = UIButton(type: .system)
            b.setImage(Pieces.image(for: Piece(color: color, kind: k), cell: 44).withRenderingMode(.alwaysOriginal), for: .normal)
            b.backgroundColor = UIColor.white.withAlphaComponent(0.06)
            b.layer.cornerRadius = 10
            b.tag = k.rawValue
            b.addAction(UIAction { [weak self] _ in self?.dismissPromotion(overlay); completion(k) }, for: .touchUpInside)
            row.addArrangedSubview(b)
        }

        let cardW: CGFloat = min(300, view.bounds.width - 48)
        let cellW = (cardW - 24 - 24) / 4
        card.frame = CGRect(x: (view.bounds.width - cardW) / 2, y: 0, width: cardW, height: 44 + cellW + 24)
        card.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        title.frame = CGRect(x: 12, y: 12, width: cardW - 24, height: 22)
        row.frame = CGRect(x: 12, y: 42, width: cardW - 24, height: cellW)

        view.addSubview(overlay)
        UIView.animate(withDuration: 0.15) { overlay.alpha = 1 }
    }

    private func dismissPromotion(_ overlay: UIView) {
        UIView.animate(withDuration: 0.15, animations: { overlay.alpha = 0 }) { _ in overlay.removeFromSuperview() }
    }

    // MARK: Result banner

    private func showBanner(_ text: String) {
        removeBanner()
        let b = UIView()
        b.backgroundColor = Palette.panel
        b.layer.cornerRadius = 14
        b.layer.cornerCurve = .continuous
        b.layer.borderWidth = 1
        b.layer.borderColor = UIColor.white.withAlphaComponent(0.08).cgColor

        let label = UILabel()
        label.text = text
        label.textColor = Palette.text
        label.font = .rounded(18, .bold)
        label.textAlignment = .center
        label.numberOfLines = 2
        b.addSubview(label)

        let rematch = pill("Rematch", filled: true, action: #selector(rematch))
        let menu = pill("Menu", filled: false, action: #selector(backToMenu))
        b.addSubview(rematch); b.addSubview(menu)

        let bw = min(300, view.bounds.width - 48)
        b.frame = CGRect(x: 0, y: 0, width: bw, height: 128)
        b.center = CGPoint(x: boardView.center.x, y: boardView.center.y)
        label.frame = CGRect(x: 14, y: 14, width: bw - 28, height: 44)
        let pw = (bw - 14 - 14 - 10) / 2
        rematch.frame = CGRect(x: 14, y: 70, width: pw, height: 42)
        menu.frame = CGRect(x: 14 + pw + 10, y: 70, width: pw, height: 42)

        b.alpha = 0; b.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        view.addSubview(b); banner = b
        UIView.animate(withDuration: 0.2) { b.alpha = 1; b.transform = .identity }
    }

    private func removeBanner() { banner?.removeFromSuperview(); banner = nil }

    private func pill(_ title: String, filled: Bool, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.titleLabel?.font = .rounded(16, .semibold)
        btn.setTitleColor(filled ? .black : Palette.text, for: .normal)
        btn.backgroundColor = filled ? Palette.accent : UIColor.white.withAlphaComponent(0.08)
        btn.layer.cornerRadius = 10
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }

    @objc private func rematch() {
        let fresh: Game
        switch game.mode {
        case .passPlay: fresh = Game(mode: .passPlay)
        case .bot(let level, let humanWhite): fresh = Game(mode: .bot(level: level, humanWhite: humanWhite))
        }
        let vc = GameVC(game: fresh, whiteBottom: whiteBottom)
        if var stack = navigationController?.viewControllers { stack.removeLast(); stack.append(vc); navigationController?.setViewControllers(stack, animated: true) }
    }

    @objc private func backToMenu() { navigationController?.popViewController(animated: true) }

    private func recordStats(_ r: Position.Result) {
        switch game.mode {
        case .passPlay:
            Store.recordPassPlay()
        case .bot(let level, let humanWhite):
            let humanColor: Color = humanWhite ? .white : .black
            let outcome: Int
            switch r {
            case .checkmate(let winner): outcome = (winner == humanColor) ? 0 : 1
            default: outcome = 2
            }
            Store.recordBot(level: level.rawValue, outcome: outcome)
        }
    }

    private func resultText(_ r: Position.Result) -> String { r.description }

    // MARK: Small builders

    private func makeControl(_ systemName: String, _ title: String, _ action: Selector) -> UIButton {
        var cfg = UIButton.Configuration.plain()
        cfg.image = UIImage(systemName: systemName)
        cfg.title = title
        cfg.imagePlacement = .top
        cfg.imagePadding = 4
        cfg.baseForegroundColor = Palette.text
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { var o = $0; o.font = .rounded(12, .medium); return o }
        let b = UIButton(configuration: cfg)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }
}

// Describe a game result in words (used by the status line and the end banner).
extension Position.Result {
    var description: String {
        switch self {
        case .ongoing: return ""
        case .checkmate(let w): return "Checkmate — \(w == .white ? "White" : "Black") wins"
        case .stalemate: return "Stalemate — draw"
        case .threefold: return "Draw — repetition"
        case .fiftyMove: return "Draw — fifty-move rule"
        case .insufficient: return "Draw — not enough material"
        }
    }
}
