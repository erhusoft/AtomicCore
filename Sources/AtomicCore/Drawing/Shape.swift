import AtomicGraphics
import AtomicRender
import AtomicGraph

/// A 2D shape that can be used to draw paths and views (`SwiftUI.Shape` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public protocol Shape: Animatable, View {
    /// Describes this shape as a path within a rectangular frame of reference.
    ///
    /// A shape implements this method or the one that takes a `LayoutRect`; each one calls the other by default.
    func path(in rect: AtomicGraphics.CGRect.PlatformValue) -> Path

    /// Describes this shape as a path within a rectangular frame of reference.
    func path(in rect: LayoutRect) -> Path

    /// Proposes a size for this shape.
    func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize

    /// Produces the structured display list content for this shape.
    var displayListContent: DisplayListContent { get }

    /// Whether the corners of its `displayListContent` are of the continuous style.
    var _hasContinuousCorners: Bool { get }

    /// What the shape is drawn as; most shapes are filled (`SwiftUI.Shape.role`).
    static var role: ShapeRole { get }
}

extension Shape {
    public static var role: ShapeRole { .fill }

    public func path(in rect: AtomicGraphics.CGRect.PlatformValue) -> Path { path(in: LayoutRect(rect)) }

    public func path(in rect: LayoutRect) -> Path { path(in: rect.platformRect) }

    public var _hasContinuousCorners: Bool { false }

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

    /// The largest circle that fits.
    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        let side = switch (proposal.width, proposal.height) {
        case let (width?, height?): min(width, height)
        case let (side?, nil), let (nil, side?): side
        case (nil, nil): 10.0
        }
        return LayoutSize(width: side, height: side)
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
    /// How the corners are rounded.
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

    public var _hasContinuousCorners: Bool { style == .continuous }

    public func path(in rect: LayoutRect) -> Path {
        guard cornerSize.width != cornerSize.height, cornerSize.width > 0, cornerSize.height > 0 else {
            return Path(rounded: rect, corners: .init(all: min(cornerSize.width, cornerSize.height)), style: style)
        }
        // Corners taller than wide, or the other way round, are the same ones stretched.
        let stretch = cornerSize.height / cornerSize.width
        let square = LayoutRect(x: 0, y: 0, width: rect.width, height: rect.height / stretch)
        return Path(rounded: square, corners: .init(all: cornerSize.width), style: style)
            .mapped(by: AtomicGraphics.CGAffineTransform(a: 1, b: 0, c: 0, d: stretch, tx: rect.origin.x, ty: rect.origin.y))
    }
}
