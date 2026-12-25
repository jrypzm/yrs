// Multi-photo pins you can swipe right in the grid (and in the pin's header), without opening them.
// Cheap enough for an iPhone 6s: at most three picture views per tile (the photo on screen and its neighbours,
// recycled as you swipe), each a pre-rounded bitmap decoded at the tile's size; the "2/4" capsule and dots sit on a
// plain 40% black backing (no blur); a sideways swipe only starts when it's clearly sideways, so scrolling the
// grid up and down is never caught by a tile.

import UIKit

/// Only starts a pan that is clearly sideways (1.2 times more sideways than up or down).
final class SidewaysScroll: UIScrollView {
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        if g === panGestureRecognizer {
            let v = panGestureRecognizer.velocity(in: self), t = panGestureRecognizer.translation(in: self)
            let dx = max(abs(v.x), abs(t.x) * 10), dy = max(abs(v.y), abs(t.y) * 10)
            guard dx > dy * 1.2 else { return false }
            // at the first or last photo, a swipe further out is left to whatever is behind (the next pin)
            let sideways = v.x != 0 ? v.x : t.x
            let atStart = contentOffset.x <= 0.5, atEnd = contentOffset.x >= contentSize.width - bounds.width - 0.5
            if atStart, sideways > 0 { return false }
            if atEnd, sideways < 0 { return false }
            return true
        }
        return super.gestureRecognizerShouldBegin(g)
    }
}

/// Up to five dots for where you are; with more photos the dots slide along with you.
final class Dots: UIView {
    private var dots: [CALayer] = (0 ..< 5).map { _ in CALayer() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.backgroundColor = UIColor(white: 0, alpha: 0.4).cgColor
        layer.cornerRadius = 8
        dots.forEach { $0.cornerRadius = 2.5; layer.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    static func width(_ n: Int) -> CGFloat { CGFloat(min(n, 5)) * 11 + 9 }

    func show(count n: Int, page: Int) {
        let shown = min(n, 5)
        let first = min(max(0, page - 2), max(0, n - 5))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, d) in dots.enumerated() {
            d.isHidden = i >= shown
            let idx = first + i
            let on = idx == page
            let edge = n > 5 && ((i == 0 && first > 0) || (i == 4 && first + 5 < n))
            let s: CGFloat = on ? 6 : (edge ? 3.5 : 5)
            d.frame = CGRect(x: 7.5 + CGFloat(i) * 11 + (6 - s) / 2, y: (16 - s) / 2, width: s, height: s)
            d.cornerRadius = s / 2
            d.backgroundColor = UIColor(white: 1, alpha: on ? 1 : 0.5).cgColor
        }
        CATransaction.commit()
    }
}

final class Carousel: UIView, UIScrollViewDelegate {
    private let scroll = SidewaysScroll()
    private let views: [UIImageView] = (0 ..< 3).map { _ in UIImageView() }
    private var tasks: [Task<Void, Never>?] = [nil, nil, nil]
    private var shown: [Int] = [-1, -1, -1]
    private let badge = UILabel()
    private let dots = Dots()
    private(set) var urls: [String] = []
    private var corner: CGFloat = 16
    private var laidOut: CGSize = .zero
    private(set) var page = 0
    /// Draw the indicator (the "2/4" capsule and dots).
    var showsIndicator = true { didSet { badge.isHidden = !showsIndicator; dots.isHidden = !showsIndicator } }

    var onPage: ((Int) -> Void)?
    var onTap: (() -> Void)?
    let tap = UITapGestureRecognizer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.isPagingEnabled = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.scrollsToTop = false
        scroll.bounces = false              // at the last photo, a swipe goes on to the next pin (pin pages)
        scroll.decelerationRate = .fast
        scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        addSubview(scroll)
        for v in views {
            v.contentMode = .scaleToFill
            v.isOpaque = true
            scroll.addSubview(v)
        }
        badge.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        badge.textColor = .white
        badge.textAlignment = .center
        badge.layer.backgroundColor = UIColor(white: 0, alpha: 0.4).cgColor
        badge.layer.cornerRadius = 11
        addSubview(badge)
        addSubview(dots)
        tap.addTarget(self, action: #selector(tapped))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() { onTap?() }

    /// Shows `urls` (grid-size pictures) starting at `page`, as tiles of the view's size with rounded corners.
    func show(_ urls: [String], page: Int, corner: CGFloat) {
        let same = urls == self.urls
        self.urls = urls
        self.corner = corner
        self.page = min(max(0, page), max(0, urls.count - 1))
        if !same { clearImages() }
        laidOut = .zero
        setNeedsLayout()
        layoutIfNeeded()
    }

    /// The photo on screen, if it has arrived (for the zoom into the pin page).
    var currentImage: UIImage? {
        let slot = page % 3
        return shown[slot] == page ? views[slot].image : nil
    }

    func clear() {
        urls = []
        clearImages()
        page = 0
    }

    private func clearImages() {
        for i in 0 ..< 3 { tasks[i]?.cancel(); tasks[i] = nil; views[i].image = nil; shown[i] = -1 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        guard b.width > 0, b.height > 0 else { return }
        if b.size != laidOut {
            if laidOut != .zero { clearImages() }        // a new size needs pictures drawn at that size
            laidOut = b.size
            scroll.frame = b
            scroll.contentSize = CGSize(width: b.width * CGFloat(max(urls.count, 1)), height: b.height)
            scroll.contentOffset = CGPoint(x: b.width * CGFloat(page), y: 0)
        }
        let n = urls.count
        badge.text = "\(page + 1)/\(n)"
        let bw = badge.intrinsicContentSize.width + 14
        badge.frame = CGRect(x: b.width - bw - 8, y: 8, width: bw, height: 22)
        let dw = Dots.width(n)
        dots.frame = CGRect(x: (b.width - dw) / 2, y: b.height - 24, width: dw, height: 16)
        dots.show(count: n, page: page)
        arrange()
    }

    func scrollViewDidScroll(_ s: UIScrollView) {
        let w = max(s.bounds.width, 1)
        let p = min(max(0, Int((s.contentOffset.x / w).rounded())), max(0, urls.count - 1))
        guard p != page else { return }
        page = p
        badge.text = "\(p + 1)/\(urls.count)"
        dots.show(count: urls.count, page: p)
        Feel.tick()
        onPage?(p)
        arrange()
    }

    /// Goes to photo `p` (VoiceOver's swipe up / down, and opening a pin on the photo you were looking at).
    func go(_ p: Int, animated: Bool) {
        guard !urls.isEmpty else { return }
        let t = min(max(0, p), urls.count - 1)
        scroll.setContentOffset(CGPoint(x: scroll.bounds.width * CGFloat(t), y: 0), animated: animated)
        if !animated { scrollViewDidScroll(scroll) }
    }

    /// The one-time hint that a tile can be swiped: it slides 24 pt and springs back.
    func nudge() {
        guard urls.count > 1, page == 0, !Feel.reducedMotion else { return }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.scroll.contentOffset = CGPoint(x: 24, y: 0)
        } completion: { _ in
            UIView.animate(withDuration: 0.45, delay: 0.05, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                self.scroll.contentOffset = .zero
            }
        }
    }

    /// Keeps the photo on screen and its neighbours in the three picture views.
    private func arrange() {
        let b = bounds
        guard b.width > 0, !urls.isEmpty else { return }
        for idx in max(0, page - 1) ... min(urls.count - 1, page + 1) {
            let slot = idx % 3
            views[slot].frame = CGRect(x: b.width * CGFloat(idx), y: 0, width: b.width, height: b.height)
            guard shown[slot] != idx else { continue }
            shown[slot] = idx
            tasks[slot]?.cancel()
            views[slot].image = nil
            let r = PictureRequest.tile(urls[idx], size: b.size, corner: corner, scale: UIScreen.main.scale)
            if let img = Pictures.shared.cached(r) { views[slot].image = img; continue }
            tasks[slot] = Task { [weak self] in
                guard let img = await Pictures.shared.load(r), !Task.isCancelled, let self, self.shown[slot] == idx else { return }
                UIView.transition(with: self.views[slot], duration: 0.18, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                    self.views[slot].image = img
                }
            }
        }
    }
}
