import AtomicGraphics

/// The points of the layout: the ones of the platform, as in `SwiftUI`.
public typealias LayoutPoint = AtomicGraphics.CGPoint.PlatformValue

extension LayoutPoint {
    @_spi(Host) public var graphicsPoint: AtomicGraphics.CGPoint { .init(platformValue: self) }

    #if canImport(CoreGraphics)
    // Elsewhere both points are the same type, which has it already.
    func squaredDistance(to other: LayoutPoint) -> Double {
        graphicsPoint.squaredDistance(to: other.graphicsPoint)
    }
    #endif
}
