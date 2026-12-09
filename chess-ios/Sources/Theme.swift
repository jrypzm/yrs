// Colours, board themes, typography, and the handful of on/off preferences. A calm dark chrome so the
// board and the Cburnett pieces are the stars. The default board is the classic warm wood these pieces
// were designed for.

import UIKit

enum Palette {
    static let bg        = UIColor(red: 0.082, green: 0.086, blue: 0.102, alpha: 1)   // app background
    static let panel     = UIColor(red: 0.118, green: 0.125, blue: 0.153, alpha: 1)   // bars
    static let card      = UIColor(red: 0.149, green: 0.165, blue: 0.200, alpha: 1)   // raised cards
    static let text      = UIColor(red: 0.949, green: 0.953, blue: 0.961, alpha: 1)
    static let subtext   = UIColor(red: 0.588, green: 0.612, blue: 0.651, alpha: 1)
    static let accent    = UIColor(red: 0.482, green: 0.647, blue: 0.314, alpha: 1)   // natural green
    static let danger    = UIColor(red: 0.820, green: 0.341, blue: 0.314, alpha: 1)
    static let hairline  = UIColor(white: 1, alpha: 0.07)

    static var accentSoft: UIColor { accent.withAlphaComponent(0.16) }
}

struct BoardTheme {
    let name: String
    let light: UIColor
    let dark: UIColor
    let lastMove: UIColor      // translucent overlay on the from/to squares
    let select: UIColor        // translucent overlay on the picked-up square

    static let all: [BoardTheme] = [
        // The classic Wikipedia/Lichess wood these pieces are drawn for.
        BoardTheme(name: "Classic",
                   light: UIColor(red: 0.941, green: 0.851, blue: 0.710, alpha: 1),   // #f0d9b5
                   dark:  UIColor(red: 0.710, green: 0.533, blue: 0.388, alpha: 1),   // #b58863
                   lastMove: UIColor(red: 0.98, green: 0.82, blue: 0.30, alpha: 0.50),
                   select:   UIColor(red: 0.98, green: 0.82, blue: 0.30, alpha: 0.62)),
        BoardTheme(name: "Green",
                   light: UIColor(red: 0.922, green: 0.925, blue: 0.816, alpha: 1),   // #ebecd0
                   dark:  UIColor(red: 0.467, green: 0.584, blue: 0.337, alpha: 1),   // #779556
                   lastMove: UIColor(red: 0.96, green: 0.95, blue: 0.40, alpha: 0.48),
                   select:   UIColor(red: 0.96, green: 0.95, blue: 0.40, alpha: 0.60)),
        BoardTheme(name: "Blue",
                   light: UIColor(red: 0.871, green: 0.890, blue: 0.902, alpha: 1),   // #dee3e6
                   dark:  UIColor(red: 0.549, green: 0.635, blue: 0.678, alpha: 1),   // #8ca2ad
                   lastMove: UIColor(red: 0.45, green: 0.78, blue: 0.95, alpha: 0.48),
                   select:   UIColor(red: 0.45, green: 0.78, blue: 0.95, alpha: 0.60)),
    ]
}

extension UIFont {
    /// System font with the rounded design — warmer, a touch more playful, still crisp.
    static func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let sys = UIFont.systemFont(ofSize: size, weight: weight)
        guard let d = sys.fontDescriptor.withDesign(.rounded) else { return sys }
        return UIFont(descriptor: d, size: size)
    }
}

/// Small on/off preferences, saved across launches.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    private init() {
        d.register(defaults: ["sound": true, "haptics": true, "coords": true, "theme": 0])
    }
    var soundOn: Bool   { get { d.bool(forKey: "sound") }   set { d.set(newValue, forKey: "sound") } }
    var hapticsOn: Bool { get { d.bool(forKey: "haptics") } set { d.set(newValue, forKey: "haptics") } }
    var coordsOn: Bool  { get { d.bool(forKey: "coords") }  set { d.set(newValue, forKey: "coords") } }
    var themeIndex: Int {
        get { min(max(d.integer(forKey: "theme"), 0), BoardTheme.all.count - 1) }
        set { d.set(newValue, forKey: "theme") }
    }
    var theme: BoardTheme { BoardTheme.all[themeIndex] }
}
