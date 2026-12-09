// The chess pieces: the "Cburnett" set by Colin M. L. Burnett — the standard pieces of Wikipedia and
// Lichess, BSD-licensed (see Pieces/CREDITS.md). Bundled as crisp 300 px PNGs and scaled down once per
// board size, so drawing is only ever a cached bitmap blit.

import UIKit

enum Pieces {
    private static let letter = ["P", "N", "B", "R", "Q", "K"]
    private static var masters: [Int: UIImage] = [:]
    private static var cache: [String: UIImage] = [:]

    static func master(_ piece: Piece) -> UIImage? {
        if let m = masters[piece.zIndex] { return m }
        let name = (piece.color == .white ? "w" : "b") + letter[piece.kind.rawValue]
        var img: UIImage? = nil
        if let path = Bundle.main.path(forResource: name, ofType: "png") { img = UIImage(contentsOfFile: path) }
        if img == nil { img = UIImage(named: name) }
        if let img = img { masters[piece.zIndex] = img }
        return img
    }

    /// The piece pre-scaled to fit a square `cell` points wide (cached per size).
    static func image(for piece: Piece, cell: CGFloat) -> UIImage {
        let px = Int((cell * UIScreen.main.scale).rounded())
        let key = "\(piece.zIndex)-\(px)"
        if let c = cache[key] { return c }
        let fmt = UIGraphicsImageRendererFormat.preferred()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: cell, height: cell), format: fmt).image { _ in
            draw(piece, in: CGRect(x: 0, y: 0, width: cell, height: cell))
        }
        cache[key] = img
        return img
    }

    /// Draw a piece into a square (with the small margin the set is designed for).
    static func draw(_ piece: Piece, in rect: CGRect) {
        let inset = rect.width * 0.035
        master(piece)?.draw(in: rect.insetBy(dx: inset, dy: inset))
    }

    static func preload(cell: CGFloat) {
        for c in [Color.white, .black] { for k in Kind.allCases { _ = image(for: Piece(color: c, kind: k), cell: cell) } }
    }
}
