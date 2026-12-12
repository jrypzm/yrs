// The board you see and touch — built so it never stutters on an iPhone 6s.
//
//  • The 64 squares and coordinates are rendered ONCE into a bitmap (again only when the size, theme or
//    orientation changes). A move never repaints the board.
//  • Highlights, legal-move dots, check glow, arrows and badges are tiny Core Animation layers that are
//    just moved around — no drawing on the CPU.
//  • Every piece is one persistent image view. A move slides the piece that moved and fades out a
//    captured one; nothing is torn down and rebuilt. Any change of position (a move, an undo, a jump in a
//    lesson or review) is diffed, and the pieces that moved glide to their new squares.
//
// It reports the moves you attempt to its delegate, which decides what's legal.

import UIKit

protocol BoardViewDelegate: AnyObject {
    func boardCanSelect(_ square: Int) -> Bool
    func boardTargets(from square: Int) -> [Int]
    func boardMove(from: Int, to: Int, wasDrag: Bool)
}

struct Arrow {
    let from: Int, to: Int, color: UIColor
    static let green = Palette.rgb(0x5FAE3A)
    static let red = Palette.rgb(0xE0483E)
    static let blue = Palette.rgb(0x3E8EE0)
    static let gold = Palette.rgb(0xF0A81C)
}

final class BoardView: UIView {

    weak var delegate: BoardViewDelegate?
    var interactive = true
    private(set) var board: [Piece?] = Array(repeating: nil, count: 64)
    var whiteBottom = true { didSet { if oldValue != whiteBottom { renderSquares(); relayoutEverything() } } }
    var theme = Settings.shared.theme { didSet { renderedKey = ""; renderSquares(); applyThemeColors() } }
    var showCoords = Settings.shared.coordsOn { didSet { renderSquares() } }
    var showDots = Settings.shared.legalDots

    // Layers, bottom to top: squares · highlights · check · marks · dots — pieces — arrows · badges.
    private let underlay = UIView()
    private let piecesView = UIView()
    private let overlay = UIView()
    private let squaresLayer = CALayer()
    private let lastFromL = CALayer(), lastToL = CALayer(), selectL = CALayer()
    private let checkL = CAGradientLayer()
    private var markLayers: [CALayer] = []
    private let dotsL = CAShapeLayer(), ringsL = CAShapeLayer()
    private var arrowLayers: [CALayer] = []
    private var badgeViews: [UIView] = []

    private var pieceViews: [Int: UIImageView] = [:]
    private(set) var cell: CGFloat = 0
    private var renderedKey = ""

    private var lastMove: (Int, Int)?
    private var checkSquare: Int?
    private var selected: Int?
    private var targets: Set<Int> = []
    private var marks: [Int: UIColor] = [:]
    private var arrows: [Arrow] = []
    private var badges: [(Int, String, UIColor)] = []

    private var animator: UIViewPropertyAnimator?

    // Drag state
    private var draggingFrom: Int?
    private var dragOrigin: CGPoint = .zero
    private var didDrag = false
    private var tapWasReselect = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        clipsToBounds = true
        for v in [underlay, piecesView, overlay] { v.isUserInteractionEnabled = false; addSubview(v) }
        underlay.layer.addSublayer(squaresLayer)
        for l in [lastFromL, lastToL, selectL] { l.isHidden = true; underlay.layer.addSublayer(l) }
        checkL.type = .radial
        checkL.startPoint = CGPoint(x: 0.5, y: 0.5); checkL.endPoint = CGPoint(x: 1, y: 1)
        checkL.colors = [Palette.rgb(0xFF2A1A, 1).cgColor, Palette.rgb(0xF01E14, 0.75).cgColor, Palette.rgb(0xE01010, 0).cgColor]
        checkL.locations = [0, 0.35, 1]
        checkL.isHidden = true
        underlay.layer.addSublayer(checkL)
        dotsL.fillColor = UIColor(white: 0, alpha: 0.2).cgColor
        ringsL.fillColor = UIColor.clear.cgColor
        ringsL.strokeColor = UIColor(white: 0, alpha: 0.22).cgColor
        underlay.layer.addSublayer(dotsL); underlay.layer.addSublayer(ringsL)
        applyThemeColors()
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Geometry

    func squareFrame(_ sq: Int) -> CGRect {
        let f = fileOf(sq), r = rankOf(sq)
        let col = whiteBottom ? f : 7 - f
        let row = whiteBottom ? 7 - r : r
        return CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
    }

    private func squareAt(_ p: CGPoint) -> Int? {
        guard cell > 0 else { return nil }
        let col = Int(floor(p.x / cell)), row = Int(floor(p.y / cell))
        guard col >= 0, col < 8, row >= 0, row < 8 else { return nil }
        return squareOf(file: whiteBottom ? col : 7 - col, rank: whiteBottom ? 7 - row : row)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height)     // always square, even if the frame isn't
        let newCell = side / 8
        let area = CGRect(x: 0, y: 0, width: side, height: side)
        for v in [underlay, piecesView, overlay] { v.frame = area }
        noAnim { squaresLayer.frame = area }
        if abs(newCell - cell) > 0.01 {
            cell = newCell
            if cell > 0 { Pieces.preload(cell: cell) }
            renderSquares()
            relayoutEverything()
        }
    }

    // MARK: Public API

    /// Show a position. With `animated`, pieces that moved glide to their new squares (any change: a move,
    /// an undo, a jump), captured pieces fade, new ones fade in.
    func show(_ newBoard: [Piece?], lastMove lm: (Int, Int)?, check: Int?, animated: Bool,
              duration: TimeInterval? = nil, completion: (() -> Void)? = nil) {
        lastMove = lm
        checkSquare = check
        selected = nil; targets = []
        noAnim { layoutHighlights(); layoutDots() }
        setPieces(newBoard, animated: animated && cell > 0, duration: duration ?? Settings.shared.moveDuration, completion: completion)
    }

    func setSelection(_ square: Int?, targets t: [Int]) {
        selected = square; targets = Set(t)
        noAnim { layoutHighlights(); layoutDots() }
    }

    func setMarks(_ m: [Int: UIColor]) { marks = m; noAnim { layoutMarks() } }

    func setArrows(_ a: [Arrow], animated: Bool = true) {
        arrows = a
        noAnim { layoutArrows() }
        if animated { for l in arrowLayers { fadeIn(l) } }
    }

    /// A small round badge in the corner of a square (✓, ✗, !!, ?? …).
    func setBadges(_ b: [(Int, String, UIColor)]) { badges = b; layoutBadges() }

    func clearAnnotations() { setMarks([:]); setArrows([]); setBadges([]) }

    /// Finish any in-flight piece animation immediately.
    func finishAnimations() {
        if let a = animator, a.state == .active { a.stopAnimation(false); a.finishAnimation(at: .end) }
        animator = nil
    }

    // MARK: Pieces

    private func setPieces(_ newBoard: [Piece?], animated: Bool, duration: TimeInterval, completion: (() -> Void)?) {
        finishAnimations()
        let old = board
        board = newBoard
        guard cell > 0 else { completion?(); return }

        var vacated = Set<Int>(), filled: [Int] = []
        for sq in 0..<64 where old[sq] != newBoard[sq] {
            if old[sq] != nil { vacated.insert(sq) }
            if newBoard[sq] != nil { filled.append(sq) }
        }
        if vacated.isEmpty && filled.isEmpty { completion?(); return }

        var next = pieceViews
        for sq in vacated { next[sq] = nil }
        var moves: [(UIImageView, Int)] = []
        var appear: [UIImageView] = []
        var promoted: [(UIImageView, Piece)] = []

        func dist(_ a: Int, _ b: Int) -> Int { abs(fileOf(a) - fileOf(b)) + abs(rankOf(a) - rankOf(b)) }
        var unmatched: [Int] = []
        // Pair each newly filled square with the nearest vacated square that held the same piece.
        for t in filled {
            let p = newBoard[t]!
            if let src = vacated.filter({ old[$0] == p }).min(by: { dist($0, t) < dist($1, t) }), let v = pieceViews[src] {
                vacated.remove(src); next[t] = v; moves.append((v, t))
            } else { unmatched.append(t) }
        }
        // A promotion: the pawn slides, then becomes the new piece.
        for t in unmatched {
            let p = newBoard[t]!
            if let src = vacated.first(where: { old[$0]?.kind == .pawn && old[$0]?.color == p.color && abs(rankOf($0) - rankOf(t)) == 1 }),
               let v = pieceViews[src] {
                vacated.remove(src); next[t] = v; moves.append((v, t)); promoted.append((v, p))
            } else {
                let v = makePieceView(p, at: t)
                v.alpha = animated ? 0 : 1
                next[t] = v; appear.append(v)
            }
        }
        let fading = vacated.compactMap { pieceViews[$0] }
        pieceViews = next
        for (v, _) in moves { piecesView.bringSubviewToFront(v) }

        guard animated else {
            for (v, t) in moves { v.transform = .identity; v.frame = squareFrame(t) }
            for (v, p) in promoted { v.image = Pieces.image(for: p, cell: cell) }
            for v in fading { v.removeFromSuperview() }
            completion?()
            return
        }

        let a = UIViewPropertyAnimator(duration: duration, controlPoint1: CGPoint(x: 0.22, y: 0.7), controlPoint2: CGPoint(x: 0.28, y: 1))
        a.addAnimations {
            for (v, t) in moves { v.transform = .identity; v.frame = self.squareFrame(t) }
            for v in appear { v.alpha = 1 }
        }
        // Captured pieces fade a beat later, as the attacker arrives.
        if !fading.isEmpty { a.addAnimations({ for v in fading { v.alpha = 0 } }, delayFactor: 0.35) }
        a.addCompletion { [weak self] _ in
            for v in fading { v.removeFromSuperview() }
            if let self = self { for (v, p) in promoted { v.image = Pieces.image(for: p, cell: self.cell) } }
            completion?()
        }
        animator = a
        a.startAnimation()
    }

    private func makePieceView(_ p: Piece, at sq: Int) -> UIImageView {
        let v = UIImageView(image: Pieces.image(for: p, cell: cell))
        v.frame = squareFrame(sq)
        piecesView.addSubview(v)
        return v
    }

    private func relayoutEverything() {
        finishAnimations()
        guard cell > 0 else { return }
        // Rebuild piece views at the new size (rare: first layout, flipping the board).
        for (_, v) in pieceViews { v.removeFromSuperview() }
        pieceViews.removeAll()
        for sq in 0..<64 { if let p = board[sq] { pieceViews[sq] = makePieceView(p, at: sq) } }
        noAnim { layoutHighlights(); layoutDots(); layoutMarks(); layoutArrows() }
        layoutBadges()
    }

    // MARK: Squares bitmap

    private func renderSquares() {
        guard cell > 0 else { return }
        let side = cell * 8
        let key = "\(side)-\(theme.name)-\(whiteBottom)-\(showCoords)"
        if key == renderedKey { return }
        renderedKey = key
        let img = BoardRenderer.squares(size: side, theme: theme, whiteBottom: whiteBottom, coords: showCoords)
        noAnim {
            squaresLayer.contents = img.cgImage
            squaresLayer.contentsScale = img.scale
        }
    }

    private func applyThemeColors() {
        noAnim {
            lastFromL.backgroundColor = theme.highlight.cgColor
            lastToL.backgroundColor = theme.highlight.cgColor
            selectL.backgroundColor = theme.select.cgColor
        }
    }

    // MARK: Highlights / dots / marks / arrows / badges

    private func layoutHighlights() {
        if let (f, t) = lastMove, cell > 0 {
            lastFromL.frame = squareFrame(f); lastToL.frame = squareFrame(t)
            lastFromL.isHidden = false; lastToL.isHidden = false
        } else { lastFromL.isHidden = true; lastToL.isHidden = true }
        if let s = selected, cell > 0 { selectL.frame = squareFrame(s); selectL.isHidden = false } else { selectL.isHidden = true }
        if let c = checkSquare, cell > 0 { checkL.frame = squareFrame(c); checkL.isHidden = false }
        else { checkL.isHidden = true }
    }

    private func layoutDots() {
        guard cell > 0, showDots else { dotsL.path = nil; ringsL.path = nil; return }
        let dots = UIBezierPath(), rings = UIBezierPath()
        let selPawn = selected.flatMap { board[$0] }?.kind == .pawn
        for t in targets {
            let f = squareFrame(t)
            let isCapture = board[t] != nil || (selPawn && selected.map { fileOf($0) != fileOf(t) } == true)
            if isCapture {
                rings.append(UIBezierPath(ovalIn: f.insetBy(dx: cell * 0.07, dy: cell * 0.07)))
            } else {
                let r = cell * 0.15
                dots.append(UIBezierPath(ovalIn: CGRect(x: f.midX - r, y: f.midY - r, width: 2 * r, height: 2 * r)))
            }
        }
        ringsL.lineWidth = cell * 0.085
        dotsL.path = dots.cgPath; ringsL.path = rings.cgPath
    }

    private func layoutMarks() {
        for l in markLayers { l.removeFromSuperlayer() }
        markLayers.removeAll()
        guard cell > 0 else { return }
        for (sq, c) in marks {
            let l = CALayer()
            l.backgroundColor = c.cgColor
            l.frame = squareFrame(sq)
            underlay.layer.insertSublayer(l, below: dotsL)
            markLayers.append(l)
        }
    }

    private func layoutArrows() {
        for l in arrowLayers { l.removeFromSuperlayer() }
        arrowLayers.removeAll()
        guard cell > 0 else { return }
        for a in arrows where a.from != a.to {
            let g = BoardRenderer.arrowLayer(a, frameOf: { self.squareFrame($0) }, cell: cell)
            overlay.layer.addSublayer(g)
            arrowLayers.append(g)
        }
    }

    private func layoutBadges() {
        for v in badgeViews { v.removeFromSuperview() }
        badgeViews.removeAll()
        guard cell > 0 else { return }
        let d = max(18, cell * 0.44)
        for (sq, text, color) in badges {
            let f = squareFrame(sq)
            let b = UILabel()
            b.text = text
            b.textAlignment = .center
            b.font = .sf(d * 0.5, .heavy)
            b.adjustsFontSizeToFitWidth = true
            b.textColor = .white
            b.backgroundColor = color
            b.layer.cornerRadius = d / 2
            b.layer.masksToBounds = true
            b.layer.borderWidth = 1.5
            b.layer.borderColor = UIColor.white.withAlphaComponent(0.9).cgColor
            var x = f.maxX - d * 0.78, y = f.minY - d * 0.22
            x = min(x, cell * 8 - d - 1); y = max(y, 1)
            b.frame = CGRect(x: x, y: y, width: d, height: d)
            overlay.addSubview(b)
            badgeViews.append(b)
            if !Power.saving {        // the pop is a small celebration: skipped in Low Power Mode or when hot
                b.transform = CGAffineTransform(scaleX: 0.3, y: 0.3)
                UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.8, options: []) { b.transform = .identity }
            }
        }
    }

    private func fadeIn(_ l: CALayer) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 0; a.toValue = l.opacity; a.duration = 0.2
        l.add(a, forKey: "fade")
    }

    private func noAnim(_ body: () -> Void) {
        CATransaction.begin(); CATransaction.setDisableActions(true); body(); CATransaction.commit()
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard interactive, let t = touches.first, cell > 0, let sq = squareAt(t.location(in: self)) else { return }
        finishAnimations()
        if let sel = selected, targets.contains(sq) {         // tap-to-move onto a target
            commit(from: sel, to: sq, wasDrag: false)
            return
        }
        if delegate?.boardCanSelect(sq) == true {
            tapWasReselect = (selected == sq)
            select(sq)
            draggingFrom = sq
            dragOrigin = t.location(in: self)
            didDrag = false
            if let v = pieceViews[sq] { lift(v) }
        } else {
            setSelection(nil, targets: [])
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let from = draggingFrom, let v = pieceViews[from] else { return }
        let p = t.location(in: self)
        if !didDrag, hypot(p.x - dragOrigin.x, p.y - dragOrigin.y) > cell * 0.2 { didDrag = true }
        if didDrag {
            noAnim { v.center = CGPoint(x: p.x, y: p.y - cell * 0.25) }   // a little above the finger, so you can see it
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let from = draggingFrom else { return }
        draggingFrom = nil
        let v = pieceViews[from]
        if didDrag {
            let p = t.location(in: self)
            let target = squareAt(CGPoint(x: p.x, y: p.y - cell * 0.25))
            if let to = target, to != from, targets.contains(to) {
                commit(from: from, to: to, wasDrag: true)
                return
            }
            // Not a legal drop: glide back and keep it selected.
            if let v = v {
                UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                    v.transform = .identity; v.frame = self.squareFrame(from)
                }
            }
        } else {
            if let v = v { drop(v) }
            if tapWasReselect { setSelection(nil, targets: []) }       // tapping a selected piece again deselects it
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let from = draggingFrom, let v = pieceViews[from] { v.transform = .identity; v.frame = squareFrame(from) }
        draggingFrom = nil
    }

    private func select(_ sq: Int) {
        setSelection(sq, targets: delegate?.boardTargets(from: sq) ?? [])
    }

    private func commit(from: Int, to: Int, wasDrag: Bool) {
        setSelection(nil, targets: [])
        delegate?.boardMove(from: from, to: to, wasDrag: wasDrag)
    }

    private func lift(_ v: UIImageView) {
        piecesView.bringSubviewToFront(v)
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            v.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
        }
    }

    private func drop(_ v: UIImageView) {
        UIView.animate(withDuration: 0.14, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { v.transform = .identity }
    }
}

// MARK: - Static rendering (board squares, thumbnails, GIF frames, arrows)

enum BoardRenderer {

    /// The 64 squares plus coordinates, as one bitmap.
    static func squares(size: CGFloat, theme: BoardTheme, whiteBottom: Bool, coords: Bool) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat.preferred(); fmt.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { ctx in
            drawSquares(ctx.cgContext, size: size, theme: theme, whiteBottom: whiteBottom, coords: coords)
        }
    }

    static func frame(_ sq: Int, cell: CGFloat, whiteBottom: Bool) -> CGRect {
        let col = whiteBottom ? fileOf(sq) : 7 - fileOf(sq)
        let row = whiteBottom ? 7 - rankOf(sq) : rankOf(sq)
        return CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
    }

    static func drawSquares(_ c: CGContext, size: CGFloat, theme: BoardTheme, whiteBottom: Bool, coords: Bool) {
        let cell = size / 8
        theme.light.setFill(); c.fill(CGRect(x: 0, y: 0, width: size, height: size))
        theme.dark.setFill()
        for sq in 0..<64 where (fileOf(sq) + rankOf(sq)) % 2 == 0 {
            c.fill(frame(sq, cell: cell, whiteBottom: whiteBottom))
        }
        guard coords, cell >= 24 else { return }
        let font = UIFont.sf(max(8, cell * 0.2), .bold)
        let pad = cell * 0.07
        let files = Array("abcdefgh")
        for i in 0..<8 {
            // files along the bottom edge (bottom-right corner of each square)
            let fileSq = squareOf(file: whiteBottom ? i : 7 - i, rank: whiteBottom ? 0 : 7)
            let ff = frame(fileSq, cell: cell, whiteBottom: whiteBottom)
            let fileText = String(files[fileOf(fileSq)]) as NSString
            let fs = fileText.size(withAttributes: [.font: font])
            fileText.draw(at: CGPoint(x: ff.maxX - fs.width - pad, y: ff.maxY - fs.height - pad * 0.4),
                          withAttributes: [.font: font, .foregroundColor: coordColor(fileSq, theme)])
            // ranks along the left edge (top-left corner)
            let rankSq = squareOf(file: whiteBottom ? 0 : 7, rank: whiteBottom ? 7 - i : i)
            let rf = frame(rankSq, cell: cell, whiteBottom: whiteBottom)
            ("\(rankOf(rankSq) + 1)" as NSString).draw(at: CGPoint(x: rf.minX + pad, y: rf.minY + pad * 0.4),
                                                       withAttributes: [.font: font, .foregroundColor: coordColor(rankSq, theme)])
        }
    }

    private static func coordColor(_ sq: Int, _ t: BoardTheme) -> UIColor {
        ((fileOf(sq) + rankOf(sq)) % 2 == 1) ? t.dark : t.light
    }

    /// A finished picture of a position — for thumbnails, the home screen and GIF frames.
    /// `moving` draws one piece part-way between two squares (for in-between GIF frames).
    static func image(board: [Piece?], size: CGFloat, theme: BoardTheme = Settings.shared.theme, whiteBottom: Bool = true,
                      lastMove: (Int, Int)? = nil, arrows: [Arrow] = [], marks: [Int: UIColor] = [:],
                      coords: Bool = false, moving: (piece: Piece, from: Int, to: Int, t: CGFloat)? = nil,
                      scale: CGFloat = 0, cornerRadius: CGFloat = 0) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat.preferred()
        if scale > 0 { fmt.scale = scale }
        fmt.opaque = cornerRadius == 0
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { ctx in
            let c = ctx.cgContext
            if cornerRadius > 0 {
                UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: size, height: size), cornerRadius: cornerRadius).addClip()
            }
            drawSquares(c, size: size, theme: theme, whiteBottom: whiteBottom, coords: coords)
            let cell = size / 8
            if let (f, t) = lastMove {
                theme.highlight.setFill()
                c.fill(frame(f, cell: cell, whiteBottom: whiteBottom)); c.fill(frame(t, cell: cell, whiteBottom: whiteBottom))
            }
            for (sq, col) in marks { col.setFill(); c.fill(frame(sq, cell: cell, whiteBottom: whiteBottom)) }
            for sq in 0..<64 {
                guard let p = board[sq] else { continue }
                if let m = moving, m.to == sq { continue }
                Pieces.draw(p, in: frame(sq, cell: cell, whiteBottom: whiteBottom))
            }
            if let m = moving {
                let a = frame(m.from, cell: cell, whiteBottom: whiteBottom), b = frame(m.to, cell: cell, whiteBottom: whiteBottom)
                let e = 1 - pow(1 - m.t, 3)      // ease-out
                let r = CGRect(x: a.minX + (b.minX - a.minX) * e, y: a.minY + (b.minY - a.minY) * e, width: cell, height: cell)
                Pieces.draw(m.piece, in: r)
            }
            for a in arrows where a.from != a.to {
                let l = arrowLayer(a, frameOf: { frame($0, cell: cell, whiteBottom: whiteBottom) }, cell: cell)
                c.saveGState(); l.render(in: c); c.restoreGState()
            }
        }
    }

    /// An arrow (straight, or an "L" for a knight jump) as a layer group.
    static func arrowLayer(_ a: Arrow, frameOf: (Int) -> CGRect, cell: CGFloat) -> CALayer {
        let g = CALayer()
        g.opacity = 0.82
        let s = frameOf(a.from), e = frameOf(a.to)
        let p0 = CGPoint(x: s.midX, y: s.midY), p2 = CGPoint(x: e.midX, y: e.midY)
        let df = abs(fileOf(a.from) - fileOf(a.to)), dr = abs(rankOf(a.from) - rankOf(a.to))
        var pts = [p0]
        if (df == 1 && dr == 2) || (df == 2 && dr == 1) {
            // knight: go the long way first, then turn
            let corner = dr == 2 ? CGPoint(x: p0.x, y: p2.y) : CGPoint(x: p2.x, y: p0.y)
            pts.append(corner)
        }
        pts.append(p2)
        let w = cell * 0.17, headLen = cell * 0.42, headW = cell * 0.46
        let last = pts[pts.count - 2]
        let dx = p2.x - last.x, dy = p2.y - last.y
        let len = max(1, hypot(dx, dy))
        let ux = dx / len, uy = dy / len
        let tip = CGPoint(x: p2.x - ux * cell * 0.12, y: p2.y - uy * cell * 0.12)
        let base = CGPoint(x: tip.x - ux * headLen, y: tip.y - uy * headLen)
        // start a little off the centre of the origin square
        let fx = pts[1].x - p0.x, fy = pts[1].y - p0.y, fl = max(1, hypot(fx, fy))
        pts[0] = CGPoint(x: p0.x + fx / fl * cell * 0.18, y: p0.y + fy / fl * cell * 0.18)
        pts[pts.count - 1] = base

        let shaft = CAShapeLayer()
        let sp = UIBezierPath(); sp.move(to: pts[0]); for p in pts.dropFirst() { sp.addLine(to: p) }
        shaft.path = sp.cgPath
        shaft.strokeColor = a.color.cgColor; shaft.fillColor = UIColor.clear.cgColor
        shaft.lineWidth = w; shaft.lineJoin = .miter; shaft.lineCap = .butt
        let head = CAShapeLayer()
        let hp = UIBezierPath()
        hp.move(to: tip)
        hp.addLine(to: CGPoint(x: base.x - uy * headW / 2, y: base.y + ux * headW / 2))
        hp.addLine(to: CGPoint(x: base.x + uy * headW / 2, y: base.y - ux * headW / 2))
        hp.close()
        head.path = hp.cgPath; head.fillColor = a.color.cgColor
        g.addSublayer(shaft); g.addSublayer(head)
        g.frame = CGRect(x: 0, y: 0, width: cell * 8, height: cell * 8)
        return g
    }
}
