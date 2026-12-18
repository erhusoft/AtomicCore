import AtomicGraph

/// A 2D shape that can be used to draw paths and views (`SwiftUI.Shape` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public protocol Shape: Animatable, View {
    /// Describes this shape as a path within a rectangular frame of reference.
    func path(in rect: LayoutRect) -> Path

    /// Proposes a size for this shape.
    func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize

    /// Produces the structured display list content for this shape.
    var displayListContent: DisplayListContent { get }

    /// What the shape is drawn as; most shapes are filled (`SwiftUI.Shape.role`).
    static var role: ShapeRole { get }
}

extension Shape {
    public static var role: ShapeRole { .fill }

    /// A path with no elements, which stands for the shape's own `path(in:)`.
    public var displayListContent: DisplayListContent {
        .path(description: "Shape", colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0,
              isStroke: false, lineWidth: 1.0, elements: [])
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
    }

    public var body: Never {
        fatalError("Shape.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        guard environment.value.explicitForegroundStyle != nil else { return _ViewOutputs() }
        return makeNodeOutputs(in: inputs.owner) {
            let shape = source.value
            let style = environment.value.foregroundStyle
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(measure: { shape.sizeThatFits($0) }, draw: { frame in
                [shapeItem(shape, style: style, frame: frame, identity: identity)]
            })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Self>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// A rectangular shape (`SwiftUI.Rectangle` [O, DISENO-FRONTERA §1.4]).
public struct Rectangle: Shape, Equatable, Sendable {
    public init() {}

    public var displayListContent: DisplayListContent {
        .fillRect(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0)
    }

    public func path(in rect: LayoutRect) -> Path {
        Path(rect)
    }
}

/// A circular shape (`SwiftUI.Circle` [O, DISENO-FRONTERA §1.4]).
public struct Circle: Shape, Equatable, Sendable {
    public init() {}

    public var displayListContent: DisplayListContent {
        .ellipse(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0)
    }

    public func path(in rect: LayoutRect) -> Path {
        let side = min(rect.size.width, rect.size.height)
        let centeredOrigin = LayoutPoint(
            x: rect.origin.x + (rect.size.width - side) / 2,
            y: rect.origin.y + (rect.size.height - side) / 2
        )
        return Path(ellipseIn: LayoutRect(origin: centeredOrigin, size: LayoutSize(width: side, height: side)))
    }
}

/// An ellipse shape (`SwiftUI.Ellipse` [O, DISENO-FRONTERA §1.4]).
public struct Ellipse: Shape, Equatable, Sendable {
    public init() {}

    public var displayListContent: DisplayListContent {
        .ellipse(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0)
    }

    public func path(in rect: LayoutRect) -> Path {
        Path(ellipseIn: rect)
    }
}

/// A rounded rectangle shape (`SwiftUI.RoundedRectangle` [O, DISENO-FRONTERA §1.4]).
public struct RoundedRectangle: Shape, Equatable, Sendable {
    public var cornerSize: LayoutSize
    /// How the corners are rounded. Continuous corners are drawn as circular ones for now.
    public var style: RoundedCornerStyle

    public init(cornerSize: LayoutSize, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = cornerSize
        self.style = style
    }

    public init(cornerRadius: Double, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = LayoutSize(width: cornerRadius, height: cornerRadius)
        self.style = style
    }

    public var displayListContent: DisplayListContent {
        .roundedRect(cornerRadius: cornerSize.width, colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0)
    }

    public func path(in rect: LayoutRect) -> Path {
        var path = Path()
        let w = rect.size.width
        let h = rect.size.height
        let rx = min(cornerSize.width, w / 2)
        let ry = min(cornerSize.height, h / 2)

        let x = rect.origin.x
        let y = rect.origin.y

        // Each corner is a quarter ellipse drawn as a cubic curve.
        let kx = rx * 0.5522847498, ky = ry * 0.5522847498
        path.move(to: LayoutPoint(x: x + rx, y: y))
        path.addLine(to: LayoutPoint(x: x + w - rx, y: y))
        if rx > 0, ry > 0 {
            path.addCurve(to: LayoutPoint(x: x + w, y: y + ry), control1: LayoutPoint(x: x + w - rx + kx, y: y),
                          control2: LayoutPoint(x: x + w, y: y + ry - ky))
        }
        path.addLine(to: LayoutPoint(x: x + w, y: y + h - ry))
        if rx > 0, ry > 0 {
            path.addCurve(to: LayoutPoint(x: x + w - rx, y: y + h), control1: LayoutPoint(x: x + w, y: y + h - ry + ky),
                          control2: LayoutPoint(x: x + w - rx + kx, y: y + h))
        }
        path.addLine(to: LayoutPoint(x: x + rx, y: y + h))
        if rx > 0, ry > 0 {
            path.addCurve(to: LayoutPoint(x: x, y: y + h - ry), control1: LayoutPoint(x: x + rx - kx, y: y + h),
                          control2: LayoutPoint(x: x, y: y + h - ry + ky))
        }
        path.addLine(to: LayoutPoint(x: x, y: y + ry))
        if rx > 0, ry > 0 {
            path.addCurve(to: LayoutPoint(x: x + rx, y: y), control1: LayoutPoint(x: x, y: y + ry - ky),
                          control2: LayoutPoint(x: x + rx - kx, y: y))
        }
        path.closeSubpath()
        return path
    }
}
