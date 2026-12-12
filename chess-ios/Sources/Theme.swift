// Colours, board themes, typography and preferences.
//
// Two app appearances: AMOLED (true #000 black, the default) and Midnight (a soft dark grey). Every
// colour is read through Palette at the moment a screen is built, and changing the appearance rebuilds
// the screens, so nothing is left half-switched. All text is SF Pro, the iPhone's own typeface
// (UIFont.systemFont picks SF Pro Text or SF Pro Display for the size automatically).

import UIKit

enum Palette {
    private static var amoled: Bool { Settings.shared.amoled }

    static var bg: UIColor       { amoled ? .black : rgb(0x121318) }
    static var card: UIColor     { amoled ? rgb(0x111214) : rgb(0x1D1F26) }   // raised surfaces
    static var card2: UIColor    { amoled ? rgb(0x1B1C20) : rgb(0x272A33) }   // pressed / inner wells
    static var stroke: UIColor   { amoled ? UIColor(white: 1, alpha: 0.08) : UIColor(white: 1, alpha: 0.06) }
    static let text      = rgb(0xF4F5F7)
    static let subtext   = rgb(0x9A9EA8)
    static let tertiary  = rgb(0x5E626C)

    // Monochrome UI with one accent. Decorative tints (icons, chips) are greys; colour is kept only where it
    // means something: the accent (your moves, primary actions), danger red, warning gold and grade colours.
    static let accent    = rgb(0x7FB24A)   // move-green, the one accent
    static let gold      = rgb(0xF2B84B)   // warnings, crowns, stars (semantic)
    static let danger    = rgb(0xEA5A4F)   // errors, low time (semantic)
    static let blue      = rgb(0xD5D7DC)   // decorative tints → light grey
    static let purple    = rgb(0xB9BCC3)
    static let teal      = rgb(0xC8CBD1)
    static let orange    = rgb(0xAEB1B8)

    static var accentSoft: UIColor { accent.withAlphaComponent(0.16) }

    static func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }
}

struct BoardTheme {
    let name: String
    let light: UIColor
    let dark: UIColor
    let highlight: UIColor     // last move from/to
    let select: UIColor        // the picked-up piece

    static let all: [BoardTheme] = [
        BoardTheme(name: "Walnut",
                   light: Palette.rgb(0xF0D9B5), dark: Palette.rgb(0xB58863),
                   highlight: Palette.rgb(0xF6E05E, 0.55), select: Palette.rgb(0xF6E05E, 0.72)),
        BoardTheme(name: "Forest",
                   light: Palette.rgb(0xEBECD0), dark: Palette.rgb(0x739552),
                   highlight: Palette.rgb(0xF5F682, 0.62), select: Palette.rgb(0xF5F682, 0.80)),
        BoardTheme(name: "Ocean",
                   light: Palette.rgb(0xDEE3E6), dark: Palette.rgb(0x8CA2AD),
                   highlight: Palette.rgb(0x9BD4FF, 0.60), select: Palette.rgb(0x9BD4FF, 0.80)),
        BoardTheme(name: "Graphite",
                   light: Palette.rgb(0xC9CCD1), dark: Palette.rgb(0x6E737C),
                   highlight: Palette.rgb(0xC5E383, 0.55), select: Palette.rgb(0xC5E383, 0.75)),
        BoardTheme(name: "Rose",
                   light: Palette.rgb(0xF3E1DC), dark: Palette.rgb(0xC48A8F),
                   highlight: Palette.rgb(0xFFD36E, 0.55), select: Palette.rgb(0xFFD36E, 0.72)),
        // Ink: near-black squares for the true-black UI; the single accent marks moves.
        BoardTheme(name: "Ink",
                   light: Palette.rgb(0x8A8D93), dark: Palette.rgb(0x3D4046),
                   highlight: Palette.rgb(0x7FB24A, 0.55), select: Palette.rgb(0x7FB24A, 0.75)),
        // Paper: warm off-white and soft grey, like a printed diagram.
        BoardTheme(name: "Paper",
                   light: Palette.rgb(0xF7F4EC), dark: Palette.rgb(0xC9C3B6),
                   highlight: Palette.rgb(0xE8C547, 0.50), select: Palette.rgb(0xE8C547, 0.70)),
    ]
}

extension UIFont {
    /// SF Pro at a size and weight.
    static func sf(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        .systemFont(ofSize: size, weight: weight)
    }
    /// SF Pro with tabular (fixed-width) digits, for numbers that change in place.
    static func sfNum(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        .monospacedDigitSystemFont(ofSize: size, weight: weight)
    }
}

/// Preferences, saved across launches.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    private init() {
        d.register(defaults: ["sound": true, "haptics": true, "coords": true, "theme": 0, "amoled": true,
                              "botSpeed": 1, "coach": true, "dots": true, "anim": 1, "talk": true, "voice": false])
    }
    var soundOn: Bool   { get { d.bool(forKey: "sound") }   set { d.set(newValue, forKey: "sound") } }
    var hapticsOn: Bool { get { d.bool(forKey: "haptics") } set { d.set(newValue, forKey: "haptics") } }
    var coordsOn: Bool  { get { d.bool(forKey: "coords") }  set { d.set(newValue, forKey: "coords") } }
    var amoled: Bool    { get { d.bool(forKey: "amoled") }  set { d.set(newValue, forKey: "amoled") } }
    var coachOn: Bool   { get { d.bool(forKey: "coach") }   set { d.set(newValue, forKey: "coach") } }
    var legalDots: Bool { get { d.bool(forKey: "dots") }    set { d.set(newValue, forKey: "dots") } }
    /// Bots say a short line now and then (greeting, reacting to your moves, after the game).
    var talkingBots: Bool { get { d.bool(forKey: "talk") }  set { d.set(newValue, forKey: "talk") } }
    /// The coach reads its comments aloud (AVSpeechSynthesizer, on-device). Off by default.
    var coachVoice: Bool { get { d.bool(forKey: "voice") }  set { d.set(newValue, forKey: "voice") } }
    /// 0 relaxed, 1 normal, 2 fast — how long the bot "thinks" before it moves.
    var botSpeed: Int   { get { min(max(d.integer(forKey: "botSpeed"), 0), 2) } set { d.set(newValue, forKey: "botSpeed") } }
    /// 0 calm, 1 normal, 2 snappy — how long a piece takes to glide.
    var animSpeed: Int  { get { min(max(d.integer(forKey: "anim"), 0), 2) } set { d.set(newValue, forKey: "anim") } }
    var themeIndex: Int {
        get { min(max(d.integer(forKey: "theme"), 0), BoardTheme.all.count - 1) }
        set { d.set(newValue, forKey: "theme") }
    }
    var theme: BoardTheme { BoardTheme.all[themeIndex] }
    var moveDuration: TimeInterval { [0.30, 0.25, 0.17][animSpeed] }     // nothing slower than 0.3 s
}

// MARK: - Small shared UI helpers

extension UIView {
    /// Corner radii come in two sizes: 12 (controls, chips, small cards) and 20 (cards, sheets). Values
    /// ≤ 10 (tiny chips) and circles (≥ 25, half the view) are left as asked.
    func roundCorners(_ r: CGFloat) {
        let snapped: CGFloat = r <= 10 || r >= 25 ? r : (r <= 14 ? 12 : 20)
        layer.cornerRadius = snapped; layer.cornerCurve = .continuous
    }
}

extension UIImage {
    static func sym(_ name: String, _ size: CGFloat, _ weight: UIImage.SymbolWeight = .semibold) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
    }
}

/// A button that dims and shrinks a touch when pressed — the base for every tappable card and pill.
class PressControl: UIControl {
    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: isHighlighted ? 0.08 : 0.22, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
                self.alpha = self.isHighlighted ? 0.75 : 1
            }
        }
    }
}

/// A rounded pill button with an optional SF Symbol — "primary" is filled green, otherwise a soft grey.
final class Pill: PressControl {
    let label = UILabel()
    private let icon = UIImageView()
    private var action: (() -> Void)?

    init(_ title: String, symbol: String? = nil, style: Style = .secondary, action: (() -> Void)? = nil) {
        super.init(frame: .zero)
        self.action = action
        roundCorners(12)
        label.text = title
        label.font = .sf(16, .semibold)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
        addSubview(label)
        if let s = symbol { icon.image = .sym(s, 14, .bold); icon.contentMode = .center; addSubview(icon) }
        apply(style)
        addTarget(self, action: #selector(fire), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }

    enum Style { case primary, secondary, danger, tinted(UIColor) }
    func apply(_ s: Style) {
        switch s {
        case .primary:   backgroundColor = Palette.accent; label.textColor = .white; icon.tintColor = .white
        case .secondary: backgroundColor = Palette.card2; label.textColor = Palette.text; icon.tintColor = Palette.text
        case .danger:    backgroundColor = Palette.danger.withAlphaComponent(0.18); label.textColor = Palette.danger; icon.tintColor = Palette.danger
        case .tinted(let c): backgroundColor = c.withAlphaComponent(0.18); label.textColor = c; icon.tintColor = c
        }
    }
    func setAction(_ a: @escaping () -> Void) { action = a }
    @objc private func fire() { action?() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if icon.image != nil {
            let lw = min(label.intrinsicContentSize.width, bounds.width - 40)
            let total = 18 + 6 + lw
            let x0 = (bounds.width - total) / 2
            icon.frame = CGRect(x: x0, y: 0, width: 18, height: bounds.height)
            label.frame = CGRect(x: x0 + 24, y: 0, width: lw, height: bounds.height)
        } else {
            label.frame = bounds.insetBy(dx: 10, dy: 0)
        }
    }
}

/// Tiny non-blocking toast that floats above the content for a moment.
enum Toast {
    static func show(_ text: String, symbol: String = "checkmark.circle.fill", tint: UIColor = Palette.accent, in view: UIView) {
        let v = UIView()
        v.backgroundColor = Palette.card2
        v.roundCorners(18)
        v.layer.borderWidth = .hairline; v.layer.borderColor = Palette.stroke.cgColor
        let icon = UIImageView(image: .sym(symbol, 15, .bold)); icon.tintColor = tint
        let l = UILabel(); l.text = text; l.font = .sf(15, .semibold); l.textColor = Palette.text
        v.addSubview(icon); v.addSubview(l)
        let w = min(view.bounds.width - 48, l.intrinsicContentSize.width + 56)
        v.frame = CGRect(x: (view.bounds.width - w) / 2, y: view.safeAreaInsets.top + 10, width: w, height: 36)
        icon.frame = CGRect(x: 14, y: 9, width: 18, height: 18)
        l.frame = CGRect(x: 38, y: 0, width: w - 50, height: 36)
        v.alpha = 0; v.transform = CGAffineTransform(translationX: 0, y: -12)
        view.addSubview(v)
        UIView.animate(withDuration: 0.25) { v.alpha = 1; v.transform = .identity }
        UIView.animate(withDuration: 0.25, delay: 1.6, options: []) { v.alpha = 0 } completion: { _ in v.removeFromSuperview() }
    }
}

extension CGFloat {
    /// One physical pixel (a true hairline on any screen scale).
    static var hairline: CGFloat { 1 / UIScreen.main.scale }
}
