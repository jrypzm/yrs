// A brief, non-blocking confirmation — "Saved to Photos", "Saved to board", and the like.
// It fades in near the bottom of the screen, holds for a moment, and fades out on its own:
// no button, no dimming, no tap required to carry on. This replaces the old modal "OK" alerts
// that interrupted every save.

import AudioToolbox
import UIKit

extension UIViewController {
    /// Show a short, self-dismissing message. Nothing to tap — it floats over the screen and fades away.
    func flash(_ text: String) {
        Toast.show(text, in: view.window)
    }
}

enum Toast {
    private static weak var current: UIView?

    /// Show `text` as a floating capsule. Safe to call from any thread.
    static func show(_ text: String, in preferred: UIWindow? = nil) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { show(text, in: preferred) }
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let window = topWindow(preferred) else { return }

        current?.removeFromSuperview()   // never let two stack up

        let bubble = UIView()
        bubble.backgroundColor = UIColor.black.withAlphaComponent(0.82)
        bubble.layer.cornerRadius = 15
        bubble.layer.cornerCurve = .continuous
        bubble.alpha = 0
        bubble.isUserInteractionEnabled = false              // taps pass straight through
        bubble.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = trimmed
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false

        bubble.addSubview(label)
        window.addSubview(bubble)
        current = bubble

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 11),
            label.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -11),
            label.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 18),
            label.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -18),

            bubble.centerXAnchor.constraint(equalTo: window.centerXAnchor),
            bubble.leadingAnchor.constraint(greaterThanOrEqualTo: window.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            bubble.trailingAnchor.constraint(lessThanOrEqualTo: window.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            bubble.bottomAnchor.constraint(equalTo: window.safeAreaLayoutGuide.bottomAnchor, constant: -32),
        ])

        // A little longer on screen for longer messages, but always brief.
        let hold = max(1.4, min(3.6, 1.0 + Double(trimmed.count) / 26.0))
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseOut) {
            bubble.alpha = 1
        } completion: { _ in
            UIView.animate(withDuration: 0.3, delay: hold, options: .curveEaseIn) {
                bubble.alpha = 0
            } completion: { _ in
                if current === bubble { current = nil }
                bubble.removeFromSuperview()
            }
        }
    }

    private static func topWindow(_ preferred: UIWindow?) -> UIWindow? {
        if let w = preferred { return w }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return active?.windows.first { $0.isKeyWindow } ?? active?.windows.first
    }
}

// MARK: - a toast with buttons ("Saved to Recipes · Change · Undo")

extension Toast {
    private static weak var actionCurrent: UIView?

    /// A floating capsule with up to two buttons, held for `hold` seconds. Only the buttons take taps.
    static func show(_ text: String, actions: [(String, () -> Void)], hold: TimeInterval = 4, in preferred: UIWindow? = nil) {
        guard Thread.isMainThread, let window = topWindowPublic(preferred) else { return }
        actionCurrent?.removeFromSuperview()
        UIAccessibility.post(notification: .announcement, argument: text)

        let bubble = UIView()
        bubble.backgroundColor = UIColor(white: 0.11, alpha: 0.96)
        bubble.layer.cornerRadius = 22
        bubble.layer.cornerCurve = .continuous
        bubble.layer.borderWidth = 0.5
        bubble.layer.borderColor = UIColor(white: 1, alpha: 0.1).cgColor
        bubble.alpha = 0
        bubble.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .white
        label.numberOfLines = 2
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [label])
        row.axis = .horizontal
        row.spacing = 14
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        for (title, act) in actions.prefix(2) {
            let b = UIButton(type: .system)
            b.setTitle(title, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
            b.tintColor = UIColor(red: 1, green: 0.27, blue: 0.23, alpha: 1)   // #FF453A: readable red on grey
            b.setContentCompressionResistancePriority(.required, for: .horizontal)
            b.addAction(UIAction { [weak bubble] _ in
                act()
                guard let bubble else { return }
                UIView.animate(withDuration: 0.15, animations: { bubble.alpha = 0 }) { _ in bubble.removeFromSuperview() }
            }, for: .touchUpInside)
            b.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            row.addArrangedSubview(b)
        }
        bubble.addSubview(row)
        window.addSubview(bubble)
        actionCurrent = bubble
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 2),
            row.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -2),
            row.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -14),
            bubble.centerXAnchor.constraint(equalTo: window.centerXAnchor),
            bubble.leadingAnchor.constraint(greaterThanOrEqualTo: window.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            bubble.trailingAnchor.constraint(lessThanOrEqualTo: window.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            bubble.bottomAnchor.constraint(equalTo: window.safeAreaLayoutGuide.bottomAnchor, constant: -60),
        ])
        bubble.transform = CGAffineTransform(translationX: 0, y: 12)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            bubble.alpha = 1
            bubble.transform = .identity
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + hold) { [weak bubble] in
            guard let bubble, bubble.superview != nil else { return }
            UIView.animate(withDuration: 0.25, animations: { bubble.alpha = 0 }) { _ in bubble.removeFromSuperview() }
        }
    }

    static func topWindowPublic(_ preferred: UIWindow?) -> UIWindow? {
        if let w = preferred { return w }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return active?.windows.first { $0.isKeyWindow } ?? active?.windows.first
    }
}

// MARK: - feel: motion, haptics and a little celebration

@MainActor
enum Feel {
    static var reducedMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    /// A critically damped spring for taps and state changes (no bounce), ~0.32 s.
    static func settle(_ animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {
        UIView.animate(withDuration: reducedMotion ? 0.2 : 0.32, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState], animations: animations, completion: completion)
    }

    /// A slightly bouncy spring for things released from a gesture, carrying the finger's speed.
    static func fling(velocity: CGFloat = 0, _ animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {
        UIView.animate(withDuration: reducedMotion ? 0.2 : 0.4, delay: 0, usingSpringWithDamping: reducedMotion ? 1 : 0.82,
                       initialSpringVelocity: velocity, options: [.allowUserInteraction, .beginFromCurrentState],
                       animations: animations, completion: completion)
    }

    /// Felt on an iPhone 7 or later; on the 6s only the opt-in "Taptic on older iPhones" buzz is felt.
    static func saved() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if Prefs.oldTaptic { AudioServicesPlaySystemSound(1520) }
    }

    static func failed() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }

    /// The pin glyph pops at the finger: 0 → 1.15 → 1 and fades (skipped with Reduce Motion).
    static func burst(at p: CGPoint, in v: UIView) {
        guard !reducedMotion else { return }
        let icon = UIImageView(image: UIImage(systemName: "pin.circle.fill"))
        icon.tintColor = Style.accent
        icon.backgroundColor = .clear
        icon.frame = CGRect(x: p.x - 36, y: p.y - 36, width: 72, height: 72)
        icon.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
        v.addSubview(icon)
        UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0, options: []) {
            icon.transform = .identity
        } completion: { _ in
            UIView.animate(withDuration: 0.25, delay: 0.15, options: .curveEaseIn) {
                icon.alpha = 0
                icon.transform = CGAffineTransform(translationX: 0, y: -24).scaledBy(x: 0.8, y: 0.8)
            } completion: { _ in icon.removeFromSuperview() }
        }
    }

    /// Confetti, once per board: the first time you save into it.
    static func celebrate(board id: String, in window: UIWindow?) {
        let d = UserDefaults.standard
        var done = Set(d.stringArray(forKey: "celebrated") ?? [])
        guard !id.isEmpty, !done.contains(id), !reducedMotion, let w = window else { return }
        done.insert(id)
        d.set(Array(done), forKey: "celebrated")
        let e = CAEmitterLayer()
        e.emitterPosition = CGPoint(x: w.bounds.midX, y: -10)
        e.emitterShape = .line
        e.emitterSize = CGSize(width: w.bounds.width, height: 1)
        let colours: [UIColor] = [Style.accent, .white, UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1), UIColor(red: 0.3, green: 0.7, blue: 1, alpha: 1)]
        e.emitterCells = colours.map { c in
            let cell = CAEmitterCell()
            cell.birthRate = 14
            cell.lifetime = 4
            cell.velocity = 180
            cell.velocityRange = 80
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi / 5
            cell.spin = 3
            cell.spinRange = 4
            cell.scale = 0.5
            cell.scaleRange = 0.25
            cell.yAcceleration = 160
            cell.color = c.cgColor
            cell.contents = confettiPiece
            return cell
        }
        w.layer.addSublayer(e)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { e.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { e.removeFromSuperlayer() }
    }

    private static let confettiPiece: CGImage? = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 6))
        return r.image { ctx in UIColor.white.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 6)) }.cgImage
    }()
}
