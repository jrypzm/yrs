// Pearl. A sign of life from the widget that needs no file and no shared folder: iOS keeps one number under a name, and everyone may
// read it. So even a widget that iOS keeps away from everything can say how far it came, and with how much memory left.
import Foundation

@_silgen_name("notify_register_check") private func register(_ name: UnsafePointer<CChar>, _ token: UnsafeMutablePointer<Int32>) -> UInt32
@_silgen_name("notify_set_state") private func put(_ token: Int32, _ state: UInt64) -> UInt32
@_silgen_name("notify_get_state") private func take(_ token: Int32, _ state: UnsafeMutablePointer<UInt64>) -> UInt32

struct Sign: Equatable {
    enum Step: UInt64 { case none, opened, placeholder, snapshot, asked, given }
    var step = Step.none, writes = false, shared = false, song = false, picture = false
    /// Megabytes the widget may still use before iOS stops it.
    var left: UInt64 = 0
    var when: UInt64 = 0

    private static let token: Int32 = { var t: Int32 = 0; _ = register("com.yrs.music.widget.sign", &t); return t }()
    var number: UInt64 { step.rawValue | (writes ? 256 : 0) | (shared ? 512 : 0) | (song ? 1024 : 0) | (picture ? 2048 : 0) | min(left, 65535) << 16 | (when & 0xFFFF_FFFF) << 32 }
    init() {}
    init(number n: UInt64) {
        step = Step(rawValue: n & 255) ?? .none; writes = n & 256 != 0; shared = n & 512 != 0; song = n & 1024 != 0; picture = n & 2048 != 0
        left = n >> 16 & 65535; when = n >> 32
    }
    func leave() { _ = put(Sign.token, number) }
    static func read() -> Sign { var n: UInt64 = 0; _ = take(token, &n); return Sign(number: n) }
}
