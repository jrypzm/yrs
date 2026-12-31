// Pearl. Is anybody looking? With the phone in a pocket the music plays on, and everything that is only for the eyes waits until the
// screen is lit again.
import Foundation
import notify

enum Sight {
    /// The screen is off. Only ever true after iOS has said so.
    private(set) static var dark = false
    private static var token: Int32 = 0, lit: () -> Void = {}

    static func watch(_ then: @escaping () -> Void) {
        lit = then
        notify_register_dispatch("com.apple.iokit.hid.displayStatus", &token, .main) { t in
            var on: UInt64 = 1
            if notify_get_state(t, &on) == NOTIFY_STATUS_OK { say(on == 0) }
        }
    }
    private static func say(_ d: Bool) {
        guard d != dark else { return }
        dark = d
        if !d { lit() }
    }
    #if DEMO
    /// The screen of a simulator never goes dark; the tests say so instead.
    static func pretend(_ d: Bool) { say(d) }
    #endif
}
