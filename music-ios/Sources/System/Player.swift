// Pearl. The sound. iOS plays the file itself, which costs the least; Pearl only wakes to line up the next song,
// a few seconds early, so one runs into the other.
import AVFAudio
import MediaPlayer
import UIKit

final class Player: NSObject, AVAudioPlayerDelegate {
    static let shared = Player()
    static let changed = Notification.Name("pearl.player"), moved = Notification.Name("pearl.moved"), trouble = Notification.Name("pearl.trouble")

    private(set) var queue = Queue() { didSet { if queue != oldValue { saveSoon() } } }
    private var saved: Mode
    /// What the Repeat word says. A round of Up next is a kind of Repeat.
    var mode: Mode { queue.loops ? .all : saved }
    /// What you asked for, not what the speaker does this instant.
    private(set) var isPlaying = false

    private var audio: AVAudioPlayer?
    private var held: TimeInterval = 0              // where to start, while no file is open
    private var ahead: (audio: AVAudioPlayer, track: Track, timed: Bool)?
    private var alarm: Timer?, keeper: Timer?
    private var resume = false
    private var coverFor = ""
    private let notes = DispatchQueue(label: "pearl.notes", qos: .utility)
    private let file = Library.home.appendingPathComponent("queue")

    var current: Track? { queue.current }
    var duration: TimeInterval { audio?.duration ?? current?.secs ?? 0 }
    var position: TimeInterval { audio?.currentTime ?? held }

    private override init() {
        saved = Mode(rawValue: UserDefaults.standard.integer(forKey: "mode")) ?? .all
        super.init()
        let s = AVAudioSession.sharedInstance(), nc = NotificationCenter.default
        try? s.setCategory(.playback, mode: .default, options: [])
        nc.addObserver(self, selector: #selector(interrupted(_:)), name: AVAudioSession.interruptionNotification, object: s)
        nc.addObserver(self, selector: #selector(routed(_:)), name: AVAudioSession.routeChangeNotification, object: s)
        nc.addObserver(self, selector: #selector(reset), name: AVAudioSession.mediaServicesWereResetNotification, object: s)
        nc.addObserver(self, selector: #selector(keep), name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(leave), name: UIApplication.willTerminateNotification, object: nil)
        Front.listen { [weak self] in self?.front() }
        remote()
        // the same queue, the same song, the same moment; the file is opened only when play is pressed
        if let n = try? String(contentsOf: file, encoding: .utf8), let q = Queue(note: n, Library.shared.byId) {
            queue = q
            let d = UserDefaults.standard
            if d.string(forKey: "now") == q.current?.id { held = max(0, min(d.double(forKey: "at"), (q.current?.secs ?? 0) - 1)) }
            // only the lock screen: anyone else would ask for a Player that is not finished yet
            nowPlaying()
        }
    }

    // ---------- choosing ----------

    func play(_ t: Track, from list: [Track]) {
        guard let i = list.firstIndex(of: t) else { return }
        // the song that is already on: carry on, or start it if it was resting
        queue = queue.start(list, i)
        load(play: true)
    }
    func next() { go(queue.following(mode, skipping: true)) }
    func previous() {
        if Settings.restart, position >= 3 { seek(0) } else if let i = queue.preceding(mode) { go(i) } else { seek(0) }
    }
    private func go(_ i: Int?) {
        guard let i = i else { return }
        queue = queue.reached(i)
        load(play: true)
    }
    func toggle() { isPlaying ? pause() : start() }

    func pause() {
        isPlaying = false
        drop()
        audio?.pause()
        keep()
        tell()
    }

    private func start() {
        guard current != nil else { return }
        guard let a = audio else { load(play: true, from: held); return }
        try? AVAudioSession.sharedInstance().setActive(true)
        isPlaying = a.play()
        // a call or another app may still hold the speaker for a moment
        if !isPlaying { try? AVAudioSession.sharedInstance().setActive(true); isPlaying = a.play() }
        arm()
        tell()
    }

    // ---------- how loud it is, for the light ----------

    private var most: Float = 0.02, least: Float = 0
    /// 0 to 1, against the loudest and the quietest of the last while: a quiet song moves the light as much as a loud one.
    func loud() -> CGFloat {
        guard isPlaying, let a = audio else { return 0 }
        if !a.isMeteringEnabled { a.isMeteringEnabled = true }
        a.updateMeters()
        let v = pow(10, max(a.averagePower(forChannel: 0), a.numberOfChannels > 1 ? a.averagePower(forChannel: 1) : -160) / 20)
        most = max(v, most - (most - v) * 0.006, 0.02); least = min(v, least + (most - least) * 0.012)
        return CGFloat(min(max((v - least) / max(most - least, 0.015), 0), 1))
    }
    /// Nobody looks at the light: nothing is measured.
    func unheard() { audio?.isMeteringEnabled = false }

    func seek(_ to: TimeInterval) {
        guard current != nil else { return }
        // never past the end: that would skip to the next song
        let t = max(0, min(to, duration - 0.5))
        drop()
        if let a = audio { a.currentTime = t } else { held = t }
        if isPlaying, audio?.isPlaying == false { audio?.play() }
        arm()
        nowPlaying()
        NotificationCenter.default.post(name: Player.moved, object: nil)
    }

    private static func open(_ t: Track) -> AVAudioPlayer? {
        guard let u = Places.url(t.id), let p = try? AVAudioPlayer(contentsOf: u), p.duration > 0 else { return nil }
        p.prepareToPlay()
        return p
    }

    private func load(play: Bool, from: TimeInterval = 0) {
        drop()
        audio?.delegate = nil; audio?.stop(); audio = nil
        held = 0
        var tries = 0
        while let t = current {
            if let p = Player.open(t) {
                p.delegate = self
                if tries == 0, from > 0 { p.currentTime = min(from, p.duration - 0.5) }
                audio = p
                break
            }
            NotificationCenter.default.post(name: Player.trouble, object: t)
            tries += 1
            // step over a file that can't be played, but never circle forever
            guard tries <= 5, let i = queue.following(mode, skipping: true), i != queue.at else { break }
            queue = queue.reached(i)
        }
        if play, audio != nil { start() } else { isPlaying = false; tell() }
        keep()
    }

    // ---------- one song into the next ----------

    private func drop() {
        alarm?.invalidate(); alarm = nil
        ahead?.audio.stop(); ahead = nil
    }

    private func arm() {
        drop()
        keeper?.invalidate(); keeper = nil
        guard isPlaying, let a = audio else { return }
        let wait = a.duration - a.currentTime - 6
        if wait <= 0 { ready() } else {
            alarm = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in self?.ready() }
            alarm?.tolerance = 1.5
        }
        keeper = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.keep() }
        keeper?.tolerance = 15
    }

    private func ready() {
        alarm = nil
        guard isPlaying, let a = audio, let i = queue.following(mode), let b = Player.open(queue.items[i].track) else { return }
        let left = a.duration - a.currentTime
        // an MP3 only guesses how long it is, so there the next song waits for the real end
        let timed = current.map { $0.ext != "mp3" && $0.ext != "aac" } ?? false && left > 0.05
        b.delegate = self
        ahead = (b, queue.items[i].track, timed && b.play(atTime: a.deviceCurrentTime + left))
    }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        guard p === audio else { return }
        let i = queue.following(mode)
        if let i = i, let n = ahead, queue.items[i].track == n.track {
            ahead = nil
            audio = n.audio
            queue = queue.reached(i)
            if !n.timed { n.audio.play() }
            arm(); keep(); tell()
        } else if let i = i {
            queue = queue.reached(i)
            load(play: true)
        } else {
            drop()
            isPlaying = false
            p.currentTime = 0
            keep(); tell()
        }
    }
    func audioPlayerDecodeErrorDidOccur(_ p: AVAudioPlayer, error: Error?) {
        guard p === audio else { return }
        NotificationCenter.default.post(name: Player.trouble, object: current)
        next()
    }

    // ---------- up next ----------

    private func arrange(_ q: Queue) { queue = q; arm(); tell() }
    func pick(_ t: Track, next: Bool = false) {
        // nothing is playing yet: the first song picked is the one that starts
        if queue.at < 0 { play(t, from: [t]) } else { arrange(queue.add(t, next: next)) }
    }
    func unpick(_ t: Track) { if let i = queue.upcoming.first(where: { queue.items[$0].track == t }) { arrange(queue.remove(i)) } }
    func movePick(_ from: Int, _ to: Int) {
        let u = queue.upcoming
        if u.indices.contains(from), u.indices.contains(to) { arrange(queue.move(u[from], u[to])) }
    }
    func playPick(_ t: Track) {
        guard let i = queue.upcoming.first(where: { queue.items[$0].track == t }) else { return }
        if queue.loops { go(i) } else { queue = queue.move(i, queue.at + 1); go(queue.at + 1) }
    }
    func clearUpNext() { arrange(queue.clear()) }
    func loopUpNext(_ on: Bool) {
        if on, saved == .one { save(.all) }
        arrange(on ? queue.loop() : queue.unloop())
    }
    func cycleMode() {
        let m = mode.next
        if queue.loops, m != .all { queue = queue.unloop() }
        save(m)
        arm(); tell()
    }
    private func save(_ m: Mode) { saved = m; UserDefaults.standard.set(m.rawValue, forKey: "mode") }

    /// Songs that are gone from the phone leave the queue. The playing one hands over to the next.
    func libraryChanged() {
        guard queue.at >= 0 else { return }
        let r = queue.keeping(Library.shared.byId)
        queue = r.queue
        if r.lost { load(play: isPlaying) } else { arm(); tell() }
    }

    // ---------- calls, alarms, unplugged headphones ----------

    @objc private func interrupted(_ n: Notification) {
        let i = n.userInfo ?? [:]
        guard let type = (i[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init) else { return }
        let go = (i[AVAudioSessionInterruptionOptionKey] as? UInt).map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
        DispatchQueue.main.async {
            if type == .began { let was = self.isPlaying; if was { self.pause() }; self.resume = was || self.resume }
            else { if self.resume, go { self.start() }; self.resume = false }
        }
    }
    @objc private func routed(_ n: Notification) {
        let why = (n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
        DispatchQueue.main.async {
            // headphones out: stop, never play to the room
            if why == .oldDeviceUnavailable { if self.isPlaying { self.pause() } } else if self.ahead != nil { self.arm() }
        }
    }
    @objc private func reset() {
        DispatchQueue.main.async {
            let was = self.isPlaying, at = self.position
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            if self.audio != nil { self.load(play: was, from: at) }
        }
    }

    // ---------- lock screen and headphone buttons ----------

    private func remote() {
        let c = MPRemoteCommandCenter.shared()
        func on(_ x: MPRemoteCommand, _ go: @escaping () -> Void) { x.addTarget { [weak self] _ in guard self?.current != nil else { return .noActionableNowPlayingItem }; go(); return .success } }
        on(c.playCommand) { [weak self] in if self?.isPlaying == false { self?.toggle() } }
        on(c.pauseCommand) { [weak self] in if self?.isPlaying == true { self?.toggle() } }
        on(c.togglePlayPauseCommand) { [weak self] in self?.toggle() }
        on(c.nextTrackCommand) { [weak self] in self?.next() }
        on(c.previousTrackCommand) { [weak self] in self?.previous() }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(e.positionTime)
            return .success
        }
    }

    private func nowPlaying() {
        Front.tell(current, at: position, secs: duration, playing: isPlaying)
        let c = MPNowPlayingInfoCenter.default()
        guard let t = current else { c.nowPlayingInfo = nil; coverFor = ""; return }
        var i: [String: Any] = [
            MPMediaItemPropertyTitle: t.name, MPMediaItemPropertyArtist: t.who, MPMediaItemPropertyAlbumTitle: t.album,
            MPMediaItemPropertyPlaybackDuration: duration, MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if coverFor == t.artKey, let old = c.nowPlayingInfo?[MPMediaItemPropertyArtwork] { i[MPMediaItemPropertyArtwork] = old } else {
            // opened only when the lock screen asks, at the size it asks for
            i[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: CGSize(width: 600, height: 600)) { s in Art.file(t, px: max(s.width, s.height)) ?? Art.letter(t, side: max(s.width, s.height), radius: 0) }
            coverFor = t.artKey
        }
        c.nowPlayingInfo = i
    }

    private func tell() {
        nowPlaying()
        NotificationCenter.default.post(name: Player.changed, object: nil)
    }

    // ---------- remembered ----------

    private var saving: DispatchWorkItem?
    /// Moving a song sends many small steps; the queue is written once they stop.
    private func saveSoon() {
        saving?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.saving = nil
            let q = self.queue
            self.notes.async { try? (q.at < 0 ? "" : q.note).write(to: self.file, atomically: true, encoding: .utf8) }
        }
        saving = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }

    /// The widgets, from scratch: one was added, or the app has just come back.
    func front() { Front.tell(current, at: position, secs: duration, playing: isPlaying, anyway: true) }
    @objc private func leave() { keep(); Front.quit(at: position) }

    /// The moment is written every half a minute too, so even a sudden stop loses only seconds.
    @objc private func keep() {
        let d = UserDefaults.standard
        d.set(current?.id, forKey: "now")
        d.set(position, forKey: "at")
        if UIApplication.shared.applicationState == .background || !isPlaying { let w = saving; w?.perform(); w?.cancel() }
    }
}
