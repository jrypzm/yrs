// Feedback on moves. The standard UIKit haptics API (UIImpactFeedbackGenerator) does nothing on an
// iPhone 6s — Apple limited it to iPhone 7 and later — so to actually buzz your phone we trigger its
// Taptic Engine through the system-sound "actuate" IDs, which DO fire on the 6s (and on newer phones).
// Optional soft tick sounds come from built-in system sounds. Both respect the settings toggles.

import UIKit
import AudioToolbox

enum Feedback {
    case move, capture, check, illegal, win

    func play() {
        let s = Settings.shared
        if s.hapticsOn {
            // 1519 = light ("Peek"), 1520 = medium ("Pop"), 1521 = strong ("Nope") — all actuate the 6s Taptic Engine.
            switch self {
            case .move:     AudioServicesPlaySystemSound(1519)
            case .capture:  AudioServicesPlaySystemSound(1520)
            case .check:    AudioServicesPlaySystemSound(1520)
            case .illegal:  AudioServicesPlaySystemSound(1521)
            case .win:      AudioServicesPlaySystemSound(1521)
            }
        }
        if s.soundOn {
            switch self {
            case .move:     AudioServicesPlaySystemSound(1104)   // soft key tick
            case .capture:  AudioServicesPlaySystemSound(1105)
            case .check:    AudioServicesPlaySystemSound(1105)
            case .illegal:  break
            case .win:      AudioServicesPlaySystemSound(1025)   // gentle chime
            }
        }
    }
}
