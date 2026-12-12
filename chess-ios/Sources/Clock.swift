// Chess clocks: time controls and a two-sided game clock.
//
// Battery rules: there is no display link and no repeating timer. The clock schedules ONE one-shot timer
// for the exact moment its display next changes (the next whole second above 20 s, every tenth below), and
// it only exists while a clock is actually ticking. Paused, untimed or finished games use no CPU at all.
// Elapsed time is measured with CACurrentMediaTime, so timer jitter never steals or adds time.

import UIKit

struct TimeControl: Codable, Equatable {
    var base: Int          // seconds per side; 0 = untimed
    var inc: Int           // seconds added after each move

    static let untimed = TimeControl(base: 0, inc: 0)
    static let all: [TimeControl] = [
        .untimed,
        TimeControl(base: 60, inc: 0), TimeControl(base: 180, inc: 2), TimeControl(base: 300, inc: 0),
        TimeControl(base: 600, inc: 0), TimeControl(base: 900, inc: 10), TimeControl(base: 1800, inc: 0),
    ]

    var isTimed: Bool { base > 0 }
    var label: String { isTimed ? "\(base / 60)+\(inc)" : "Untimed" }
    var kind: String {
        guard isTimed else { return "No clock" }
        let est = base + 40 * inc
        if est < 180 { return "Bullet" }
        if est < 480 { return "Blitz" }
        if est < 1500 { return "Rapid" }
        return "Classical"
    }
}

final class GameClock {
    let control: TimeControl
    private var remaining: [Double]          // seconds left, [white, black]
    private(set) var running: Color?
    private var since: CFTimeInterval = 0
    private var timer: Timer?
    private var warned = [false, false]

    var onTick: (() -> Void)?
    var onFlag: ((Color) -> Void)?
    var onLowTime: ((Color) -> Void)?

    init(control: TimeControl, remaining: [Double]? = nil) {
        self.control = control
        let b = Double(control.base)
        self.remaining = (remaining?.count == 2 ? remaining! : [b, b])
        for c in [Color.white, .black] where self.remaining[c.rawValue] <= lowThreshold { warned[c.rawValue] = true }
    }

    var isTimed: Bool { control.isTimed }
    /// The low-time warning fires once per side below this many seconds.
    var lowThreshold: Double { min(30, max(10, Double(control.base) * 0.1)) }

    func time(_ c: Color) -> Double {
        var r = remaining[c.rawValue]
        if running == c { r -= CACurrentMediaTime() - since }
        return max(0, r)
    }

    var snapshot: [Double] { [time(.white), time(.black)] }

    func start(_ c: Color) {
        guard isTimed else { return }
        pause()
        running = c
        since = CACurrentMediaTime()
        schedule()
    }

    func pause() {
        if let c = running { remaining[c.rawValue] = time(c) }
        running = nil
        timer?.invalidate(); timer = nil
    }

    /// `c` just completed a move: stop its clock, add the increment, start the opponent's.
    func moved(_ c: Color) {
        guard isTimed else { return }
        if running == c { remaining[c.rawValue] = time(c) }
        running = nil
        remaining[c.rawValue] += Double(control.inc)
        start(c.other)
    }

    func stop() { pause(); onTick = nil; onFlag = nil; onLowTime = nil }

    private func schedule() {
        timer?.invalidate()
        guard let c = running else { return }
        let t = time(c)
        // Wake exactly when the shown value changes: whole seconds above 20 s, tenths below.
        let delay: Double
        if t > 20 { delay = (t - floor(t)) + 0.005 } else { delay = max(0.02, t - floor(t * 10) / 10 + 0.005) }
        let tm = Timer(timeInterval: min(delay, max(0.02, t)), repeats: false) { [weak self] _ in self?.fire() }
        tm.tolerance = 0.02
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
    }

    private func fire() {
        guard let c = running else { return }
        let t = time(c)
        if t <= 0 {
            remaining[c.rawValue] = 0
            pause()
            onTick?()
            onFlag?(c)
            return
        }
        if !warned[c.rawValue] && t <= lowThreshold {
            warned[c.rawValue] = true
            onLowTime?(c)
        }
        onTick?()
        schedule()
    }

    static func format(_ t: Double) -> String {
        if t >= 20 {
            let s = Int(t)
            return String(format: "%d:%02d", s / 60, s % 60)
        }
        let tenths = Int(t * 10)
        return String(format: "0:%02d.%d", tenths / 10, tenths % 10)
    }
}
