import AtomicGraph
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif

/// Options for filling a path (`SwiftUI.FillStyle`).
public struct FillStyle: Equatable, Sendable {
    /// A Boolean value that indicates whether the path uses the even-odd winding rule.
    public var isEOFilled: Bool

    /// A Boolean value that indicates whether to apply antialiasing.
    public var isAntialiased: Bool

    public init(eoFill: Bool = false, antialiased: Bool = true) {
        self.isEOFilled = eoFill
        self.isAntialiased = antialiased
    }
}

/// The style of a stroked line (`SwiftUI.StrokeStyle`).
public struct StrokeStyle: Equatable, Sendable {
    public var lineWidth: Double
    /// How the open ends of the line are drawn.
    public var lineCap: CGLineCap
    /// How the corners of the line are drawn.
    public var lineJoin: CGLineJoin
    public var miterLimit: Double
    public var dash: [Double]
    public var dashPhase: Double

    public init(
        lineWidth: Double = 1,
        lineCap: CGLineCap = .butt,
        lineJoin: CGLineJoin = .miter,
        miterLimit: Double = 10,
        dash: [Double] = [],
        dashPhase: Double = 0
    ) {
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.lineJoin = lineJoin
        self.miterLimit = miterLimit
        self.dash = dash
        self.dashPhase = dashPhase
    }
}

/// A shape that has a capsule profile (`SwiftUI.Capsule`).
public struct Capsule: Shape, Equatable, Sendable {
    public init() {}

    public var displayListContent: DisplayListContent {
        .capsule(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0)
    }

    public func path(in rect: LayoutRect) -> Path {
        let cornerRadius = min(rect.size.width, rect.size.height) / 2
        return RoundedRectangle(cornerRadius: cornerRadius).path(in: rect)
    }
}

/// A view that displays a filled shape (`SwiftUI._ShapeView`).
public struct _ShapeView<Content: Shape, Style: ShapeStyle>: View {
    public typealias Body = Never

    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle

    public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
    }

    public var body: Never {
        fatalError("_ShapeView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let shapeView = source.value
            let style = resolvedShapeStyle(shapeView.style, environment: environment.value)
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in shapeView.shape.sizeThatFits(proposal) },
                draw: { frame in
                    shadowed([shapeItem(shapeView.shape, style: style, frame: frame, identity: identity,
                                        fillStyle: shapeView.fillStyle)], by: style.shadow)
                })
        }
    }
}

/// A view that displays a stroked shape (`SwiftUI.StrokeShapeView`).
public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Placeholder: View>: View {
    public typealias Body = Never

    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle

    public init(shape: Content, style: Style, strokeStyle: StrokeStyle) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
    }

    public var body: Never {
        fatalError("StrokeShapeView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let shapeView = source.value
            let style = resolvedShapeStyle(shapeView.style, environment: environment.value)
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in shapeView.shape.sizeThatFits(proposal) },
                draw: { frame in
                    var item = outline(shapeItem(shapeView.shape, style: style, frame: frame, identity: identity),
                                       lineWidth: shapeView.strokeStyle.lineWidth)
                    item.strokeStyle = shapeView.strokeStyle
                    return [item]
                })
        }
    }
}

/// A view that displays a shape stroked inside its border (`SwiftUI.StrokeBorderShapeView`).
public struct StrokeBorderShapeView<Content: Shape, Style: ShapeStyle, Placeholder: View>: View {
    public typealias Body = Never

    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle

    public init(shape: Content, style: Style, strokeStyle: StrokeStyle) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
    }

    public var body: Never {
        fatalError("StrokeBorderShapeView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let shapeView = source.value
            let style = resolvedShapeStyle(shapeView.style, environment: environment.value)
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in shapeView.shape.sizeThatFits(proposal) },
                draw: { frame in
                    // The whole line stays inside the shape's region.
                    let width = shapeView.strokeStyle.lineWidth
                    let inner = LayoutRect(
                        x: frame.origin.x + width / 2,
                        y: frame.origin.y + width / 2,
                        width: max(0, frame.width - width),
                        height: max(0, frame.height - width))
                    var item = outline(shapeItem(shapeView.shape, style: style, frame: inner, identity: identity),
                                       lineWidth: width)
                    item.strokeStyle = shapeView.strokeStyle
                    return [item]
                })
        }
    }
}

/// A shape that represents a trimmed portion of another shape (`SwiftUI._TrimmedShape`).
public struct _TrimmedShape<S: Shape>: Shape {
    public var shape: S
    public var startFraction: Double
    public var endFraction: Double

    public init(shape: S, startFraction: Double, endFraction: Double) {
        self.shape = shape
        self.startFraction = startFraction
        self.endFraction = endFraction
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect)
    }
}

extension Shape {
    /// Fills this shape with a color or shape style.
    public func fill<S: ShapeStyle>(_ style: S, style fillStyle: FillStyle = FillStyle()) -> _ShapeView<Self, S> {
        _ShapeView(shape: self, style: style, fillStyle: fillStyle)
    }

    /// Strokes the outline of this shape with a color and stroke style.
    public func stroke<S: ShapeStyle>(_ style: S, style strokeStyle: StrokeStyle) -> StrokeShapeView<Self, S, EmptyView> {
        StrokeShapeView(shape: self, style: style, strokeStyle: strokeStyle)
    }

    /// Strokes the outline of this shape with a color and line width.
    public func stroke<S: ShapeStyle>(_ style: S, lineWidth: Double = 1) -> StrokeShapeView<Self, S, EmptyView> {
        stroke(style, style: StrokeStyle(lineWidth: lineWidth))
    }

    /// Trims this shape to a fraction of its total path.
    public func trim(from startFraction: Double = 0, to endFraction: Double = 1) -> _TrimmedShape<Self> {
        _TrimmedShape(shape: self, startFraction: startFraction, endFraction: endFraction)
    }
}


/// Turns the item of a filled shape into its outline.
private func outline(_ item: DisplayListItem, lineWidth: Double) -> DisplayListItem {
    var item = item
    switch item.content {
    case .fillRect(let r, let g, let b, let a):
        item.content = .strokeRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .roundedRect(let radius, let r, let g, let b, let a):
        item.content = .strokeRoundedRect(
            cornerRadius: radius, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .capsule(let r, let g, let b, let a):
        item.content = .strokeRoundedRect(
            cornerRadius: min(item.size.width, item.size.height) / 2,
            colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .ellipse(let r, let g, let b, let a):
        item.content = .strokeEllipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .path(let description, let r, let g, let b, let a, _, _, let elements):
        item.content = .path(
            description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
            isStroke: true, lineWidth: lineWidth, elements: elements)
    default:
        break
    }
    return item
}

private func resolvedShapeStyle(_ style: some ShapeStyle, environment: EnvironmentValues) -> AnyShapeStyle {
    if style is TintShapeStyle {
        return AnyShapeStyle(environment._tint ?? Color.accentColor)
    }
    if style is ForegroundStyle {
        return environment.explicitForegroundStyle ?? AnyShapeStyle(Color.white)
    }
    return AnyShapeStyle(style).inheriting(environment.foregroundStyle)
}

/// `items` wrapped in the drop shadow of a style; inner shadows are not drawn.
func shadowed(_ items: [DisplayListItem], by shadow: ShadowStyle?) -> [DisplayListItem] {
    guard let shadow, !shadow.isInner, let first = items.first else { return items }
    func marker(_ content: DisplayListContent) -> DisplayListItem {
        DisplayListItem(frame: first.frame, size: .zero, version: DisplayVersion(value: 1), identity: first.identity,
                        payload: 6, content: content)
    }
    let color = shadow.color
    return [marker(.beginShadow(radius: shadow.radius, x: shadow.x, y: shadow.y, red: color.red, green: color.green,
                                blue: color.blue, alpha: color.opacity))]
        + items + [marker(.endEffect)]
}

/// The display item of a filled shape; a color style replaces the shape's default colors.
func shapeItem<S: Shape>(
    _ shape: S,
    style: AnyShapeStyle,
    frame: LayoutRect,
    identity: UInt32,
    fillStyle: FillStyle = FillStyle()
) -> DisplayListItem {
    var frame = frame
    if shape is Circle {
        let side = min(frame.width, frame.height)
        frame = LayoutRect(x: frame.origin.x + (frame.width - side) / 2,
                           y: frame.origin.y + (frame.height - side) / 2, width: side, height: side)
    }
    var content = shape.displayListContent
    if case let .path(description, r, g, b, a, isStroke, width, elements) = content {
        // A shape without content of its own is drawn from its path, laid out in its own frame.
        let local = elements.isEmpty
            ? shape.path(in: LayoutRect(origin: .zero, size: frame.size))
            : Path(elements)
        let placed = local.offsetBy(dx: frame.origin.x, dy: frame.origin.y)
        frame = placed.boundingRect
        content = .path(description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
                        isStroke: isStroke, lineWidth: width, elements: placed.elements)
    }
    if let color = style.color {
        let (r, g, b, a) = (color.red, color.green, color.blue, color.opacity)
        switch content {
        case .ellipse:
            content = .ellipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case .capsule:
            content = .capsule(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case .roundedRect(let cr, _, _, _, _):
            content = .roundedRect(cornerRadius: cr, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case .fillRect:
            content = .fillRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case let .path(description, _, _, _, _, isStroke, width, elements):
            content = .path(description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
                            isStroke: isStroke, lineWidth: width, elements: elements)
        default:
            break
        }
    }
    var item = DisplayListItem(
        frame: frame.origin,
        size: frame.size,
        version: DisplayVersion(value: 1),
        identity: identity,
        payload: 4,
        content: content
    )
    item.foregroundGradient = style.gradient
    if let fractions = style.radiusFractions,
       case let .radialGradient(cx, cy, _, _, stops)? = style.gradient {
        let side = min(frame.width, frame.height)
        item.foregroundGradient = .radialGradient(centerX: cx, centerY: cy, startRadius: fractions.start * side,
                                                  endRadius: fractions.end * side, stops: stops)
    }
    item.isEOFilled = fillStyle.isEOFilled
    return item
}
