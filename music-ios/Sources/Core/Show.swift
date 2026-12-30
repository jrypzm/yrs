// Pearl. The one small note between the app and its widgets: what is on, and since when. The app writes it, the widgets read it.
import Foundation

struct Show: Codable, Equatable {
    var name: String, who: String
    /// Names the pictures that belong to it.
    var key: String
    var red: Double, green: Double, blue: Double
    var secs: Double
    /// How far the song was at `stamp`.
    var at: Double, stamp: Date
    var playing: Bool
    /// Pearl saves battery: the line stands still until something happens.
    var calm: Bool?

    func moment(_ now: Date) -> Double { min(max(playing ? at + now.timeIntervalSince(stamp) : at, 0), max(secs, 0)) }
    func part(_ now: Date) -> Double { secs > 0 ? moment(now) / secs : 0 }

    /// When the line has to be drawn again until the song is over: often enough to be seen moving, seldom enough to be light.
    func beats(_ now: Date, most: Int) -> [Date] {
        guard playing, most > 1, calm != true else { return [now] }
        let left = secs - moment(now)
        guard left > 4 else { return [now] }
        let step = max(left / Double(most), 4)
        return stride(from: 0, to: left, by: step).map { now.addingTimeInterval($0) }
    }
}
