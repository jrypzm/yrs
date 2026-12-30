// Diver. One song. While it is on its way its cover lies under blue water, and comes up as the song does.
import UIKit

final class Row: UITableViewCell {
    let art = UIImageView(), sea = UIView(), wet = UIImageView(), name = UILabel(), who = UILabel(), side = UILabel(), tick = CAShapeLayer(), del = UIButton(type: .custom)
    var off: (() -> Void)?
    private var part: CGFloat = 0, under = false, asked = false, long = false, loading: Task<Void, Never>?
    var song: Song? { didSet { fill() } }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier); backgroundColor = .black; selectionStyle = .none
        art.backgroundColor = UIColor(red: 0.043, green: 0.055, blue: 0.075, alpha: 1); art.layer.cornerRadius = 8; art.layer.cornerCurve = .continuous; art.clipsToBounds = true; art.contentMode = .scaleAspectFill
        sea.clipsToBounds = true; sea.backgroundColor = .black; sea.addSubview(wet); art.addSubview(sea)
        name.font = Look.font(16.5, "Medium"); name.textColor = .white; who.font = Look.font(14); who.textColor = Look.grey; side.font = Look.figures(14); side.textAlignment = .right
        let p = UIBezierPath(); p.move(to: CGPoint(x: 2, y: 8)); p.addLine(to: CGPoint(x: 7, y: 13)); p.addLine(to: CGPoint(x: 18, y: 2)); tick.path = p.cgPath; tick.strokeColor = Look.blue.cgColor; tick.fillColor = nil; tick.lineWidth = 2.6; tick.lineCap = .square
        del.titleLabel?.font = Look.font(15.5, "SemiBold"); del.setTitleColor(UIColor(red: 1, green: 0.41, blue: 0.38, alpha: 1), for: .normal); del.backgroundColor = UIColor(red: 0.227, green: 0.059, blue: 0.071, alpha: 1); del.layer.cornerRadius = 12; del.layer.cornerCurve = .continuous; del.alpha = 0; del.isHidden = true
        del.addAction(UIAction { [weak self] _ in self?.off?() }, for: .touchUpInside)
        for v in [art, name, who, side, del] { contentView.addSubview(v) }; contentView.layer.addSublayer(tick)
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: covers

    private static let kept: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 120; return c }()
    /// The same cover under water: blue, and only every other line of it.
    private static func sunk(_ i: UIImage) -> UIImage {
        let n: CGFloat = 56, r = CGRect(x: 0, y: 0, width: n, height: n), f = UIGraphicsImageRendererFormat.default(); f.opaque = true
        return UIGraphicsImageRenderer(size: r.size, format: f).image { c in
            i.draw(in: r); let g = c.cgContext; g.setBlendMode(.multiply)
            let s = CGColorSpaceCreateDeviceRGB(); g.drawLinearGradient(CGGradient(colorsSpace: s, colors: [UIColor(red: 0.09, green: 0.66, blue: 1, alpha: 1).cgColor, UIColor(red: 0.04, green: 0.24, blue: 0.94, alpha: 1).cgColor] as CFArray, locations: [0, 1])!, start: .zero, end: CGPoint(x: 0, y: n), options: [])
            g.setBlendMode(.normal); g.setFillColor(UIColor.black.cgColor); var y: CGFloat = 5; while y < n { g.fill(CGRect(x: 0, y: y, width: n, height: 3)); y += 8 }
        }
    }
    private func fill() {
        guard let s = song else { return }
        name.text = s.name; loading?.cancel(); art.image = Row.kept.object(forKey: s.id as NSString); wet.image = nil; part = 0; under = false; look(false)
        guard art.image == nil else { return }
        loading = Task { @MainActor [weak self] in
            var d = try? Data(contentsOf: Jobs.small(s.id)); if d == nil, let u = s.cover(168) { d = try? await Tube.sure { try await Tube.line.data(from: u).0 } }
            guard !Task.isCancelled, let d, let i = await UIImage(data: d)?.byPreparingForDisplay(), let self, self.song?.id == s.id else { return }
            Row.kept.setObject(i, forKey: s.id as NSString); self.art.image = i; if self.under { self.wet.image = Row.sunk(i) }
        }
    }

    // MARK: how it stands with it

    func look(_ moving: Bool) {
        guard let s = song else { return }
        var line = [s.artist, s.album].filter { !$0.isEmpty }.joined(separator: ", "), right = s.secs >= 3600 ? String(format: "%d:%02d:%02d", s.secs / 3600, s.secs / 60 % 60, s.secs % 60) : s.secs > 0 ? String(format: "%d:%02d", s.secs / 60, s.secs % 60) : "", c = Look.quiet, now: CGFloat = 0, deep = false, here = false, dim = false; let was = long; long = false
        if let j = Jobs.shared.job(s.id) {
            switch j.state {
            case .wait: line = "Waiting"; right = ""; deep = true; dim = true
            case .load: line = "Downloading"; now = CGFloat(j.part); right = "\(Int(j.part * 100))%"; c = Look.blue; deep = true
            case .done: right = ""; here = true; now = 1
            case .wrong(let e): line = e + ". Tap to try again"; right = ""; long = true
            }
        }
        if was != long { setNeedsLayout() }
        if who.text != line { who.text = line }; if side.text != right { side.text = right }; side.textColor = c
        CATransaction.begin(); CATransaction.setDisableActions(true); tick.isHidden = !here || asked; CATransaction.commit()
        accessibilityElements = [name, who, side, del]
        let rise = moving && under && window != nil
        if deep || (rise && here) { if wet.image == nil, let i = art.image { wet.image = Row.sunk(i) } }
        if deep, !under { part = 0; under = true; sea.frame = CGRect(x: 0, y: 0, width: 56, height: 56); wet.frame = sea.bounds }
        art.alpha = dim ? 0.6 : 1; sea.isHidden = !under
        guard under else { return }
        if !deep && !here { under = false; sea.isHidden = true; return }
        if now != part || !rise {
            part = now; let f = { self.sea.frame = CGRect(x: 0, y: 56 * now, width: 56, height: 56 * (1 - now)); self.wet.frame = CGRect(x: 0, y: -56 * now, width: 56, height: 56) }
            if rise { UIView.animate(withDuration: 0.25, delay: 0, options: [.curveLinear, .beginFromCurrentState, .allowUserInteraction], animations: f) { _ in if here { self.under = false; self.sea.isHidden = true } } } else { f(); if here { under = false; sea.isHidden = true } }
        }
    }
    /// Shows the button that takes the song away.
    func ask(_ on: Bool, _ moving: Bool) {
        guard on != asked || !moving else { return }
        asked = on; if on, let j = song.flatMap({ Jobs.shared.job($0.id) }) { del.setTitle(j.state == .wait || j.state == .load ? "Cancel" : "Delete", for: .normal) }
        del.isHidden = false; setNeedsLayout(); layoutIfNeeded(); if on { del.transform = CGAffineTransform(translationX: 12, y: 0) }; look(false)
        let f = { self.del.alpha = on ? 1 : 0; self.del.transform = .identity; self.side.alpha = on ? 0 : 1; self.name.alpha = on ? 0.45 : 1; self.who.alpha = on ? 0.45 : 1 }
        if moving { UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: f) { _ in if !self.asked { self.del.isHidden = true } } } else { f(); del.isHidden = !on }
    }
    override func setHighlighted(_ h: Bool, animated: Bool) { super.setHighlighted(h, animated: animated); if !asked { name.alpha = h ? 0.6 : 1; who.alpha = h ? 0.6 : 1 } }
    override func layoutSubviews() {
        super.layoutSubviews(); let w = contentView.bounds.width, h = contentView.bounds.height, room = w - 96 - 24 - 54
        art.frame = CGRect(x: 24, y: (h - 56) / 2, width: 56, height: 56); side.frame = CGRect(x: w - 24 - 60, y: 0, width: 60, height: h)
        name.frame = CGRect(x: 96, y: h / 2 - 22, width: asked ? w - 96 - 116 : room, height: 22); who.frame = CGRect(x: 96, y: h / 2 + 3, width: asked ? w - 96 - 116 : long ? w - 96 - 24 : room, height: long && !asked ? 34 : 19); who.numberOfLines = long && !asked ? 2 : 1; if long && !asked { name.frame.origin.y -= 8; who.frame.origin.y -= 9 }
        del.frame = CGRect(x: w - 18 - 86, y: (h - 44) / 2, width: 86, height: 44)
        CATransaction.begin(); CATransaction.setDisableActions(true); tick.frame = CGRect(x: w - 24 - 20, y: (h - 16) / 2, width: 20, height: 16); CATransaction.commit()
    }
}
