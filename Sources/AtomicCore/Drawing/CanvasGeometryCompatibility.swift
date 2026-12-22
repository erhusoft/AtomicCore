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

private func point(_ p: CGPoint) -> LayoutPoint { LayoutPoint(x: Double(p.x), y: Double(p.y)) }
private func area(_ r: CGRect) -> LayoutRect {
    LayoutRect(x: Double(r.origin.x), y: Double(r.origin.y), width: Double(r.size.width), height: Double(r.size.height))
}

extension GraphicsContext {
    public mutating func draw(_ text: ResolvedText, at p: CGPoint, anchor: UnitPoint = .center) { draw(text, at: point(p), anchor: anchor) }
    public mutating func draw(_ text: ResolvedText, in rect: CGRect) { draw(text, in: area(rect)) }
    public mutating func draw(_ image: Image, at p: CGPoint, anchor: UnitPoint = .center) { draw(image, at: point(p), anchor: anchor) }
    public mutating func draw(_ image: Image, in rect: CGRect, style: FillStyle = FillStyle()) { draw(image, in: area(rect), style: style) }
    public mutating func draw(_ image: ResolvedImage, at p: CGPoint, anchor: UnitPoint = .center) { draw(image, at: point(p), anchor: anchor) }
    public mutating func draw(_ image: ResolvedImage, in rect: CGRect, style: FillStyle = FillStyle()) { draw(image, in: area(rect), style: style) }
    public mutating func draw(_ symbol: ResolvedSymbol, at p: CGPoint, anchor: UnitPoint = .center) { draw(symbol, at: point(p), anchor: anchor) }
    public mutating func draw(_ symbol: ResolvedSymbol, in rect: CGRect) { draw(symbol, in: area(rect)) }
}

extension GraphicsContext.Shading {
    /// A linear gradient between two points of the context.
    public static func linearGradient(_ gradient: Gradient, startPoint: CGPoint, endPoint: CGPoint,
                                      options: GraphicsContext.GradientOptions = .init()) -> Self {
        .linearGradient(gradient, startPoint: point(startPoint), endPoint: point(endPoint), options: options)
    }

    /// A radial gradient around a point of the context.
    public static func radialGradient(_ gradient: Gradient, center: CGPoint, startRadius: Double, endRadius: Double,
                                      options: GraphicsContext.GradientOptions = .init()) -> Self {
        .radialGradient(gradient, center: point(center), startRadius: startRadius, endRadius: endRadius, options: options)
    }

    /// A gradient that turns around a point of the context, from `angle`.
    public static func conicGradient(_ gradient: Gradient, center: CGPoint, angle: Angle = Angle(),
                                     options: GraphicsContext.GradientOptions = .init()) -> Self {
        .conicGradient(gradient, center: point(center), angle: angle, options: options)
    }

    /// An image over and over, one of them at `origin`.
    public static func tiledImage(_ image: Image, origin: CGPoint, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
                                  scale: Double = 1) -> Self {
        .tiledImage(image, origin: point(origin), sourceRect: area(sourceRect), scale: scale)
    }
}

extension GraphicsContext.ResolvedText {
    /// The size the text takes inside `size`.
    public func measure(in size: CGSize) -> CGSize {
        let measured = measure(in: LayoutSize(width: Double(size.width), height: Double(size.height)))
        return CGSize(width: measured.width, height: measured.height)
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
