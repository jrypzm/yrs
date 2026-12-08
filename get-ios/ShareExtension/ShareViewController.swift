// The share-sheet entry "yrs. get".
//
// When you tap Share in Opaline (or Safari, or the YouTube app) and choose "yrs. get", iOS hands
// this extension the thing you shared — usually a YouTube link, sometimes a line of text with a
// link in it. All this does is dig out that link and pass it to the main app through the
// yrsget:// URL scheme; the app then finds the audio and downloads it.
//
// Why not download here? Share extensions are given very little memory and are killed quickly.
// YouTubeKit's on-device extraction would be fragile inside that budget, and the download queue
// and your chosen save folder live in the app. So this stays tiny and just opens the app.

import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        // a small "handing off" card over a dimmed backdrop, so the brief moment reads as intentional
        view.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        let card = PaddedLabel()
        card.text = "Opening yrs. get…"
        card.font = .systemFont(ofSize: 15, weight: .semibold)
        card.textColor = .white
        card.backgroundColor = UIColor(white: 0.12, alpha: 1)
        card.textAlignment = .center
        card.layer.cornerRadius = 12
        card.layer.masksToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.heightAnchor.constraint(equalToConstant: 50),
            card.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        extractLink { [weak self] link in
            guard let self = self else { return }
            if let link = link, let handoff = self.handoffURL(for: link) {
                self.openMainApp(handoff)
            }
            // close the sheet a beat later, after the app has had a chance to come forward
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            }
        }
    }

    // MARK: pull a usable link out of the shared item

    private func extractLink(_ done: @escaping (String?) -> Void) {
        let urlType = UTType.url.identifier                               // "public.url"
        let textTypes = [UTType.plainText.identifier, UTType.text.identifier]
        let providers = ((extensionContext?.inputItems as? [NSExtensionItem]) ?? [])
            .flatMap { $0.attachments ?? [] }

        // Prefer a real URL attachment (what Safari / most apps share).
        if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(urlType) }) {
            p.loadItem(forTypeIdentifier: urlType, options: nil) { value, _ in
                let s = (value as? URL)?.absoluteString ?? (value as? String)
                DispatchQueue.main.async { done(s.flatMap(Self.firstLink)) }
            }
            return
        }
        // Otherwise, text that contains a link ("check this out: https://youtu.be/…").
        if let type = textTypes.first(where: { id in providers.contains { $0.hasItemConformingToTypeIdentifier(id) } }),
           let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) {
            p.loadItem(forTypeIdentifier: type, options: nil) { value, _ in
                let s = (value as? String) ?? (value as? URL)?.absoluteString
                DispatchQueue.main.async { done(s.flatMap(Self.firstLink)) }
            }
            return
        }
        done(nil)
    }

    /// First http(s) link inside a shared string.
    private static func firstLink(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") {
            return s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).first.map(String.init)
        }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue),
           let match = detector.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let range = Range(match.range, in: s) {
            return String(s[range])
        }
        return s   // a bare video id, say — the app handles that too
    }

    // MARK: hand off to the app

    private func handoffURL(for link: String) -> URL? {
        // encode the whole link into one query value (so its own ? & = survive the trip)
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let enc = link.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "yrsget://download?url=\(enc)")
    }

    /// Open the containing app from inside the extension. `UIApplication.shared` is off-limits in an
    /// extension, so walk the responder chain to whoever answers `openURL:` (that's UIApplication).
    private func openMainApp(_ url: URL) {
        let selector = NSSelectorFromString("openURL:")
        var responder: UIResponder? = self
        while let r = responder {
            if r.responds(to: selector) {
                r.perform(selector, with: url)
                return
            }
            responder = r.next
        }
        extensionContext?.open(url, completionHandler: nil)   // fallback
    }
}

/// A label with a little inset, so the card isn't cramped against the text.
private final class PaddedLabel: UILabel {
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + 40, height: s.height + 24)
    }
}
