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
        title.font = .sf(11, .medium)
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
        for v in [avatar, nameL, subL, capturedIV, advL, dots] { addSubview(v) }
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

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        avatar.frame = CGRect(x: 12, y: (h - 34) / 2, width: 34, height: 34)
        avatarIcon.frame = avatar.bounds
        let x: CGFloat = 56
        nameL.frame = CGRect(x: x, y: h / 2 - 18, width: bounds.width - x - 80, height: 19)
        subL.frame = CGRect(x: x, y: h / 2 + 2, width: bounds.width - x - 80, height: 15)
        let cw = capturedIV.image?.size.width ?? 0
        capturedIV.frame = CGRect(x: x, y: h / 2 + 1, width: cw, height: 16)
        advL.frame = CGRect(x: x + cw + 4, y: h / 2 + 1, width: 40, height: 16)
        dots.frame = CGRect(x: bounds.width - 52, y: (h - 20) / 2, width: 40, height: 20)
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
        line.frame = CGRect(x: 0, y: 0, width: 2000, height: 1)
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
                let c = UILabel(); c.text = s; c.font = .sf(14, .semibold); c.textColor = Palette.text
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
        panel.layer.borderWidth = 1
        panel.layer.borderColor = Palette.stroke.cgColor
        addSubview(panel)
        chip.roundCorners(10)
        chipIcon.contentMode = .center
        chipText.font = .sf(13, .heavy); chipText.textAlignment = .center; chipText.textColor = .white
        chipText.adjustsFontSizeToFitWidth = true
        chip.addSubview(chipIcon); chip.addSubview(chipText); chip.addSubview(spinner)
        spinner.color = Palette.subtext
        label.font = .sf(14, .regular)
        label.textColor = Palette.text
        label.numberOfLines = 0
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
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
            p.label.font = .sf(14, .semibold)
            panel.addSubview(p)
            return p
        }
        setNeedsLayout(); layoutIfNeeded()
        panel.alpha = 0.4
        UIView.animate(withDuration: 0.2) { self.panel.alpha = 1 }
    }

    func clearFeedback() { hasFeedback = false; for p in pills { p.removeFromSuperview() }; pills.removeAll(); setNeedsLayout() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let textW = w - 56 - 12
        let fit = label.sizeThatFits(CGSize(width: textW, height: 200)).height
        let textH = min(max(20, ceil(fit)), 96)
        let pillsH: CGFloat = pills.isEmpty ? 0 : 44
        let needed = max(bounds.height, textH + 22 + pillsH)
        // Grows upward over the move list when it needs the room (e.g. "Take back?").
        panel.frame = CGRect(x: 0, y: bounds.height - needed, width: w, height: needed)
        chip.frame = CGRect(x: 12, y: 11, width: 32, height: 32)
        chipIcon.frame = chip.bounds; chipText.frame = chip.bounds.insetBy(dx: 2, dy: 0); spinner.frame = chip.bounds
        let textBlock = needed - pillsH
        label.frame = CGRect(x: 56, y: max(8, (textBlock - textH) / 2), width: textW, height: textH)
        if !pills.isEmpty {
            let pw = (w - 24 - 8 * CGFloat(pills.count - 1)) / CGFloat(pills.count)
            for (i, p) in pills.enumerated() {
                p.frame = CGRect(x: 12 + CGFloat(i) * (pw + 8), y: needed - pillsH - 2, width: pw, height: 38)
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
