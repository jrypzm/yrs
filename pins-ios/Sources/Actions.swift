// Everything you can do with a pin, in one place, so the grid's long-press menu, the pin page's ⋯ menu,
// double-tap and VoiceOver all behave the same: save (with Undo and Change), hide, share, copy, read the text
// in the picture, find look-alikes in your saves and mix related pins.

import UIKit

@MainActor
enum PinActions {
    // MARK: saving

    /// Saves to `board`, then "Saved to Recipes · Change · Undo" for four seconds.
    static func save(_ pin: Pin, to board: Board, from vc: UIViewController) {
        let window = vc.view.window
        Task { [weak vc] in
            do {
                let newID = try await API.save(pin.id, to: board.id)
                LastBoard.set(board)
                // remember the copy Pinterest made (its own id), so Rediscover and Undo act on your copy
                let mine = newID.map { pin.withID($0, boardID: board.id) } ?? pin
                Saved.record([mine], board: board.name, boardID: board.id)
                Feel.saved()
                Feel.celebrate(board: board.id, in: window)
                Toast.show("Saved to \(board.name)", actions: [
                    ("Change", { [weak vc] in if let vc { change(pin, savedID: newID, from: vc) } }),
                    ("Undo", { [weak vc] in undo(pin, savedID: newID, board: board, from: vc) }),
                ], in: window)
            } catch {
                Feel.failed()
                Toast.show("Couldn't save — \(describe(error))", actions: [
                    ("Retry", { [weak vc] in if let vc { save(pin, to: board, from: vc) } }),
                ], in: window)
            }
            _ = vc
        }
    }

    /// Saves to the board you last saved to (or asks which board, the first time). The pin glyph pops at `point`.
    static func saveToLast(_ pin: Pin, from vc: UIViewController, at point: CGPoint? = nil, in view: UIView? = nil) {
        if PrivateMode.active {                          // in the private section, double-tap keeps it there
            if let p = point, let v = view { Feel.burst(at: p, in: v) }
            keepPrivately(pin, from: vc)
            return
        }
        guard Account.isSignedIn else { vc.flash("Sign in to save pins to your boards."); return }
        if let p = point, let v = view { Feel.burst(at: p, in: v) }
        if let b = LastBoard.current { save(pin, to: b, from: vc) } else { pickBoard(pin, from: vc) }
    }

    static func keepPrivately(_ pin: Pin, from vc: UIViewController) {
        Vault.keep(pin)
        Feel.saved()
        Toast.show("Kept privately", actions: [("Undo", { Vault.remove(pin) })], in: vc.view.window)
    }

    static func pickBoard(_ pin: Pin, from vc: UIViewController) {
        let picker = BoardPickerVC(title: "Save to a board") { [weak vc] board in
            guard let board, let vc else { return }
            save(pin, to: board, from: vc)
        }
        vc.present(UINavigationController(rootViewController: picker), animated: true)
    }

    private static func undo(_ pin: Pin, savedID: String?, board: Board, from vc: UIViewController?) {
        guard let id = savedID, !id.isEmpty else {
            vc?.flash("Pinterest didn't say which copy it made, so remove it from \(board.name) by hand.")
            return
        }
        Task { [weak vc] in
            do { try await API.deletePin(id); Saved.forget(pin); vc?.flash("Removed from \(board.name).") }
            catch { vc?.flash("Couldn't undo — \(describe(error))") }
        }
    }

    private static func change(_ pin: Pin, savedID: String?, from vc: UIViewController) {
        guard let id = savedID, !id.isEmpty else { pickBoard(pin, from: vc); return }
        let picker = BoardPickerVC(title: "Move it to…") { [weak vc] b in
            guard let b else { return }
            Task { [weak vc] in
                do {
                    try await API.movePin(id, to: b.id)
                    LastBoard.set(b)
                    Saved.record([pin.withID(id, boardID: b.id)], board: b.name, boardID: b.id)
                    vc?.flash("Moved to \(b.name).")
                } catch { vc?.flash("Couldn't move — \(describe(error))") }
            }
        }
        vc.present(UINavigationController(rootViewController: picker), animated: true)
    }

    // MARK: hiding

    /// Hides the pin from every feed, with Undo, and an offer to hide everything from its site or person.
    static func hide(_ pin: Pin, from vc: UIViewController) {
        Hidden.hide(pin)
        var acts: [(String, () -> Void)] = [("Undo", { Hidden.unhide(pin) })]
        if !pin.domain.isEmpty || !pin.user.isEmpty {
            acts.append(("More…", { [weak vc] in if let vc { moreToHide(pin, from: vc) } }))
        }
        Toast.show("Hidden. You'll see less like this.", actions: acts, in: vc.view.window)
    }

    static func moreToHide(_ pin: Pin, from vc: UIViewController) {
        let a = UIAlertController(title: "Hide more like this", message: "Hidden sites and people can be shown again in Settings.", preferredStyle: .actionSheet)
        if !pin.domain.isEmpty {
            a.addAction(UIAlertAction(title: "Hide everything from \(pin.domain)", style: .destructive) { [weak vc] _ in
                Hidden.mute(domain: pin.domain); vc?.flash("Pins from \(pin.domain) are hidden.")
            })
        }
        if !pin.user.isEmpty {
            a.addAction(UIAlertAction(title: "Hide everything from @\(pin.user)", style: .destructive) { [weak vc] _ in
                Hidden.mute(user: pin.user); vc?.flash("Pins from @\(pin.user) are hidden.")
            })
        }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.popoverPresentationController?.sourceView = vc.view
        vc.present(a, animated: true)
    }

    // MARK: sharing

    static func link(_ pin: Pin) -> String? { pin.page?.absoluteString ?? pin.linkURL?.absoluteString ?? pin.detailPicture?.url }

    static func share(_ pin: Pin, from vc: UIViewController, source: UIView? = nil) {
        var items: [Any] = []
        if let u = pin.page ?? pin.linkURL { items.append(u) }
        let r = pin.detailPicture.map { PictureRequest.fit($0.url, maxPoints: 1200, scale: 1) }
        if let r, let img = Pictures.shared.cached(r) { items.append(img) }
        else if let g = pin.gridPicture(sharp: true), let img = Pictures.shared.cached(PictureRequest.fit(g.url, maxPoints: 700, scale: 1)) { items.append(img) }
        if items.isEmpty, let s = link(pin) { items.append(s) }
        if !pin.title.isEmpty { items.insert(pin.title, at: 0) }
        let s = UIActivityViewController(activityItems: items, applicationActivities: nil)
        s.popoverPresentationController?.sourceView = source ?? vc.view
        vc.present(s, animated: true)
    }

    static func copyLink(_ pin: Pin, from vc: UIViewController) {
        guard let s = link(pin) else { vc.flash("This pin has no link."); return }
        UIPasteboard.general.string = s
        vc.flash("Link copied.")
    }

    // MARK: picture smarts

    /// Reads the text in the picture (or in slide `slide`) and shows it in a half-height sheet you can copy from.
    static func readText(_ pin: Pin, slide: Int = 0, from vc: UIViewController) {
        let sheet = TextSheetVC()
        if let s = sheet.sheetPresentationController {
            s.detents = [.medium(), .large()]
            s.prefersGrabberVisible = true
        }
        vc.present(sheet, animated: true)
        let url = pin.isGallery && pin.slides.indices.contains(slide) ? pin.slides[slide] : pin.detailPicture?.url
        Task { [weak sheet] in
            guard let u = url, let cg = await Looks.image(u, maxPx: 1600) else { sheet?.show(nil); return }
            let t = await Looks.text(cg, accurate: true)
            if !t.isEmpty { PictureText.set(pin, t) }
            sheet?.show(t)
        }
    }

    /// Pins among your saves that look like this one (Vision feature prints, at most 150 compared).
    static func similarInSaves(_ pin: Pin, from vc: UIViewController) {
        let pool = Array(Saved.all.filter { $0.imageKey != pin.imageKey }.prefix(150))
        guard !pool.isEmpty else { vc.flash("Open your boards first, so the app knows what you've saved."); return }
        let a = UIAlertController(title: "Looking through your saves", message: "0 of \(pool.count)", preferredStyle: .alert)
        let job = Task { [weak vc, weak a] in
            guard let u = pin.gridPicture(sharp: true)?.url, let cg = await Looks.image(u, maxPx: 300),
                  let target = await Looks.featurePrint(cg) else {
                a?.dismiss(animated: true) { vc?.flash("Couldn't read this picture.") }
                return
            }
            var scored: [(Pin, Float)] = []
            for (i, p) in pool.enumerated() {
                if Task.isCancelled { return }
                a?.message = "\(i + 1) of \(pool.count)"
                guard let pu = p.gridPicture(sharp: false)?.url, let pc = await Looks.image(pu, maxPx: 300),
                      let fp = await Looks.featurePrint(pc) else { continue }
                scored.append((p, Looks.distance(target, fp)))
            }
            let best = scored.sorted { $0.1 < $1.1 }.prefix(40).map(\.0)
            a?.dismiss(animated: true) {
                guard let vc else { return }
                if best.isEmpty { vc.flash("Nothing to compare yet."); return }
                vc.navigationController?.pushViewController(GridVC.local("Looks like this", best), animated: true)
            }
        }
        a.addAction(UIAlertAction(title: "Stop", style: .cancel) { _ in job.cancel() })
        vc.present(a, animated: true)
    }

    /// Related pins for several pins at once, the ones they share first.
    static func moreLikeThese(_ pins: [Pin], from vc: UIViewController) {
        guard !pins.isEmpty else { return }
        vc.flash("Finding pins like these…")
        Task { [weak vc] in
            var lists: [[Pin]] = []
            for p in pins.prefix(4) {
                var l = (try? await API.related(p, nil))?.items ?? []
                if l.isEmpty, !p.title.isEmpty { l = (try? await API.search(p.title, nil))?.items ?? [] }
                lists.append(l)
            }
            let mixed = Mix.shared(lists, excluding: Set(pins.map(\.imageKey)))
            guard let vc else { return }
            if mixed.isEmpty { vc.flash("Pinterest had nothing like these."); return }
            vc.navigationController?.pushViewController(GridVC.local("More like these", mixed), animated: true)
        }
    }

    // MARK: the menu

    /// The long-press / ⋯ menu, most-used first: save to your last board, save to…, download, share, copy link,
    /// more like this, copy text, similar in your saves, not for me; then whatever the screen adds.
    static func menu(for pin: Pin, slide: Int = 0, in vc: UIViewController, openMore: (() -> Void)?, extra: [UIMenuElement] = []) -> UIMenu {
        var top: [UIMenuElement] = []
        if PrivateMode.active {
            if Vault.contains(pin) {
                top.append(UIAction(title: "Remove from private", image: UIImage(systemName: "lock.slash"), attributes: .destructive) { [weak vc] _ in
                    Vault.remove(pin); vc?.flash("Removed from private.")
                })
            } else {
                top.append(UIAction(title: "Keep privately", image: UIImage(systemName: "lock.fill")) { [weak vc] _ in
                    if let vc { keepPrivately(pin, from: vc) }
                })
            }
        }
        if Account.isSignedIn {
            if let b = LastBoard.current {
                top.append(UIAction(title: "Save to \(b.name)", image: UIImage(systemName: "pin.fill")) { [weak vc] _ in
                    if let vc { save(pin, to: b, from: vc) }
                })
            }
            top.append(UIAction(title: "Save to board…", image: UIImage(systemName: "rectangle.stack.badge.plus")) { [weak vc] _ in
                if let vc { pickBoard(pin, from: vc) }
            })
        }
        top.append(UIAction(title: pin.isVideo ? "Save video to Photos" : "Save to Photos", image: UIImage(systemName: "square.and.arrow.down")) { [weak vc] _ in
            if let vc { PhotoSaver.save(pin, from: vc) }
        })
        var middle: [UIMenuElement] = [
            UIAction(title: "Share…", image: UIImage(systemName: "square.and.arrow.up")) { [weak vc] _ in if let vc { share(pin, from: vc) } },
            UIAction(title: "Copy link", image: UIImage(systemName: "link")) { [weak vc] _ in if let vc { copyLink(pin, from: vc) } },
        ]
        if let openMore {
            middle.append(UIAction(title: "More like this", image: UIImage(systemName: "sparkles")) { _ in openMore() })
        }
        if !pin.isVideo {
            middle.append(UIAction(title: "Copy text in picture", image: UIImage(systemName: "text.viewfinder")) { [weak vc] _ in
                if let vc { readText(pin, slide: slide, from: vc) }
            })
        }
        if Saved.count > 0 {
            middle.append(UIAction(title: "Similar in my saves", image: UIImage(systemName: "square.stack.3d.up")) { [weak vc] _ in
                if let vc { similarInSaves(pin, from: vc) }
            })
        }
        var hideItems: [UIMenuElement] = [
            UIAction(title: "Not for me", image: UIImage(systemName: "eye.slash")) { [weak vc] _ in if let vc { hide(pin, from: vc) } },
        ]
        if !pin.domain.isEmpty {
            hideItems.append(UIAction(title: "Hide everything from \(pin.domain)", image: UIImage(systemName: "globe")) { [weak vc] _ in
                Hidden.mute(domain: pin.domain); vc?.flash("Pins from \(pin.domain) are hidden.")
            })
        }
        if !pin.user.isEmpty {
            hideItems.append(UIAction(title: "Hide everything from @\(pin.user)", image: UIImage(systemName: "person.crop.circle.badge.xmark")) { [weak vc] _ in
                Hidden.mute(user: pin.user); vc?.flash("Pins from @\(pin.user) are hidden.")
            })
        }
        var children: [UIMenuElement] = [
            UIMenu(title: "", options: .displayInline, children: top),
            UIMenu(title: "", options: .displayInline, children: middle),
            UIMenu(title: "", options: .displayInline, children: hideItems),
        ]
        if !extra.isEmpty { children.append(UIMenu(title: "", options: .displayInline, children: extra)) }
        return UIMenu(title: "", children: children)
    }
}

/// A half-height sheet with the text read from a picture: select any part, or copy it all.
final class TextSheetVC: UIViewController {
    private let text = UITextView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let copy = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.08, alpha: 1)
        let title = UILabel()
        title.text = "Text in picture"
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.textColor = .white
        var cfg = UIButton.Configuration.filled()
        cfg.cornerStyle = .capsule
        cfg.baseBackgroundColor = Style.accent
        cfg.baseForegroundColor = .white
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
        var t = AttributedString("Copy all")
        t.font = .systemFont(ofSize: 15, weight: .semibold)
        cfg.attributedTitle = t
        copy.configuration = cfg
        copy.isEnabled = false
        copy.alpha = 0.4
        copy.addTarget(self, action: #selector(copyAll), for: .touchUpInside)
        text.backgroundColor = .clear
        text.textColor = Style.text
        text.font = .systemFont(ofSize: 16)
        text.isEditable = false
        text.isSelectable = true
        text.dataDetectorTypes = [.link, .phoneNumber]
        text.linkTextAttributes = [.foregroundColor: UIColor(red: 1, green: 0.27, blue: 0.23, alpha: 1), .underlineStyle: NSUnderlineStyle.single.rawValue]
        text.text = "Reading the picture…"
        spinner.color = .white
        spinner.startAnimating()
        for v in [title, copy, text, spinner] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(v) }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            copy.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            copy.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            copy.heightAnchor.constraint(equalToConstant: 36),
            text.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 14),
            text.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            text.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            text.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 60),
        ])
    }

    /// nil: the picture couldn't be read; empty: no text found.
    func show(_ s: String?) {
        loadViewIfNeeded()
        spinner.stopAnimating()
        guard let s, !s.isEmpty else {
            text.text = s == nil ? "Couldn't load the picture. Check your connection and try again." : "No text found in this picture."
            return
        }
        text.text = s
        copy.isEnabled = true
        copy.alpha = 1
        UIAccessibility.post(notification: .screenChanged, argument: text)
    }

    @objc private func copyAll() {
        UIPasteboard.general.string = text.text
        flash("Copied.")
    }
}
