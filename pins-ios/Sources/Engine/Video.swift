// Video that plays right in the pin, like Pinterest: no extra screen, one shared player for the whole app
// (so a 2 GB phone never holds two decoders), the small HEVC copy first (the iPhone 6s decodes HEVC in
// hardware), falling back through MP4 to the HLS stream if a copy won't play.

import AVFoundation
import AVKit
import UIKit

/// A view whose layer is a video layer. The pin's picture stays on top until the first frame is ready, so
/// there's never a black flash.
final class InlineVideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    let poster = UIImageView()
    private var readyObs: NSKeyValueObservation?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
        poster.contentMode = .scaleAspectFit
        addSubview(poster)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        poster.frame = bounds
    }

    func attach(_ player: AVPlayer?) {
        playerLayer.player = player
        poster.isHidden = false
        readyObs = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] l, _ in
            let ready = l.isReadyForDisplay
            Task { @MainActor in if ready { self?.poster.isHidden = true } }
        }
    }

    func detach() {
        readyObs = nil
        playerLayer.player = nil
        poster.isHidden = false
    }
}

/// The app's one video player.
@MainActor
final class Player {
    static let shared = Player()

    let player: AVQueuePlayer = {
        let p = AVQueuePlayer()
        p.automaticallyWaitsToMinimizeStalling = true
        p.preventsDisplaySleepDuringVideoPlayback = true
        return p
    }()
    private var looper: AVPlayerLooper?
    private var statusObs: NSKeyValueObservation?
    private var candidates: [String] = []
    private(set) var pinID: String?
    /// A video is floating in picture-in-picture (so leaving its pin or the app doesn't stop it).
    var pipActive = false
    /// The picture-in-picture controller while a video floats (so it outlives the pin page that started it).
    var pipHold: AnyObject?
    /// The inline view showing the video (gone or off screen once its pin page is closed).
    weak var surface: UIView?
    var onScreen: Bool { surface?.window != nil }
    private var started = Date()
    var onError: ((String) -> Void)?

    /// Starts `pin`'s video (or keeps it going if it's already this pin's). The size is what's shown, in pixels.
    func play(_ pin: Pin, widthPx: Int, autoplay: Bool = true) {
        guard let v = pin.video else { return }
        if pinID == pin.id, looper != nil {
            if autoplay { player.play() }
            return
        }
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        pinID = pin.id
        candidates = v.playable(maxWidth: Adapt.videoWidth(widthPx))
        started = Date()
        next(autoplay: autoplay)
    }

    private func next(autoplay: Bool) {
        guard !candidates.isEmpty, let u = URL(string: candidates.removeFirst()) else {
            Diag.videoError = "No copy of this video would play."
            onError?("This video won't play here. Try opening it in Pinterest.")
            return
        }
        let asset = AVURLAsset(url: u, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": safariUA]])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = Adapt.lean ? 4 : 8
        if lowRAM { item.preferredMaximumResolution = CGSize(width: 1280, height: 1280) }
        player.removeAllItems()
        looper = AVPlayerLooper(player: player, templateItem: item)
        statusObs = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            let failed = it.status == .failed
            let msg = it.error?.localizedDescription
            Task { @MainActor in
                guard let self else { return }
                if failed {
                    Diag.videoError = "\(u.lastPathComponent): \(msg ?? "failed")"
                    self.looper = nil
                    self.next(autoplay: autoplay)
                }
            }
        }
        watchFirstFrame()
        player.isMuted = Prefs.startMuted
        if autoplay { player.play() }
    }

    private var timeObs: Any?
    private func watchFirstFrame() {
        if let t = timeObs { player.removeTimeObserver(t) }
        let start = started
        timeObs = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] time in
            guard time.seconds > 0.01 else { return }
            Task { @MainActor in
                guard let self, let t = self.timeObs else { return }
                Diag.lastVideoStart = Date().timeIntervalSince(start)
                self.player.removeTimeObserver(t)
                self.timeObs = nil
            }
        }
    }

    func toggle() { player.timeControlStatus == .paused ? player.play() : player.pause() }
    func pause() { player.pause() }

    func stop() {
        player.pause()
        looper?.disableLooping()
        looper = nil
        statusObs = nil
        if let t = timeObs { player.removeTimeObserver(t); timeObs = nil }
        player.removeAllItems()
        pinID = nil
    }

    /// Full screen, same player (nothing reloads, it carries on from where it was).
    func fullScreen(from vc: UIViewController) {
        let p = AVPlayerViewController()
        p.player = player
        p.entersFullScreenWhenPlaybackBegins = false
        vc.present(p, animated: true)
    }
}
