import Foundation
import struct AtomicGraphics.CGAffineTransform
import enum AtomicGraphics.CGLineCap
import enum AtomicGraphics.CGLineJoin

extension GraphicsContext {
    /// The transform from later drawing coordinates to the canvas.
    public var transform: AtomicGraphics.CGAffineTransform.PlatformValue {
        get { graphicsTransform.platformValue }
        set { graphicsTransform = .init(platformValue: newValue) }
    }

    /// Applies the platform matrix before the current transform.
    public mutating func concatenate(_ matrix: AtomicGraphics.CGAffineTransform.PlatformValue) {
        concatenate(graphicsTransform: .init(platformValue: matrix))
    }
}

extension StrokeStyle {
    public var lineCap: AtomicGraphics.CGLineCap.PlatformValue {
        get { graphicsLineCap.platformValue }
        set { graphicsLineCap = .init(platformValue: newValue) }
    }

    public var lineJoin: AtomicGraphics.CGLineJoin.PlatformValue {
        get { graphicsLineJoin.platformValue }
        set { graphicsLineJoin = .init(platformValue: newValue) }
    }

    public init(
        lineWidth: Double = 1,
        lineCap: AtomicGraphics.CGLineCap.PlatformValue = .butt,
        lineJoin: AtomicGraphics.CGLineJoin.PlatformValue = .miter,
        miterLimit: Double = 10,
        dash: [CGFloat] = [],
        dashPhase: Double = 0
    ) {
        self.init(lineWidth: lineWidth,
                  graphicsLineCap: .init(platformValue: lineCap),
                  graphicsLineJoin: .init(platformValue: lineJoin),
                  miterLimit: miterLimit, dash: dash, dashPhase: dashPhase)
    }
}
