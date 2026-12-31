// Only in the copy used for testing: what Pearl costs in every situation. iOS itself counts for each program how long the processor worked
// for it and how often it was woken; the rest Pearl counts on its own.
#if DEMO
import Foundation
import UIKit

enum Battery {
    private struct Mark { var cpu = 0.0, wakes = 0, n: [String: Int] = [:], at = Date() }
    private static func now() -> Mark {
        var m = Mark(), i = task_power_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_power_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_POWER_INFO), $0, &c) } }
        var b = mach_timebase_info_data_t(); mach_timebase_info(&b)
        m.cpu = Double(i.total_user + i.total_system) * Double(b.numer) / Double(b.denom) / 1e6
        m.wakes = Int(i.task_interrupt_wakeups + i.task_platform_idle_wakeups)
        Meter.lock.lock(); m.n = Meter.n; Meter.lock.unlock()
        return m
    }
    private static var log = "", from = Mark(), out: URL!, backs = 0
    private static func write(_ n: String) { try? log.write(to: out.appendingPathComponent(n), atomically: true, encoding: .utf8) }
    private static func begin() { from = now() }
    private static func end(_ what: String, per: Int = 0, _ unit: String = "") {
        let t = now(), s = t.at.timeIntervalSince(from.at)
        var l = what.padding(toLength: 44, withPad: " ", startingAt: 0) + String(format: "%7.1f ms work a second, %5.1f wake-ups a second", (t.cpu - from.cpu) / s, Double(t.wakes - from.wakes) / s)
        if per > 0 { l += String(format: "  | %.0f ms %@", (t.cpu - from.cpu) / Double(per), unit) }
        let d = t.n.map { ($0.key, $0.value - (from.n[$0.key] ?? 0)) }.filter { $0.1 > 0 }.sorted { $0.0 < $1.0 }
        log += l + "\n" + (d.isEmpty ? "" : "      " + d.map { "\($0.0) \($0.1)" }.joined(separator: ", ") + "\n")
        write("so-far.txt")
    }
    private static func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

    @MainActor static func run(_ r: Root, _ to: URL) async {
        out = to
        let p = Player.shared, l = Library.shared.tracks
        for s in [Shelf.Size.small, .medium] { Shelf.want(s) }                 // as on his phone: widgets are on the home screen
        await wait(3)
        begin(); await wait(15); end("the list, nothing plays")
        p.play(l.max { $0.secs < $1.secs }!, from: l); await wait(4)
        begin(); await wait(20); end("playing, the list on the screen")
        r.deck.go(1); await wait(4)
        begin(); await wait(20); end("playing, the player open")
        p.pause(); await wait(4)
        begin(); await wait(15); end("paused, the player open")
        p.toggle(); r.alone(.focus); await wait(4)
        begin(); await wait(20); end("playing, focus")
        r.alone(nil); r.deck.go(0); await wait(1)
        begin(); for _ in 0..<8 { p.next(); await wait(4) }; end("next song, 8 times, the list on the screen", per: 8, "a song")
        write("leave.txt")
        while UIApplication.shared.applicationState != .background { await wait(0.1) }
        await wait(6); p.play(l.max { $0.secs < $1.secs }!, from: l); await wait(4)
        begin(); await wait(30); end("playing, another app on the screen")
        Sight.pretend(true); await wait(2)
        begin(); await wait(30); end("playing, in the pocket")
        begin(); for _ in 0..<12 { p.next(); await wait(4) }; end("next song, 12 times, in the pocket", per: 12, "a song")
        Sight.pretend(false); await wait(0.2); begin(); await wait(5); end("the screen goes on")
        write("back.txt")
        for i in 0..<5 {
            let had = backs; while backs == had { await wait(0.02) }
            if i == 0 { begin() }
            await wait(3)
            if i == 4 { end("the app opened 5 times, nothing new", per: 5, "each time") }
        }
        log += "0 wrong\n"; write("done.txt")
    }
    static func opened() { backs += 1 }
}
#endif
