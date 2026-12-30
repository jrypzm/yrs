// Only in the copy for the simulator: searches, downloads, opens what came, and writes down how it went.
import AVFoundation
import UIKit
enum Demo {
    static var log = ""
    static func say(_ s: String) { log += s + "\n"; NSLog("diver %@", s); try? log.write(toFile: NSHomeDirectory() + "/tmp/test.txt", atomically: true, encoding: .utf8) }
    @MainActor static func run(_ s: Screen) {
        Task { @MainActor in
            for q in ["pearls sade", "tum hi ho", "blinding lights", "weightless"] {
                let t = Date(); do { let a = try await Tube.search(q); say(String(format: "search %@: %.2f s, %d songs", q, Date().timeIntervalSince(t), a.count)); for x in a.prefix(3) { say("   \(x.id) | \(x.name) | \(x.artist) | \(x.album) | \(x.secs) | \(x.art.prefix(50))") } } catch { say("search \(q) WRONG \(error)") }
            }
            // more than one question in a row, to see whether a used line is refused
            for id in ["dQw4w9WgXcQ", "dQw4w9WgXcQ", "JcljzvUgoAQ", "J7p4bzqLvCw", "dQw4w9WgXcQ"] { let t = Date(); do { let (l, x) = try await Tube.link(id); say(String(format: "link %@: %.2f s, %d bytes, %d a second, %@ by %@", id, Date().timeIntervalSince(t), l.size, l.rate, x.name, x.artist)) } catch { say(String(format: "link %@: %.2f s, %@", id, Date().timeIntervalSince(t), error.localizedDescription)) } }
            s.field.text = "sade pearls"; s.find(0); try? await Task.sleep(nanoseconds: 5_000_000_000); shot("results", s)
            s.field.text = "never gonna give you up rick astley"; s.find(0); try? await Task.sleep(nanoseconds: 5_000_000_000)
            s.found = [Song(id: "dQw4w9WgXcQ", name: "Never Gonna Give You Up", artist: "Rick Astley", album: "Whenever You Need Somebody", secs: 213, art: s.found.first?.art ?? "")] + s.found; s.table.reloadData()
            for way in [true, false] {
                Jobs.shared.asleep = way; Tube.forget("dQw4w9WgXcQ"); let x = s.found[0]; Jobs.shared.drop(x.id); Jobs.shared.get(x)
                for k in 0 ..< 240 { try? await Task.sleep(nanoseconds: 250_000_000); if k == 1 { shot("going-\(way)", s) }; if let j = Jobs.shared.job(x.id) { if case .done = j.state { break }; if case .wrong = j.state { break } } }
                shot("done-\(way)", s)
                guard let j = Jobs.shared.job(x.id) else { say("no job"); continue }
                say(String(format: "%@: %@, link %.2f, song %.2f, tags %.2f", way ? "by iOS" : "by the app", "\(j.state)", j.t.link, j.t.load, j.t.make))
                if case .done(let n) = j.state {
                    let u = Jobs.folder.appendingPathComponent(n), a = AVURLAsset(url: u); let m = a.commonMetadata
                    say(String(format: "   %@: %.2f s long, playable %d, title %@, artist %@, album %@, cover %d bytes", n, a.duration.seconds, a.isPlayable ? 1 : 0, m.first { $0.commonKey == .commonKeyTitle }?.stringValue ?? "-", m.first { $0.commonKey == .commonKeyArtist }?.stringValue ?? "-", m.first { $0.commonKey == .commonKeyAlbumName }?.stringValue ?? "-", m.first { $0.commonKey == .commonKeyArtwork }?.dataValue?.count ?? 0))
                    if let p = try? AVAudioPlayer(contentsOf: u) { p.volume = 0; p.currentTime = 150; p.play(); try? await Task.sleep(nanoseconds: 700_000_000); say(String(format: "   plays from 150 s: now %.1f of %.1f", p.currentTime, p.duration)) } else { say("   the player can't open it") }
                }
            }
            say("END")
        }
    }
    @MainActor static func shot(_ n: String, _ s: UIViewController) { let v = s.view!; let i = UIGraphicsImageRenderer(bounds: v.bounds).image { _ in _ = v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }; try? i.pngData()?.write(to: URL(fileURLWithPath: NSHomeDirectory() + "/tmp/\(n).png")) }
}
extension Jobs { func drop(_ id: String) { forget(id) } }
