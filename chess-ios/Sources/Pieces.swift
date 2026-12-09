// Piece artwork. Each piece is drawn from its Unicode chess glyph in two passes — a solid body in the
// piece's own colour, then the SAME glyph stroked (outline only) in a contrasting colour on top. Drawing
// the identical glyph twice keeps the outline in perfect register, so white and black both read crisply
// on light and dark squares. Images are cached per colour+size. No image assets to ship; the app stays tiny.

import UIKit

enum Pieces {
    // Solid (filled) glyphs, tinted per colour so the two sides match in weight: P N B R Q K.
    private static let glyph: [UInt32] = [0x265F, 0x265E, 0x265D, 0x265C, 0x265B, 0x265A]
    private static var cache: [String: UIImage] = [:]

    static func image(for piece: Piece, cell: CGFloat) -> UIImage {
        let scale = UIScreen.main.scale
        let px = Int((cell * scale).rounded())
        let key = "\(piece.zIndex)-\(px)"
        if let c = cache[key] { return c }

        // Body fill and a contrasting outline. White: ivory body, near-black edge. Black: charcoal body,
        // light edge so it still pops on a dark square.
        let fill: UIColor = piece.color == .white
            ? UIColor(red: 0.98, green: 0.98, blue: 0.96, alpha: 1)
            : UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1)
        let edge: UIColor = piece.color == .white
            ? UIColor(white: 0.08, alpha: 1)
            : UIColor(white: 0.86, alpha: 1)

        let fontSize = cell * 0.80
        let font = UIFont.systemFont(ofSize: fontSize)
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let str = String(UnicodeScalar(glyph[piece.kind.rawValue])!) as NSString

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: cell, height: cell))
        let img = renderer.image { _ in
            let lineHeight = font.lineHeight
            let rect = CGRect(x: 0, y: (cell - lineHeight) / 2, width: cell, height: lineHeight)
            // 1) Solid body in the piece's colour.
            str.draw(in: rect, withAttributes: [
                .font: font, .foregroundColor: fill, .paragraphStyle: para,
            ])
            // 2) The same glyph, outline only (positive strokeWidth = stroke, no fill), in the edge colour.
            str.draw(in: rect, withAttributes: [
                .font: font, .foregroundColor: edge, .strokeColor: edge, .strokeWidth: 4.0, .paragraphStyle: para,
            ])
        }
        cache[key] = img
        return img
    }

    /// Render all pieces for a cell size up front, so the first move doesn't hitch.
    static func preload(cell: CGFloat) {
        for color in [Color.white, .black] {
            for kind in Kind.allCases { _ = image(for: Piece(color: color, kind: kind), cell: cell) }
        }
    }
}
