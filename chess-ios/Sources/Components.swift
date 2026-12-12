// Reusable pieces of the game, lesson, puzzle and review screens: player cards, the move list, the coach
// bubble, the toolbar buttons, and a few card/row building blocks. Frame-based layout throughout (cheap
// on the 6s), SF Pro type, and colours from Palette so AMOLED black works everywhere.

import UIKit

// MARK: - Toolbar button (icon over a small title)

final class ToolButton: PressControl {
    private let icon = UIImageView()
    private let title = UILabel()
    private let action: () -> Void

    init(_ symbol: String, _ text: String, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        icon.contentMode = .center
        icon.tintColor = Palette.text
        title.font = .sf(12, .medium)
        title.textColor = Palette.subtext
        title.textAlignment = .center
        addSubview(icon); addSubview(title)
        set(symbol: symbol, title: text)
        addTarget(self, action: #selector(fire), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(symbol: String, title t: String) { icon.image = .sym(symbol, 19, .medium); title.text = t }
    override var isEnabled: Bool { didSet { alpha = isEnabled ? 1 : 0.35 } }
    @objc private func fire() { action() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if (title.text ?? "").isEmpty {
            icon.frame = bounds   // icon-only buttons (lesson playback) sit in the middle
        } else {
            icon.frame = CGRect(x: 0, y: 5, width: bounds.width, height: 24)
        }
        title.frame = CGRect(x: 0, y: 30, width: bounds.width, height: 14)
    }
}

// MARK: - Player card

final class PlayerCard: UIView {
    private let avatar = UIView()
    private let avatarIcon = UIImageView()
    private let nameL = UILabel()
    private let subL = UILabel()
    private let capturedIV = UIImageView()
    private let advL = UILabel()
    private let dots = ThinkingDots()
    private let clock = UILabel()
    private var capturedKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        avatar.roundCorners(10)
        avatarIcon.contentMode = .center
        avatar.addSubview(avatarIcon)
        nameL.font = .sf(15, .semibold); nameL.textColor = Palette.text
        subL.font = .sf(12, .regular); subL.textColor = Palette.subtext
        advL.font = .sfNum(12, .semibold); advL.textColor = Palette.subtext
        capturedIV.contentMode = .left
        clock.font = .sfNum(17, .semibold); clock.textAlignment = .center
        clock.layer.cornerRadius = 8; clock.layer.masksToBounds = true
        clock.isHidden = true
        for v in [avatar, nameL, subL, capturedIV, advL, dots, clock] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(name: String, sub: String, symbol: String, tint: UIColor, pieceColor: Color,
                   captured: [Kind: Int], capturedColor: Color, advantage: Int, active: Bool, thinking: Bool) {
        nameL.text = name
        avatar.backgroundColor = tint.withAlphaComponent(0.18)
        avatarIcon.image = .sym(symbol, 15, .bold)
        avatarIcon.tintColor = tint
        avatar.layer.borderWidth = active ? 2 : 0
        avatar.layer.borderColor = Palette.accent.cgColor
        let key = Kind.allCases.map { "\(captured[$0] ?? 0)" }.joined() + "\(capturedColor.rawValue)"
        if key != capturedKey {
            capturedKey = key
            capturedIV.image = CapturedRenderer.image(captured, color: capturedColor, height: 16)
        }
        let hasCaptures = captured.values.reduce(0, +) > 0
        subL.text = sub
        subL.isHidden = hasCaptures
        capturedIV.isHidden = !hasCaptures
        advL.text = advantage > 0 ? "+\(advantage)" : ""
        dots.isHidden = !thinking
        if thinking { dots.start() } else { dots.stop() }
        setNeedsLayout()
    }

    /// The chess clock on the right of the card (nil = untimed game, hidden).
    func setClock(_ seconds: Double?, running: Bool, low: Bool) {
        guard let t = seconds else { clock.isHidden = true; setNeedsLayout(); return }
        clock.isHidden = false
        let text = GameClock.format(t)
        if clock.text != text { clock.text = text }
        clock.backgroundColor = running ? (low ? Palette.danger : Palette.text) : Palette.card2
        clock.textColor = running ? (low ? .white : Palette.bg) : (low ? Palette.danger : Palette.subtext)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        avatar.frame = CGRect(x: 12, y: (h - 34) / 2, width: 34, height: 34)
        avatarIcon.frame = avatar.bounds
        let x: CGFloat = 56
        let clockW: CGFloat = clock.isHidden ? 0 : 76
        if !clock.isHidden { clock.frame = CGRect(x: bounds.width - 12 - clockW, y: (h - 32) / 2, width: clockW, height: 32) }
        let right = bounds.width - 12 - clockW - (clock.isHidden ? 0 : 8)
        dots.frame = CGRect(x: right - 40, y: (h - 20) / 2, width: 40, height: 20)
        let textW = max(40, right - 48 - x)
        nameL.frame = CGRect(x: x, y: h / 2 - 18, width: textW, height: 19)
        subL.frame = CGRect(x: x, y: h / 2 + 2, width: textW, height: 15)
        let cw = min(capturedIV.image?.size.width ?? 0, max(0, textW - 30))
        capturedIV.frame = CGRect(x: x, y: h / 2 + 1, width: cw, height: 16)
        advL.frame = CGRect(x: x + cw + 4, y: h / 2 + 1, width: 40, height: 16)
    }
}

/// Three pulsing dots ("thinking…"), driven by Core Animation so the main thread does nothing.
final class ThinkingDots: UIView {
    private var dotLayers: [CALayer] = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Palette.card2
        for _ in 0..<3 {
            let l = CALayer(); l.backgroundColor = Palette.text.cgColor; l.cornerRadius = 3
            layer.addSublayer(l); dotLayers.append(l)
        }
        isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        for (i, l) in dotLayers.enumerated() { l.frame = CGRect(x: 8 + CGFloat(i) * 9, y: bounds.midY - 3, width: 6, height: 6) }
    }
    func start() {
        for (i, l) in dotLayers.enumerated() where l.animation(forKey: "pulse") == nil {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0.25; a.toValue = 1; a.duration = 0.45
            a.autoreverses = true; a.repeatCount = .infinity
            a.beginTime = CACurrentMediaTime() + Double(i) * 0.15
            l.add(a, forKey: "pulse")
        }
    }
    func stop() { for l in dotLayers { l.removeAllAnimations() } }
}

/// The captured-pieces row as ONE small image (grouped by kind, overlapping) — one view instead of fifteen.
enum CapturedRenderer {
    static func image(_ lost: [Kind: Int], color: Color, height: CGFloat) -> UIImage? {
        let order: [Kind] = [.pawn, .knight, .bishop, .rook, .queen]
        let step = height * 0.42, groupGap = height * 0.35
        var width: CGFloat = 0
        for k in order { let n = lost[k] ?? 0; if n > 0 { width += height + CGFloat(n - 1) * step + groupGap } }
        guard width > 0 else { return nil }
        let fmt = UIGraphicsImageRendererFormat.preferred(); fmt.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: fmt).image { _ in
            var x: CGFloat = 0
            for k in order {
                let n = lost[k] ?? 0
                guard n > 0 else { continue }
                for i in 0..<n {
                    Pieces.draw(Piece(color: color, kind: k), in: CGRect(x: x + CGFloat(i) * step, y: 0, width: height, height: height))
                }
                x += height + CGFloat(n - 1) * step + groupGap
            }
        }
    }
}

// MARK: - Move list (horizontal, tappable)

final class MoveStrip: UIView {
    var onSelect: ((Int) -> Void)?
    private let scroll = UIScrollView()
    private var chips: [UILabel] = []
    private var numbers: [UILabel] = []
    private var sans: [String] = []
    private var current = 0
    private let empty = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        addSubview(scroll)
        empty.text = "Moves will appear here"
        empty.font = .sf(13, .regular); empty.textColor = Palette.tertiary
        addSubview(empty)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        scroll.addGestureRecognizer(tap)
        let line = UIView(); line.backgroundColor = Palette.stroke
        line.frame = CGRect(x: 0, y: 0, width: 2000, height: .hairline)
        addSubview(line)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(sans new: [String], current cur: Int) {
        if new != sans {
            for v in chips + numbers { v.removeFromSuperview() }
            chips.removeAll(); numbers.removeAll()
            sans = new
            for (i, s) in new.enumerated() {
                if i % 2 == 0 {
                    let n = UILabel(); n.text = "\(i / 2 + 1)."; n.font = .sfNum(13, .medium); n.textColor = Palette.tertiary
                    scroll.addSubview(n); numbers.append(n)
                }
                let c = UILabel(); c.text = s; c.font = .sf(15, .semibold); c.textColor = Palette.text
                c.textAlignment = .center; c.layer.cornerRadius = 6; c.layer.masksToBounds = true
                scroll.addSubview(c); chips.append(c)
            }
            layoutChips()
        }
        current = cur
        for (i, c) in chips.enumerated() {
            let on = i == cur - 1
            c.backgroundColor = on ? Palette.card2 : .clear
            c.textColor = on ? Palette.text : Palette.subtext
        }
        applyMarks()
        empty.isHidden = !sans.isEmpty
        if cur - 1 >= 0 && cur - 1 < chips.count {
            let f = chips[cur - 1].frame.insetBy(dx: -60, dy: 0)
            scroll.scrollRectToVisible(f, animated: true)
        }
    }

    private func layoutChips() {
        var x: CGFloat = 12
        let h = bounds.height
        var ni = 0
        for (i, c) in chips.enumerated() {
            if i % 2 == 0, ni < numbers.count {
                let n = numbers[ni]; ni += 1
                let w = n.intrinsicContentSize.width
                n.frame = CGRect(x: x, y: 0, width: w, height: h); x += w + 2
            }
            let w = c.intrinsicContentSize.width + 12
            c.frame = CGRect(x: x, y: (h - 24) / 2, width: w, height: 24); x += w + (i % 2 == 0 ? 2 : 8)
        }
        scroll.contentSize = CGSize(width: x + 12, height: h)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        empty.frame = bounds.insetBy(dx: 14, dy: 0)
        layoutChips()
    }

    /// Grade icons after each move (review): `marks[i]` belongs to move i; nil = no icon.
    private var marks: [(String, UIColor)?] = []
    func setMarks(_ new: [(String, UIColor)?]) {
        marks = new
        applyMarks()
    }
    private func applyMarks() {
        guard !marks.isEmpty else { return }
        for (i, c) in chips.enumerated() where i < sans.count {
            guard i < marks.count, let (badge, color) = marks[i] else { c.attributedText = nil; c.text = sans[i]; continue }
            let t = NSMutableAttributedString(string: sans[i], attributes: [.font: UIFont.sf(15, .semibold), .foregroundColor: c.textColor ?? Palette.text])
            t.append(NSAttributedString(string: " " + badge, attributes: [.font: UIFont.sf(12, .heavy), .foregroundColor: color]))
            c.attributedText = t
        }
        layoutChips()
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let p = g.location(in: scroll)
        if let i = chips.firstIndex(where: { $0.frame.insetBy(dx: -3, dy: -6).contains(p) }) { onSelect?(i + 1) }
        else if let first = chips.first, p.x < first.frame.minX { onSelect?(0) }
    }
}

// MARK: - Coach bubble

final class CoachBubble: UIView {
    enum Tone { case neutral, good, warn, bad }

    private let panel = UIView()
    private let chip = UIView()
    private let chipIcon = UIImageView()
    private let chipText = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let label = UILabel()
    private var pills: [Pill] = []
    private(set) var hasFeedback = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = false
        panel.backgroundColor = Palette.card
        panel.roundCorners(16)
        panel.layer.borderWidth = .hairline
        panel.layer.borderColor = Palette.stroke.cgColor
        addSubview(panel)
        chip.roundCorners(10)
        chipIcon.contentMode = .center
        chipText.font = .sf(13, .heavy); chipText.textAlignment = .center; chipText.textColor = .white
        chipText.adjustsFontSizeToFitWidth = true
        chip.addSubview(chipIcon); chip.addSubview(chipText); chip.addSubview(spinner)
        spinner.color = Palette.subtext
        label.font = .sf(15, .regular)
        label.textColor = Palette.text
        label.numberOfLines = 0
        label.lineBreakMode = .byTruncatingTail
        panel.addSubview(chip); panel.addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(text: String, tone: Tone, symbol: String? = nil, grade: Grade? = nil, busy: Bool = false,
              actions: [(String, Pill.Style, () -> Void)] = []) {
        hasFeedback = grade != nil || !actions.isEmpty || tone != .neutral
        label.text = text
        let tint: UIColor
        switch tone {
        case .neutral: tint = Palette.subtext
        case .good: tint = Palette.accent
        case .warn: tint = Palette.gold
        case .bad: tint = Palette.danger
        }
        if let g = grade {
            chip.backgroundColor = g.color
            chipText.text = g.badge; chipText.isHidden = false
            chipIcon.isHidden = true
        } else {
            chip.backgroundColor = tint.withAlphaComponent(0.16)
            chipIcon.image = .sym(symbol ?? "graduationcap.fill", 15, .bold)
            chipIcon.tintColor = tone == .neutral ? Palette.text : tint
            chipIcon.isHidden = busy; chipText.isHidden = true
        }
        if busy { spinner.startAnimating() } else { spinner.stopAnimating() }
        for p in pills { p.removeFromSuperview() }
        pills = actions.map { a in
            let p = Pill(a.0, style: a.1, action: a.2)
            p.label.font = .sf(13, .semibold)
            p.roundCorners(10)
            panel.addSubview(p)
            return p
        }
        setNeedsLayout(); layoutIfNeeded()
        panel.alpha = 0.4
        UIView.animate(withDuration: 0.2) { self.panel.alpha = 1 }
    }

    func clearFeedback() { hasFeedback = false; for p in pills { p.removeFromSuperview() }; pills.removeAll(); setNeedsLayout() }

    /// Lays out inside its own bounds and never grows: the game screen gives it a fixed slot, so it can't
    /// cover the move list or the player card. Long text steps down a font size (15 → 12 pt) to fit.
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        panel.frame = bounds
        let pillsH: CGFloat = pills.isEmpty ? 0 : 32
        let chipS: CGFloat = h >= 60 ? 32 : 26
        let textX: CGFloat = 12 + chipS + 10
        let textW = max(40, w - textX - 12)
        let textBlock = h - (pillsH > 0 ? pillsH + 8 : 0)
        let avail = max(18, textBlock - 12)
        var size: CGFloat = 15
        while size > 12 {
            label.font = .sf(size, .regular)
            if ceil(label.sizeThatFits(CGSize(width: textW, height: 400)).height) <= avail { break }
            size -= 1
        }
        label.font = .sf(size, .regular)
        let fit = min(avail, ceil(label.sizeThatFits(CGSize(width: textW, height: 400)).height))
        label.frame = CGRect(x: textX, y: max(6, (textBlock - fit) / 2), width: textW, height: fit)
        chip.frame = CGRect(x: 12, y: max(6, (textBlock - chipS) / 2), width: chipS, height: chipS)
        chipIcon.frame = chip.bounds; chipText.frame = chip.bounds.insetBy(dx: 2, dy: 0); spinner.frame = chip.bounds
        if !pills.isEmpty {
            let pw = (w - 24 - 8 * CGFloat(pills.count - 1)) / CGFloat(pills.count)
            for (i, p) in pills.enumerated() {
                p.frame = CGRect(x: 12 + CGFloat(i) * (pw + 8), y: h - pillsH - 8, width: pw, height: pillsH)
            }
        }
    }
}

// MARK: - Cards and rows used by the tab screens

/// A tappable card: tinted icon chip · title · subtitle · chevron (or a custom accessory).
final class RowCard: PressControl {
    let chip = UIView()
    let icon = UIImageView()
    let titleL = UILabel()
    let subL = UILabel()
    let chevron = UIImageView(image: .sym("chevron.right", 13, .bold))
    let trailing = UILabel()
    private var action: (() -> Void)?

    init(symbol: String, title: String, subtitle: String, tint: UIColor, action: (() -> Void)? = nil) {
        super.init(frame: .zero)
        self.action = action
        backgroundColor = Palette.card
        roundCorners(18)
        chip.backgroundColor = tint.withAlphaComponent(0.16)
        chip.roundCorners(12)
        chip.isUserInteractionEnabled = false
        icon.image = .sym(symbol, 18, .semibold); icon.tintColor = tint; icon.contentMode = .center
        titleL.text = title; titleL.font = .sf(17, .semibold); titleL.textColor = Palette.text
        subL.text = subtitle; subL.font = .sf(13, .regular); subL.textColor = Palette.subtext
        subL.numberOfLines = 2
        chevron.tintColor = Palette.tertiary; chevron.contentMode = .center
        trailing.font = .sfNum(15, .semibold); trailing.textColor = Palette.subtext; trailing.textAlignment = .right
        for v in [chip, titleL, subL, chevron, trailing] as [UIView] { v.isUserInteractionEnabled = false; addSubview(v) }
        chip.addSubview(icon)
        addTarget(self, action: #selector(fire), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }
    func setAction(_ a: @escaping () -> Void) { action = a }
    @objc private func fire() { action?() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        chip.frame = CGRect(x: 14, y: (h - 44) / 2, width: 44, height: 44)
        icon.frame = chip.bounds
        let tw = trailing.text?.isEmpty == false ? trailing.intrinsicContentSize.width + 8 : 0
        let x: CGFloat = 70, w = bounds.width - x - 34 - tw
        let subH = subL.text?.isEmpty == false ? min(34, subL.sizeThatFits(CGSize(width: w, height: 40)).height) : 0
        let total = 21 + (subH > 0 ? 2 + subH : 0)
        titleL.frame = CGRect(x: x, y: (h - total) / 2, width: w, height: 21)
        subL.frame = CGRect(x: x, y: titleL.frame.maxY + 2, width: w, height: subH)
        chevron.frame = CGRect(x: bounds.width - 30, y: 0, width: 16, height: h)
        trailing.frame = CGRect(x: bounds.width - 34 - tw, y: 0, width: tw, height: h)
    }
}

/// A big section heading for scrolling tab screens.
func sectionLabel(_ text: String) -> UILabel {
    let l = UILabel()
    l.text = text.uppercased()
    l.font = .sf(12, .semibold)
    l.textColor = Palette.subtext
    return l
}

/// A simple vertical scrolling page that lays out its rows top to bottom with given heights.
class ScrollPage: UIViewController {
    let scroll = UIScrollView()
    var rows: [(UIView, CGFloat, CGFloat)] = []      // view, height, gap above

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.bg
        scroll.alwaysBounceVertical = true
        scroll.contentInsetAdjustmentBehavior = .always
        view.addSubview(scroll)
    }

    func add(_ v: UIView, height: CGFloat, gap: CGFloat = 10) {
        rows.append((v, height, gap))
        scroll.addSubview(v)
        view.setNeedsLayout()
    }

    func clearRows() { for r in rows { r.0.removeFromSuperview() }; rows.removeAll() }

    var sideInset: CGFloat { 16 }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scroll.frame = view.bounds
        var y: CGFloat = 8
        let w = view.bounds.width - 2 * sideInset
        for (v, h, gap) in rows {
            y += gap
            v.frame = CGRect(x: sideInset, y: y, width: w, height: h)
            y += h
        }
        scroll.contentSize = CGSize(width: view.bounds.width, height: y + 24)
    }
}

/// A rounded stat tile: big number over a small caption.
final class StatTile: UIView {
    let value = UILabel(), caption = UILabel(), icon = UIImageView()
    init(_ v: String, _ c: String, symbol: String, tint: UIColor) {
        super.init(frame: .zero)
        backgroundColor = Palette.card
        roundCorners(16)
        icon.image = .sym(symbol, 13, .bold); icon.tintColor = tint
        value.text = v; value.font = .sfNum(24, .bold); value.textColor = Palette.text
        value.adjustsFontSizeToFitWidth = true; value.minimumScaleFactor = 0.6
        caption.text = c; caption.font = .sf(12, .medium); caption.textColor = Palette.subtext
        for x in [icon, value, caption] as [UIView] { addSubview(x) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        icon.frame = CGRect(x: 14, y: 14, width: 16, height: 16)
        value.frame = CGRect(x: 14, y: 34, width: bounds.width - 28, height: 30)
        caption.frame = CGRect(x: 14, y: 64, width: bounds.width - 28, height: 16)
    }
}

/// A row of equal-width tiles.
final class TileRow: UIView {
    let tiles: [UIView]
    init(_ tiles: [UIView]) { self.tiles = tiles; super.init(frame: .zero); for t in tiles { addSubview(t) } }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let gap: CGFloat = 10
        let w = (bounds.width - gap * CGFloat(tiles.count - 1)) / CGFloat(tiles.count)
        for (i, t) in tiles.enumerated() { t.frame = CGRect(x: CGFloat(i) * (w + gap), y: 0, width: w, height: bounds.height) }
    }
}

// MARK: - Promotion picker (games, lessons, puzzles and review all use this one)

extension UIViewController {
    /// Resolve a from→to gesture into a legal move of `p`. A pawn reaching the last rank asks which piece to
    /// promote to. `nil` = no such move, or the picker was dismissed.
    func pickMove(in p: Position, from: Int, to: Int, over anchor: UIView, completion: @escaping (Move?) -> Void) {
        let cands = p.legalMoves().filter { $0.from == from && $0.to == to }
        guard let first = cands.first else { completion(nil); return }
        guard cands.count > 1, let color = p.board[from]?.color else { completion(first); return }
        presentPromotionPicker(color: color, over: anchor) { kind in
            completion(kind.flatMap { k in cands.first(where: { $0.promo == k }) })
        }
    }

    func presentPromotionPicker(color: Color, over anchor: UIView, completion: @escaping (Kind?) -> Void) {
        let overlay = UIView(frame: view.bounds)
        overlay.alpha = 0
        func close() { UIView.animate(withDuration: 0.15, animations: { overlay.alpha = 0 }) { _ in overlay.removeFromSuperview() } }
        let dimmer = UIControl(frame: overlay.bounds)
        dimmer.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        dimmer.addAction(UIAction { _ in close(); completion(nil) }, for: .touchUpInside)
        overlay.addSubview(dimmer)

        let card = UIView()
        card.backgroundColor = Palette.card
        card.roundCorners(20)
        card.layer.borderWidth = .hairline; card.layer.borderColor = Palette.stroke.cgColor
        overlay.addSubview(card)
        let title = UILabel()
        title.text = "Promote to"
        title.textColor = Palette.text
        title.font = .sf(17, .semibold)
        title.textAlignment = .center
        card.addSubview(title)

        let cardW: CGFloat = min(320, view.bounds.width - 32)
        let cellW = (cardW - 24 - 30) / 4
        for (i, k) in [Kind.queen, .rook, .bishop, .knight].enumerated() {
            let b = PressControl()
            b.backgroundColor = Palette.card2
            b.roundCorners(14)
            let iv = UIImageView(image: Pieces.image(for: Piece(color: color, kind: k), cell: cellW - 8))
            iv.frame = CGRect(x: 4, y: 4, width: cellW - 8, height: cellW - 8)
            iv.isUserInteractionEnabled = false
            b.addSubview(iv)
            b.frame = CGRect(x: 12 + CGFloat(i) * (cellW + 10), y: 50, width: cellW, height: cellW)
            b.addAction(UIAction { _ in close(); completion(k) }, for: .touchUpInside)
            card.addSubview(b)
        }
        card.frame = CGRect(x: (view.bounds.width - cardW) / 2, y: 0, width: cardW, height: 62 + cellW)
        card.center = anchor.superview?.convert(anchor.center, to: view) ?? view.center
        title.frame = CGRect(x: 12, y: 14, width: cardW - 24, height: 24)
        view.addSubview(overlay)
        UIView.animate(withDuration: 0.18) { overlay.alpha = 1 }
    }
}

// MARK: - Chip grid (time controls and other small choices)

final class ChipGrid: UIView {
    private var chips: [PressControl] = []
    private var selected: Int
    private let columns: Int
    private let onSelect: (Int) -> Void
    private let rowH: CGFloat = 52, gap: CGFloat = 8

    init(titles: [String], subtitles: [String]? = nil, selected: Int, columns: Int, onSelect: @escaping (Int) -> Void) {
        self.selected = selected
        self.columns = columns
        self.onSelect = onSelect
        super.init(frame: .zero)
        for (i, t) in titles.enumerated() {
            let c = PressControl()
            c.roundCorners(12)
            let l = UILabel(); l.text = t; l.font = .sfNum(16, .semibold); l.textAlignment = .center
            l.adjustsFontSizeToFitWidth = true; l.minimumScaleFactor = 0.7
            l.tag = 1; l.isUserInteractionEnabled = false
            c.addSubview(l)
            if let s = subtitles?[i] {
                let sl = UILabel(); sl.text = s; sl.font = .sf(12, .medium); sl.textAlignment = .center
                sl.tag = 2; sl.isUserInteractionEnabled = false
                c.addSubview(sl)
            }
            c.addAction(UIAction { [weak self] _ in self?.select(i) }, for: .touchUpInside)
            addSubview(c); chips.append(c)
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    func height(forColumns n: Int) -> CGFloat {
        let rows = (chips.count + n - 1) / n
        return CGFloat(rows) * rowH + CGFloat(max(0, rows - 1)) * gap
    }

    private func select(_ i: Int) { selected = i; refresh(); onSelect(i) }

    private func refresh() {
        for (i, c) in chips.enumerated() {
            let on = i == selected
            c.backgroundColor = on ? Palette.text : Palette.card
            (c.viewWithTag(1) as? UILabel)?.textColor = on ? Palette.bg : Palette.text
            (c.viewWithTag(2) as? UILabel)?.textColor = on ? Palette.bg.withAlphaComponent(0.7) : Palette.subtext
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = (bounds.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        for (i, c) in chips.enumerated() {
            let r = i / columns, col = i % columns
            c.frame = CGRect(x: CGFloat(col) * (w + gap), y: CGFloat(r) * (rowH + gap), width: w, height: rowH)
            let hasSub = c.viewWithTag(2) != nil
            c.viewWithTag(1)?.frame = CGRect(x: 4, y: hasSub ? 8 : 0, width: w - 8, height: hasSub ? 22 : rowH)
            c.viewWithTag(2)?.frame = CGRect(x: 4, y: 30, width: w - 8, height: 14)
        }
    }
}


// MARK: - Bot speech bubble

/// A short line from the bot next to its card: fades in, stays 2.5 s, fades out. Opacity only, no shadow.
final class SpeechBubble: UIView {
    private let label = UILabel()
    private var gen = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Palette.card2
        layer.cornerRadius = 12
        layer.borderWidth = .hairline; layer.borderColor = Palette.stroke.cgColor
        label.font = .sf(15, .medium); label.textColor = Palette.text; label.numberOfLines = 2
        addSubview(label)
        alpha = 0
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Show `text` with its top-left at `origin` (or its bottom-left, when `above`), at most `maxWidth` wide.
    func say(_ text: String, at origin: CGPoint, maxWidth: CGFloat, above: Bool) {
        gen += 1
        let g = gen
        label.text = text
        let fit = label.sizeThatFits(CGSize(width: maxWidth - 24, height: 60))
        let size = CGSize(width: min(maxWidth, ceil(fit.width) + 24), height: min(60, ceil(fit.height)) + 16)
        frame = CGRect(x: origin.x, y: above ? origin.y - size.height : origin.y, width: size.width, height: size.height)
        label.frame = bounds.insetBy(dx: 12, dy: 8)
        superview?.bringSubviewToFront(self)
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self.alpha = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.7) { [weak self] in
            guard let self = self, g == self.gen else { return }
            UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState]) { self.alpha = 0 }
        }
    }

    func hide() { gen += 1; layer.removeAllAnimations(); alpha = 0 }
}
