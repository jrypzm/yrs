// Feedback on moves: sounds and haptics.
//
// Sounds are the app's own: short, soft, synthesized CAF files (Sounds/*.caf, made by Tools/make_sounds.py —
// no samples, nothing borrowed). They play as system sounds, which iOS mixes quietly with your music and
// silences with the ring/silent switch.
//
// Haptics: the standard UIKit haptics API (UIImpactFeedbackGenerator) does nothing on an iPhone 6s — Apple
// limited it to iPhone 7 and later — so we trigger the Taptic Engine through the system-sound "actuate" IDs,
// which DO fire on the 6s (and on newer phones). Both respect the Settings toggles.

import UIKit
import AudioToolbox

enum Feedback {
    case move, capture, check, castle, promote, illegal, win, end, lowTime, correct, wrong

    private static var ids: [String: SystemSoundID] = [:]

    private static func sound(_ name: String) -> SystemSoundID? {
        if let id = ids[name] { return id }
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else { return nil }
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError else { return nil }
        ids[name] = id
        return id
    }

    func play() {
        let s = Settings.shared
        if s.hapticsOn {
            // 1519 = light ("Peek"), 1520 = medium ("Pop"), 1521 = strong ("Nope") — all actuate the 6s Taptic Engine.
            switch self {
            case .move, .castle, .correct: AudioServicesPlaySystemSound(1519)
            case .capture, .check, .promote: AudioServicesPlaySystemSound(1520)
            case .illegal, .win, .end, .lowTime, .wrong: AudioServicesPlaySystemSound(1521)
            }
        }
        if s.soundOn {
            let name: String?
            switch self {
            case .move: name = "move"
            case .capture: name = "capture"
            case .check: name = "check"
            case .castle: name = "castle"
            case .promote: name = "promote"
            case .illegal: name = nil
            case .win, .end: name = "end"
            case .lowTime: name = "lowtime"
            case .correct: name = "correct"
            case .wrong: name = "wrong"
            }
            if let n = name, let id = Feedback.sound(n) { AudioServicesPlaySystemSound(id) }
        }
    }
}
