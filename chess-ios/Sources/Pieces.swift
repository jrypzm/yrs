// Piece artwork — the classic Cburnett Staunton set (see Pieces/CREDITS.md), shipped as PNGs in the app
// bundle. Each master image is loaded once and redrawn crisply at the exact cell size the board needs,
// then cached. No runtime SVG, no third-party code — just image files, so the build stays a plain swiftc.

import UIKit

enum Pieces {
    private static let letter = ["P", "N", "B", "R", "Q", "K"]        // indexed by Kind.rawValue
    private static var masters: [Int: UIImage] = [:]                  // zIndex -> full-resolution master
    private static var cache: [String: UIImage] = [:]                 // "zIndex-px" -> sized & cached

    private static func master(_ piece: Piece) -> UIImage? {
        if let m = masters[piece.zIndex] { return m }
        let name = (piece.color == .white ? "w" : "b") + letter[piece.kind.rawValue]   // e.g. "wN", "bQ"
        var img = UIImage(named: name)
        if img == nil, let path = Bundle.main.path(forResource: name, ofType: "png") {
            img = UIImage(contentsOfFile: path)
        }
        if let img = img { masters[piece.zIndex] = img }
        return img
    }

    /// A piece image sized for a `cell`-point square, drawn crisply for this screen and cached.
    static func image(for piece: Piece, cell: CGFloat) -> UIImage {
        let scale = UIScreen.main.scale
        let px = Int((cell * scale).rounded())
        let key = "\(piece.zIndex)-\(px)"
        if let c = cache[key] { return c }
        guard let m = master(piece) else { return UIImage() }

        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.opaque = false
        fmt.scale = scale
        let inset = cell * 0.035                                       // a hair of breathing room in the square
        let img = UIGraphicsImageRenderer(size: CGSize(width: cell, height: cell), format: fmt).image { _ in
            m.draw(in: CGRect(x: inset, y: inset, width: cell - 2 * inset, height: cell - 2 * inset))
        }
        cache[key] = img
        return img
    }

    /// Render every piece for a cell size up front, so the first move doesn't hitch.
    static func preload(cell: CGFloat) {
        for color in [Color.white, .black] {
            for kind in Kind.allCases { _ = image(for: Piece(color: color, kind: kind), cell: cell) }
        }
    }
}
