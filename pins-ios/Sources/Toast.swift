// A brief, non-blocking confirmation — "Saved to Photos", "Saved to board", and the like.
// It fades in near the bottom of the screen, holds for a moment, and fades out on its own:
// no button, no dimming, no tap required to carry on. This replaces the old modal "OK" alerts
// that interrupted every save.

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
