// Colours, board themes, and the handful of on/off preferences. Dark, clean, and tuned so pieces and
// highlights read well on any square.

import UIKit

enum Palette {
    static let bg        = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)   // app background
    static let panel     = UIColor(red: 0.13, green: 0.13, blue: 0.15, alpha: 1)   // cards / bars
    static let text      = UIColor(white: 0.97, alpha: 1)
    static let subtext   = UIColor(white: 0.62, alpha: 1)
    static let accent    = UIColor(red: 0.42, green: 0.73, blue: 0.47, alpha: 1)   // the chess green
    static let danger    = UIColor(red: 0.86, green: 0.33, blue: 0.33, alpha: 1)
}

struct BoardTheme {
    let name: String
    let light: UIColor
    let dark: UIColor
    let lastMove: UIColor      // translucent overlay on the from/to squares
    let select: UIColor        // translucent overlay on the picked-up square

    static let all: [BoardTheme] = [
        BoardTheme(name: "Green",
                   light: UIColor(red: 0.92, green: 0.93, blue: 0.82, alpha: 1),
                   dark:  UIColor(red: 0.47, green: 0.58, blue: 0.34, alpha: 1),
                   lastMove: UIColor(red: 0.96, green: 0.86, blue: 0.41, alpha: 0.55),
                   select:   UIColor(red: 0.96, green: 0.86, blue: 0.41, alpha: 0.65)),
        BoardTheme(name: "Wood",
                   light: UIColor(red: 0.94, green: 0.85, blue: 0.71, alpha: 1),
                   dark:  UIColor(red: 0.71, green: 0.53, blue: 0.39, alpha: 1),
                   lastMove: UIColor(red: 0.80, green: 0.78, blue: 0.40, alpha: 0.55),
                   select:   UIColor(red: 0.80, green: 0.78, blue: 0.40, alpha: 0.65)),
        BoardTheme(name: "Slate",
                   light: UIColor(red: 0.84, green: 0.87, blue: 0.90, alpha: 1),
                   dark:  UIColor(red: 0.47, green: 0.55, blue: 0.64, alpha: 1),
                   lastMove: UIColor(red: 0.45, green: 0.78, blue: 0.90, alpha: 0.50),
                   select:   UIColor(red: 0.45, green: 0.78, blue: 0.90, alpha: 0.62)),
    ]
}

/// Small on/off preferences, saved across launches.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    private init() {
        d.register(defaults: ["sound": true, "haptics": true, "coords": true, "theme": 0])
    }
    var soundOn: Bool  { get { d.bool(forKey: "sound") }   set { d.set(newValue, forKey: "sound") } }
    var hapticsOn: Bool { get { d.bool(forKey: "haptics") } set { d.set(newValue, forKey: "haptics") } }
    var coordsOn: Bool { get { d.bool(forKey: "coords") }   set { d.set(newValue, forKey: "coords") } }
    var themeIndex: Int {
        get { min(max(d.integer(forKey: "theme"), 0), BoardTheme.all.count - 1) }
        set { d.set(newValue, forKey: "theme") }
    }
    var theme: BoardTheme { BoardTheme.all[themeIndex] }
}
