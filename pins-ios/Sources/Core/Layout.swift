// The maths of the two-column picture grid, kept apart from UIKit so it's tested on Linux.
// Frames are added page by page (nothing already placed ever moves), and the tiles on screen are
// found by binary search, so the 5,000th pin costs the same as the 5th.

import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

struct MasonryMath: Sendable {
    let width: Double
    let gap: Double
    let columns: Int
    let top: Double
    private(set) var frames: [CGRect] = []
    private var bottoms: [Double]
    private var tallest: Double = 0

    init(width: Double, gap: Double = 10, columns: Int = 2, top: Double = 0) {
        self.width = width; self.gap = gap; self.columns = max(1, columns); self.top = top
        bottoms = Array(repeating: top + gap, count: max(1, columns))
    }

    /// The width of one column.
    var columnWidth: Double { floor((width - gap * Double(columns + 1)) / Double(columns)) }

    /// The grid's full height.
    var height: Double { max(bottoms.max() ?? top, top) }

    var count: Int { frames.count }

    /// Places more tiles, each under the shortest column. `ratios` are height ÷ width.
    mutating func append(ratios: [Double]) {
        let w = columnWidth
        frames.reserveCapacity(frames.count + ratios.count)
        for r in ratios {
            var c = 0
            for i in 1 ..< columns where bottoms[i] < bottoms[c] { c = i }
            let h = ceil(w * r)
            let x: Double = gap + Double(c) * (w + gap)
            let y: Double = bottoms[c]
            frames.append(CGRect(x: x, y: y, width: w, height: h))
            bottoms[c] += h + gap
            tallest = max(tallest, h)
        }
    }

    /// Indexes of the tiles that touch the band `minY…maxY`. Each tile's top is never above the previous
    /// tile's top (it always goes under the shortest column), so tops are sorted and binary search works.
    func visible(minY: Double, maxY: Double) -> Range<Int> {
        guard !frames.isEmpty, maxY >= minY else { return 0 ..< 0 }
        let lo = firstIndex { Double($0.minY) >= minY - tallest - gap }
        let hi = firstIndex { Double($0.minY) > maxY }
        return lo ..< max(lo, hi)
    }

    /// First index whose frame satisfies `pred` (which must be false…false true…true over the frames).
    private func firstIndex(_ pred: (CGRect) -> Bool) -> Int {
        var lo = 0, hi = frames.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if pred(frames[mid]) { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }
}
