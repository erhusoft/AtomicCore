import Foundation
import AtomicGraphics

/// The rectangles of the layout: the ones of the platform, as in `SwiftUI`.
public typealias LayoutRect = AtomicGraphics.CGRect.PlatformValue

extension LayoutRect {
    init(size: LayoutSize) { self.init(origin: .zero, size: size) }

    /// What this rectangle and `other` have in common, which is empty at a corner of this one when they have nothing.
    func overlap(with other: LayoutRect) -> LayoutRect {
        let x = max(minX, other.minX), y = max(minY, other.minY)
        return LayoutRect(x: x, y: y, width: max(0, min(maxX, other.maxX) - x), height: max(0, min(maxY, other.maxY) - y))
    }
}
