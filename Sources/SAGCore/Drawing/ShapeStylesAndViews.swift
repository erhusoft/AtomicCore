import SwiftAttributeGraph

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
    public var miterLimit: Double
    public var dash: [Double]
    public var dashPhase: Double

    public init(
        lineWidth: Double = 1,
        miterLimit: Double = 10,
        dash: [Double] = [],
        dashPhase: Double = 0
    ) {
        self.lineWidth = lineWidth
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
        var outputs = _ViewOutputs()
        let graph = inputs.owner.graph

        let shapeView = graph.value(of: view.value)
        let engine = LayoutEngineBox { proposal in
            return shapeView.shape.sizeThatFits(proposal)
        }
        outputs[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: engine, generation: 1))

        var resolvedContent = shapeView.shape.displayListContent
        if let colorStyle = shapeView.style as? Color {
            switch resolvedContent {
            case .ellipse:
                resolvedContent = .ellipse(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .capsule:
                resolvedContent = .capsule(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .roundedRect(let cr, _, _, _, _):
                resolvedContent = .roundedRect(cornerRadius: cr, colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .fillRect:
                resolvedContent = .fillRect(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            default:
                break
            }
        }

        let item = DisplayListItem(
            frame: LayoutPoint(x: 0, y: 0),
            size: engine.size(ProposedLayoutSize.unspecified),
            version: DisplayVersion(value: 1),
            identity: UInt32(truncatingIfNeeded: view.value.id.rawValue),
            payload: 4,
            content: resolvedContent
        )
        outputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: [item]))
        return outputs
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
        var outputs = _ViewOutputs()
        let graph = inputs.owner.graph

        let shapeView = graph.value(of: view.value)
        let engine = LayoutEngineBox { proposal in
            return shapeView.shape.sizeThatFits(proposal)
        }
        outputs[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: engine, generation: 1))

        var resolvedContent = shapeView.shape.displayListContent
        if let colorStyle = shapeView.style as? Color {
            switch resolvedContent {
            case .ellipse:
                resolvedContent = .ellipse(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .capsule:
                resolvedContent = .capsule(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .roundedRect(let cr, _, _, _, _):
                resolvedContent = .roundedRect(cornerRadius: cr, colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .fillRect:
                resolvedContent = .fillRect(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            default:
                break
            }
        }

        let item = DisplayListItem(
            frame: LayoutPoint(x: 0, y: 0),
            size: engine.size(ProposedLayoutSize.unspecified),
            version: DisplayVersion(value: 1),
            identity: UInt32(truncatingIfNeeded: view.value.id.rawValue),
            payload: 4,
            content: resolvedContent
        )
        outputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: [item]))
        return outputs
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
        var outputs = _ViewOutputs()
        let graph = inputs.owner.graph

        let shapeView = graph.value(of: view.value)
        let engine = LayoutEngineBox { proposal in
            return shapeView.shape.sizeThatFits(proposal)
        }
        outputs[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: engine, generation: 1))

        var resolvedContent = shapeView.shape.displayListContent
        if let colorStyle = shapeView.style as? Color {
            switch resolvedContent {
            case .ellipse:
                resolvedContent = .ellipse(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .capsule:
                resolvedContent = .capsule(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .roundedRect(let cr, _, _, _, _):
                resolvedContent = .roundedRect(cornerRadius: cr, colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            case .fillRect:
                resolvedContent = .fillRect(colorRed: colorStyle.red, colorGreen: colorStyle.green, colorBlue: colorStyle.blue, colorAlpha: colorStyle.opacity)
            default:
                break
            }
        }

        let item = DisplayListItem(
            frame: LayoutPoint(x: 0, y: 0),
            size: engine.size(ProposedLayoutSize.unspecified),
            version: DisplayVersion(value: 1),
            identity: UInt32(truncatingIfNeeded: view.value.id.rawValue),
            payload: 4,
            content: resolvedContent
        )
        outputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: [item]))
        return outputs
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

