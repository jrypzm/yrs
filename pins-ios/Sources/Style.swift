// The look: black, soft greys, one warm red for primary actions.

import UIKit

enum Style {
    static let text = UIColor(white: 0.92, alpha: 1)
    static let dim = UIColor(white: 0.52, alpha: 1)
    static let faint = UIColor(white: 0.14, alpha: 1)
    static let card = UIColor(white: 0.10, alpha: 1)
    /// The one warm accent (Pinterest red), used only for primary actions.
    static let accent = UIColor(red: 0.90, green: 0.12, blue: 0.22, alpha: 1)
    static let link = UIColor(white: 0.92, alpha: 1)
}

extension Pin {
    /// The pin's own colour, darkened, shown while its picture loads.
    var placeholder: UIColor {
        guard let c = color else { return Style.card }
        func ch(_ s: UInt32) -> CGFloat { CGFloat((c >> s) & 0xFF) / 600 }
        return UIColor(red: ch(16), green: ch(8), blue: ch(0), alpha: 1)
    }

    /// Every picture of the pin, full size, for the full-screen viewer.
    var viewerURLs: [URL] {
        let list = isGallery ? slides : [detailPicture?.url].compactMap { $0 }
        return list.compactMap(URL.init(string:))
    }
}
