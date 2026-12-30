// Diver's share button. Share a video from YouTube, Opalin or anywhere, and it downloads by itself; a small card shows it and goes away.
//
// If iOS lets it, the song goes straight into Diver's folder and nobody has to leave the app they are in. If not, or if the song is a long
// one, it opens Diver, which does it there.
import AudioToolbox
import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController) final class ShareViewController: UIViewController {
    let card = UIView(), art = UIImageView(), sea = UIView(), wet = UIImageView(), name = UILabel(), who = UILabel(), tick = CAShapeLayer()
    private var work: Task<Void, Never>?, part: CGFloat = 0
    /// For the tests: a link without another app.
    var text: String?, den: URL?
    var ended: ((String) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .clear; overrideUserInterfaceStyle = .dark
        card.backgroundColor = UIColor(red: 0.051, green: 0.063, blue: 0.078, alpha: 1); card.layer.cornerRadius = 22; card.layer.cornerCurve = .continuous; card.layer.shadowOpacity = 0.4; card.layer.shadowRadius = 24
        art.backgroundColor = .black; art.layer.cornerRadius = 8; art.clipsToBounds = true; art.contentMode = .scaleAspectFill; sea.clipsToBounds = true; sea.addSubview(wet); art.addSubview(sea)
        name.font = UIFont(name: "Inter-Medium", size: 16.5) ?? .systemFont(ofSize: 16.5, weight: .medium); name.textColor = .white; name.text = "Diver"
        who.font = UIFont(name: "Inter-Regular", size: 14) ?? .systemFont(ofSize: 14); who.textColor = UIColor(red: 0.53, green: 0.56, blue: 0.60, alpha: 1); who.text = "One moment"
        let p = UIBezierPath(); p.move(to: CGPoint(x: 2, y: 8)); p.addLine(to: CGPoint(x: 7, y: 13)); p.addLine(to: CGPoint(x: 18, y: 2)); tick.path = p.cgPath; tick.strokeColor = UIColor(red: 0.17, green: 0.71, blue: 1, alpha: 1).cgColor; tick.fillColor = nil; tick.lineWidth = 2.6; tick.lineCap = .square; tick.isHidden = true
        view.addSubview(card); for v in [art, name, who] { card.addSubview(v) }; card.layer.addSublayer(tick)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(away)))
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews(); let w = view.bounds.width - 24, h: CGFloat = 92
        card.bounds.size = CGSize(width: w, height: h); card.center = CGPoint(x: view.bounds.midX, y: view.bounds.height - max(view.safeAreaInsets.bottom, 12) - h / 2)
        art.frame = CGRect(x: 18, y: 18, width: 56, height: 56); name.frame = CGRect(x: 90, y: 24, width: w - 90 - 56, height: 22); who.frame = CGRect(x: 90, y: 49, width: w - 90 - 56, height: 19); tick.frame = CGRect(x: w - 20 - 20, y: 38, width: 20, height: 16); water()
    }
    private func water() { sea.frame = CGRect(x: 0, y: 56 * part, width: 56, height: 56 * (1 - part)); wet.frame = CGRect(x: 0, y: -56 * part, width: 56, height: 56) }
    override func viewWillAppear(_ a: Bool) { super.viewWillAppear(a); view.layoutIfNeeded(); card.transform = CGAffineTransform(translationX: 0, y: 140); UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0) { self.card.transform = .identity } }
    override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); if work == nil { work = Task { @MainActor in await go() } } }

    @objc private func away() { work?.cancel(); close("closed") }
    private var gone = false
    private func close(_ how: String, _ wait: Double = 0) {
        guard !gone else { return }; gone = true
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            UIView.animate(withDuration: 0.22, animations: { self.card.transform = CGAffineTransform(translationX: 0, y: 140); self.card.alpha = 0 }) { _ in self.ended?(how); self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil) }
        }
    }
    private func sorry(_ s: String) { who.text = s; AudioServicesPlaySystemSound(1521); close(s, 2.2) }

    @MainActor private func go() async {
        let t = text != nil ? text! : await shared(); guard let id = Tube.number(t) else { sorry("That isn’t a YouTube link"); return }
        guard let home = den ?? Self.home() else { hand(id); return }
        let shelf = home.appendingPathComponent("Library/Application Support/Diver"), songs = home.appendingPathComponent("Documents"), fm = FileManager.default
        if let l = (try? JSONDecoder().decode([Bring.Line].self, from: Data(contentsOf: shelf.appendingPathComponent("songs.json"))))?.first(where: { $0.song.id == id && !$0.file.isEmpty }), fm.fileExists(atPath: songs.appendingPathComponent(l.file).path) { name.text = l.song.name; tick.isHidden = false; who.text = "Already downloaded"; close("had", 1.2); return }
        do {
            let (l, plain) = try await Tube.link(id); name.text = plain.name; who.text = plain.artist
            guard l.size < 40 << 20 else { hand(id); return }
            // its proper name and cover are looked up while it is already on its way
            async let both: (Song, Data?) = { let s = await Tube.better(plain); return (s, await Bring.cover(s)) }()
            if let u = plain.cover(168) { Task { @MainActor in if let (d, _) = try? await Tube.line.data(from: u), let i = UIImage(data: d) { art.image = i; wet.image = Bring.sunk(i); water() } } }
            let raw = fm.temporaryDirectory.appendingPathComponent(id + ".part")
            _ = try await Tube.fetch(id, to: raw) { p in DispatchQueue.main.async { self.part = CGFloat(min(p, 1)); UIView.animate(withDuration: 0.2, delay: 0, options: [.curveLinear, .beginFromCurrentState]) { self.water() } } }
            let (s, c) = await both; name.text = s.name; try fm.createDirectory(at: shelf, withIntermediateDirectories: true)
            guard let f = await Task.detached(operation: { Bring.finish(s, raw, c, songs, shelf.appendingPathComponent(id + ".jpg")) }).value else { hand(id); return }
            try JSONEncoder().encode(Bring.Line(song: s, file: f, shown: true)).write(to: shelf.appendingPathComponent("in-\(id).json"), options: .atomic)
            part = 1; UIView.animate(withDuration: 0.2) { self.water() }; tick.isHidden = false; who.text = "Saved"; AudioServicesPlaySystemSound(1519); close("saved", 0.9)
        } catch is CancellationError {} catch { sorry(error is Tube.Trouble ? error.localizedDescription : "No internet") }
    }
    /// Diver's own folder, if iOS lets this look for it and write there.
    private static func home() -> URL? {
        let fm = FileManager.default
        for base in ["/var/mobile/Containers/Data/Application", "/private/var/mobile/Containers/Data/Application"] {
            for n in (try? fm.contentsOfDirectory(atPath: base)) ?? [] {
                let u = URL(fileURLWithPath: base).appendingPathComponent(n)
                guard NSDictionary(contentsOf: u.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist"))?["MCMMetadataIdentifier"] as? String == "com.yrs.diver" else { continue }
                let t = u.appendingPathComponent("Documents/.try"); guard (try? Data([1]).write(to: t)) != nil else { continue }
                try? fm.removeItem(at: t); return u
            }
        }
        return nil
    }
    /// Over to Diver itself. Whoever up the line can open a link does it; this button may not by itself.
    private func hand(_ id: String) {
        guard let u = URL(string: "diver://get?v=\(id)") else { return }
        let s = NSSelectorFromString("openURL:"); var r: UIResponder? = self, done = false
        while let x = r { if x !== self, x.responds(to: s) { x.perform(s, with: u); done = true; break }; r = x.next }
        if !done { extensionContext?.open(u, completionHandler: nil) }
        close("opened Diver", 0.4)
    }
    private func shared() async -> String {
        let all = ((extensionContext?.inputItems as? [NSExtensionItem]) ?? []).flatMap { i in (i.attachments ?? []).map { $0 } }; var t = ((extensionContext?.inputItems as? [NSExtensionItem]) ?? []).compactMap { $0.attributedContentText?.string }.joined(separator: " ")
        for k in [UTType.url.identifier, UTType.plainText.identifier, UTType.text.identifier] {
            for p in all where p.hasItemConformingToTypeIdentifier(k) {
                let v = await withCheckedContinuation { (c: CheckedContinuation<String, Never>) in p.loadItem(forTypeIdentifier: k, options: nil) { v, _ in c.resume(returning: (v as? URL)?.absoluteString ?? (v as? String) ?? (v as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "") } }
                t += " " + v; if Tube.number(t) != nil { return t }
            }
        }
        return t
    }
}
