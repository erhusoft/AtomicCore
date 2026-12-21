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

    /// Draws text so that its `anchor` point sits on a `CGPoint`.
    public mutating func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(text, at: LayoutPoint(x: Double(point.x), y: Double(point.y)), anchor: anchor)
    }

    /// Draws text inside a `CGRect`, starting at its top leading corner.
    public mutating func draw(_ text: Text, in rect: CGRect) {
        draw(text, in: LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                                  width: Double(rect.size.width), height: Double(rect.size.height)))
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
        dash: [Double] = [],
        dashPhase: Double = 0
    ) {
        self.init(lineWidth: lineWidth,
                  graphicsLineCap: .init(platformValue: lineCap),
                  graphicsLineJoin: .init(platformValue: lineJoin),
                  miterLimit: miterLimit, dash: dash, dashPhase: dashPhase)
    }
}

extension Canvas {
    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, CGSize) -> Void,
        @ViewBuilder symbols: () -> Symbols
    ) {
        self.init(
            opaque: opaque,
            colorMode: colorMode,
            rendersAsynchronously: rendersAsynchronously,
            renderer: { (context: inout GraphicsContext, size: LayoutSize) in
                renderer(&context, CGSize(width: size.width, height: size.height))
            },
            symbols: symbols
        )
    }
}

extension Canvas where Symbols == EmptyView {
    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, CGSize) -> Void
    ) {
        self.init(
            opaque: opaque,
            colorMode: colorMode,
            rendersAsynchronously: rendersAsynchronously,
            renderer: { (context: inout GraphicsContext, size: LayoutSize) in
                renderer(&context, CGSize(width: size.width, height: size.height))
            },
            symbols: { EmptyView() }
        )
    }
}
