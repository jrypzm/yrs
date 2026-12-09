// The board you see and touch. Squares, coordinates and highlights are drawn in draw(rect:);
// pieces are lightweight image views on top, so they animate and drag smoothly. It reports the
// moves you attempt to its delegate (the game screen), which decides what's legal and performs them.

import UIKit

protocol BoardViewDelegate: AnyObject {
    func boardCanSelect(_ square: Int) -> Bool
    func boardTargets(from square: Int) -> [Int]
    func boardMove(from: Int, to: Int, wasDrag: Bool)
}

final class BoardView: UIView {

    weak var delegate: BoardViewDelegate?

    var snapshot: [Piece?] = Array(repeating: nil, count: 64)
    var whiteBottom = true { didSet { rebuildPieceViews(); setNeedsDisplay() } }
    var theme = Settings.shared.theme { didSet { setNeedsDisplay() } }
    var showCoords = Settings.shared.coordsOn { didSet { setNeedsDisplay() } }

    private var lastMove: (from: Int, to: Int)?
    private var checkSquare: Int?
    private var selected: Int?
    private var legalTargets: Set<Int> = []

    private var pieceViews: [Int: UIImageView] = [:]
    private var cell: CGFloat = 0

    // Drag state
    private var draggingFrom: Int?
    private var dragOrigin: CGPoint = .zero
    private var didDrag = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        clipsToBounds = true
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 0, alpha: 0.22).cgColor
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Geometry

    private func squareFrame(_ sq: Int) -> CGRect {
        let f = fileOf(sq), r = rankOf(sq)
        let col = whiteBottom ? f : 7 - f
        let row = whiteBottom ? 7 - r : r
        return CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
    }

    private func squareAt(_ p: CGPoint) -> Int? {
        guard cell > 0 else { return nil }
        let col = Int(p.x / cell), row = Int(p.y / cell)
        guard col >= 0, col < 8, row >= 0, row < 8 else { return nil }
        let f = whiteBottom ? col : 7 - col
        let r = whiteBottom ? 7 - row : row
        return squareOf(file: f, rank: r)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let newCell = bounds.width / 8
        if abs(newCell - cell) > 0.5 { cell = newCell; rebuildPieceViews() }
        else { cell = newCell; for (sq, v) in pieceViews { v.frame = squareFrame(sq) } }
        setNeedsDisplay()
    }

    // MARK: Updating

    /// Show a board. If `animating` is set (a tap or bot move), the moving piece slides; otherwise it just appears.
    func update(board: [Piece?], lastMove: (Int, Int)?, check: Int?, animating: Move?, completion: (() -> Void)? = nil) {
        self.lastMove = lastMove
        self.checkSquare = check
        selected = nil
        legalTargets = []
        setNeedsDisplay()

        if let m = animating, let mover = pieceViews[m.from], cell > 0 {
            animate(move: m, newBoard: board, mover: mover, completion: completion)
        } else {
            snapshot = board
            rebuildPieceViews()
            completion?()
        }
    }

    func setSelection(_ square: Int?, targets: [Int]) {
        selected = square
        legalTargets = Set(targets)
        setNeedsDisplay()
    }

    private func animate(move m: Move, newBoard: [Piece?], mover: UIImageView, completion: (() -> Void)?) {
        // Which square (if any) loses a piece.
        var capturedSquare = -1
        if m.flag == .enPassant { capturedSquare = squareOf(file: fileOf(m.to), rank: rankOf(m.from)) }
        else if snapshot[m.to] != nil { capturedSquare = m.to }
        let capturedView = capturedSquare >= 0 ? pieceViews[capturedSquare] : nil

        // Castling rook, if any.
        var rookView: UIImageView?
        var rookTarget: CGRect = .zero
        if m.flag == .castle {
            let (rf, rt): (Int, Int)
            switch m.to { case 6: (rf, rt) = (7, 5); case 2: (rf, rt) = (0, 3); case 62: (rf, rt) = (63, 61); default: (rf, rt) = (56, 59) }
            rookView = pieceViews[rf]; rookTarget = squareFrame(rt)
        }

        bringSubviewToFront(mover)
        UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut], animations: {
            mover.frame = self.squareFrame(m.to)
            rookView?.frame = rookTarget
            capturedView?.alpha = 0
        }, completion: { _ in
            self.snapshot = newBoard
            self.rebuildPieceViews()
            completion?()
        })
    }

    private func rebuildPieceViews() {
        for (_, v) in pieceViews { v.removeFromSuperview() }
        pieceViews.removeAll(keepingCapacity: true)
        guard cell > 0 else { return }
        for sq in 0..<64 {
            guard let p = snapshot[sq] else { continue }
            let iv = UIImageView(image: Pieces.image(for: p, cell: cell))
            iv.frame = squareFrame(sq)
            iv.isUserInteractionEnabled = false
            addSubview(iv)
            pieceViews[sq] = iv
        }
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard cell > 0, let ctx = UIGraphicsGetCurrentContext() else { return }

        for sq in 0..<64 {
            let frame = squareFrame(sq)
            let isLight = (fileOf(sq) + rankOf(sq)) % 2 == 1
            (isLight ? theme.light : theme.dark).setFill()
            ctx.fill(frame)
            if let lm = lastMove, lm.from == sq || lm.to == sq { theme.lastMove.setFill(); ctx.fill(frame) }
            if selected == sq { theme.select.setFill(); ctx.fill(frame) }
            if checkSquare == sq {
                Palette.danger.withAlphaComponent(0.55).setFill()
                ctx.fillEllipse(in: frame.insetBy(dx: cell * 0.06, dy: cell * 0.06))
            }
        }

        if showCoords { drawCoordinates(ctx) }

        // Legal-move hints: a dot on an empty target, a ring on a capture.
        for t in legalTargets {
            let frame = squareFrame(t)
            if snapshot[t] != nil {
                UIColor(white: 0.0, alpha: 0.28).setStroke()
                let ring = UIBezierPath(ovalIn: frame.insetBy(dx: cell * 0.06, dy: cell * 0.06))
                ring.lineWidth = cell * 0.08
                ring.stroke()
            } else {
                UIColor(white: 0.0, alpha: 0.22).setFill()
                let r = cell * 0.16
                let dot = CGRect(x: frame.midX - r, y: frame.midY - r, width: r * 2, height: r * 2)
                ctx.fillEllipse(in: dot)
            }
        }
    }

    private func drawCoordinates(_ ctx: CGContext) {
        let files = "abcdefgh", ranks = "12345678"
        let fontSize = cell * 0.22
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        for i in 0..<8 {
            // file letters along the bottom edge
            let fileChar = String(files[files.index(files.startIndex, offsetBy: whiteBottom ? i : 7 - i)])
            let bottomSq = squareOf(file: whiteBottom ? i : 7 - i, rank: whiteBottom ? 0 : 7)
            let bf = squareFrame(bottomSq)
            let lightBottom = (fileOf(bottomSq) + rankOf(bottomSq)) % 2 == 1
            draw(fileChar, at: CGPoint(x: bf.maxX - fontSize * 0.75, y: bf.maxY - fontSize * 1.15), font: font,
                 color: (lightBottom ? theme.dark : theme.light).withAlphaComponent(0.8))
            // rank numbers along the left edge
            let rankChar = String(ranks[ranks.index(ranks.startIndex, offsetBy: whiteBottom ? 7 - i : i)])
            let leftSq = squareOf(file: whiteBottom ? 0 : 7, rank: whiteBottom ? 7 - i : i)
            let lf = squareFrame(leftSq)
            let lightLeft = (fileOf(leftSq) + rankOf(leftSq)) % 2 == 1
            draw(rankChar, at: CGPoint(x: lf.minX + fontSize * 0.25, y: lf.minY + fontSize * 0.15), font: font,
                 color: (lightLeft ? theme.dark : theme.light).withAlphaComponent(0.8))
        }
    }

    private func draw(_ s: String, at p: CGPoint, font: UIFont, color: UIColor) {
        (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: color])
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, cell > 0, let sq = squareAt(t.location(in: self)) else { return }
        // If a piece is already picked and this is one of its legal targets → move (tap-to-move).
        if let sel = selected, legalTargets.contains(sq) {
            commit(from: sel, to: sq, wasDrag: false)
            return
        }
        if delegate?.boardCanSelect(sq) == true {
            select(sq)
            draggingFrom = sq
            dragOrigin = t.location(in: self)
            didDrag = false
            if let v = pieceViews[sq] { lift(v) }
        } else {
            deselect()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let from = draggingFrom, let v = pieceViews[from] else { return }
        let p = t.location(in: self)
        if !didDrag, hypot(p.x - dragOrigin.x, p.y - dragOrigin.y) > cell * 0.18 { didDrag = true }
        if didDrag {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            v.center = p
            CATransaction.commit()
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let from = draggingFrom else { return }
        draggingFrom = nil
        let target = squareAt(t.location(in: self))
        if let v = pieceViews[from] { drop(v) }
        if didDrag {
            if let to = target, to != from, legalTargets.contains(to) {
                commit(from: from, to: to, wasDrag: true)
            } else {
                // snap back and keep the selection visible
                if let v = pieceViews[from] { UIView.animate(withDuration: 0.12) { v.frame = self.squareFrame(from) } }
            }
        }
        // a plain tap (no drag) leaves the piece selected with its dots showing
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let from = draggingFrom, let v = pieceViews[from] { drop(v); v.frame = squareFrame(from) }
        draggingFrom = nil
    }

    private func select(_ sq: Int) {
        selected = sq
        legalTargets = Set(delegate?.boardTargets(from: sq) ?? [])
        setNeedsDisplay()
    }

    private func deselect() {
        selected = nil
        legalTargets = []
        setNeedsDisplay()
    }

    private func commit(from: Int, to: Int, wasDrag: Bool) {
        deselect()
        delegate?.boardMove(from: from, to: to, wasDrag: wasDrag)
    }

    private func lift(_ v: UIImageView) {
        bringSubviewToFront(v)
        v.layer.shadowColor = UIColor.black.cgColor
        v.layer.shadowOpacity = 0.35
        v.layer.shadowRadius = cell * 0.08
        v.layer.shadowOffset = CGSize(width: 0, height: cell * 0.03)
        UIView.animate(withDuration: 0.1) { v.transform = CGAffineTransform(scaleX: 1.12, y: 1.12) }
    }

    private func drop(_ v: UIImageView) {
        v.layer.shadowOpacity = 0
        UIView.animate(withDuration: 0.1) { v.transform = .identity }
    }
}
