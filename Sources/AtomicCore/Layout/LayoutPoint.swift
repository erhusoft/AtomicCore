import AtomicGraphics

/// The points of the layout: the ones of the platform, as in `SwiftUI`.
public typealias LayoutPoint = AtomicGraphics.CGPoint.PlatformValue

extension LayoutPoint {
    @_spi(Host) public var graphicsPoint: AtomicGraphics.CGPoint { .init(platformValue: self) }
}
