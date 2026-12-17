import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif

/// A hierarchical shape style with varying levels of emphasis (`SwiftUI.HierarchicalShapeStyle`).
public struct HierarchicalShapeStyle: ShapeStyle, Sendable {
    public enum Level: Hashable, Sendable {
        case primary
        case secondary
        case tertiary
        case quaternary
        case quinary
    }

    public let level: Level

    public init(level: Level) {
        self.level = level
    }

    public static let primary = HierarchicalShapeStyle(level: .primary)
    public static let secondary = HierarchicalShapeStyle(level: .secondary)
    public static let tertiary = HierarchicalShapeStyle(level: .tertiary)
    public static let quaternary = HierarchicalShapeStyle(level: .quaternary)
    public static let quinary = HierarchicalShapeStyle(level: .quinary)
}

extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
    public static var quinary: HierarchicalShapeStyle { .quinary }
}

/// A schedule that updates once every minute at the start of the minute (`SwiftUI.EveryMinuteTimelineSchedule`).
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable {
    public init() {}

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> [Date] {
        var result: [Date] = []
        let cal = Calendar.current
        var current = startDate
        for _ in 0..<5 {
            if let next = cal.date(byAdding: .minute, value: 1, to: current) {
                result.append(next)
                current = next
            }
        }
        return result
    }
}

/// A schedule that updates at explicitly specified points in time (`SwiftUI.ExplicitTimelineSchedule`).
public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule, Sendable where Entries.Element == Date, Entries: Sendable {
    public let entries: Entries

    public init(_ entries: Entries) {
        self.entries = entries
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> [Date] {
        entries.filter { $0 >= startDate }
    }
}

/// An immediate-mode drawing context for 2D graphics (`SwiftUI.GraphicsContext`).
///
/// Every call records a display item in the context's coordinates. `Canvas` turns
/// the recorded items into its display list after the renderer returns.
public struct GraphicsContext: @unchecked Sendable {
    /// How a path or text is painted.
    public struct Shading: @unchecked Sendable {
        let color: Color?

        /// Paints with a solid color.
        public static func color(_ color: Color) -> Shading { Shading(color: color) }

        /// Paints with a shape style; only plain colors are drawn today.
        public static func style<S: ShapeStyle>(_ style: S) -> Shading {
            Shading(color: AnyShapeStyle(style).color)
        }

        /// The foreground style of the environment.
        public static var foreground: Shading { Shading(color: nil) }
    }

    public var opacity: Double = 1.0
    public var blendMode: BlendMode = .normal
    public var environment: EnvironmentValues

    /// The affine transform applied to later drawing: x' = a·x + c·y + tx, y' = b·x + d·y + ty.
    private var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0
    /// Items recorded so far, in the canvas's own coordinates.
    private(set) var recorded: [DisplayListItem] = []

    public init(environment: EnvironmentValues = EnvironmentValues()) {
        self.environment = environment
    }

    // MARK: Transform

    /// Moves the origin of later drawing.
    public mutating func translateBy(x: Double, y: Double) {
        tx += a * x + c * y
        ty += b * x + d * y
    }

    /// Scales later drawing.
    public mutating func scaleBy(x: Double, y: Double) {
        a *= x; b *= x
        c *= y; d *= y
    }

    /// Rotates later drawing about the origin.
    public mutating func rotate(by angle: Angle) {
        let cosine = Foundation.cos(angle.radians), sine = Foundation.sin(angle.radians)
        (a, b, c, d) = (a * cosine + c * sine, b * cosine + d * sine, c * cosine - a * sine, d * cosine - b * sine)
    }

    private func apply(_ p: LayoutPoint) -> LayoutPoint {
        LayoutPoint(x: a * p.x + c * p.y + tx, y: b * p.x + d * p.y + ty)
    }

    private func transformed(_ path: Path) -> Path {
        Path(path.elements.map { element in
            switch element {
            case let .move(to: p): .move(to: apply(p))
            case let .line(to: p): .line(to: apply(p))
            case let .quadCurve(to: p, control: c1): .quadCurve(to: apply(p), control: apply(c1))
            case let .curve(to: p, control1: c1, control2: c2):
                .curve(to: apply(p), control1: apply(c1), control2: apply(c2))
            case .closeSubpath: .closeSubpath
            }
        })
    }

    private func paint(_ shading: Shading) -> (Double, Double, Double, Double) {
        let color = shading.color ?? environment.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
        return (color.red, color.green, color.blue, color.opacity * opacity)
    }

    // MARK: Paths

    /// Fills a path.
    public mutating func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        record(path, shading, isStroke: false, lineWidth: 1)
    }

    /// Strokes a path with a stroke style.
    public mutating func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        record(path, shading, isStroke: true, lineWidth: style.lineWidth)
    }

    /// Strokes a path with a line width.
    public mutating func stroke(_ path: Path, with shading: Shading, lineWidth: Double = 1) {
        record(path, shading, isStroke: true, lineWidth: lineWidth)
    }

    public mutating func fill(_ path: Path, with style: AnyShapeStyle, fillStyle: FillStyle = FillStyle()) {
        fill(path, with: Shading(color: style.color), style: fillStyle)
    }

    public mutating func stroke(_ path: Path, with style: AnyShapeStyle, style strokeStyle: StrokeStyle = StrokeStyle()) {
        stroke(path, with: Shading(color: style.color), style: strokeStyle)
    }

    public mutating func stroke(_ path: Path, with style: AnyShapeStyle, lineWidth: Double = 1) {
        stroke(path, with: Shading(color: style.color), lineWidth: lineWidth)
    }

    private mutating func record(_ path: Path, _ shading: Shading, isStroke: Bool, lineWidth: Double) {
        guard !path.elements.isEmpty else { return }
        let placed = transformed(path)
        let bounds = placed.boundingRect
        let (r, g, bl, al) = paint(shading)
        recorded.append(DisplayListItem(
            frame: bounds.origin, size: bounds.size, version: DisplayVersion(value: 1),
            identity: 0, payload: 5,
            content: .path(description: "Canvas path", colorRed: r, colorGreen: g, colorBlue: bl, colorAlpha: al,
                           isStroke: isStroke, lineWidth: lineWidth * Swift.max(Swift.abs(a), Swift.abs(d)),
                           elements: placed.elements)))
    }

    // MARK: Text

    /// Draws text so that its `anchor` point sits on `point`.
    public mutating func draw(_ text: Text, at point: LayoutPoint, anchor: UnitPoint = .center) {
        let resolved = text.inheriting(font: environment.font, color: environment.foregroundStyle.color)
        let size = resolved.sizeThatFits(proposal: ProposedLayoutSize(width: nil, height: nil),
                                         measurer: environment.textMeasurer)
        let at = apply(point)
        record(resolved, in: LayoutRect(x: at.x - size.width * anchor.x, y: at.y - size.height * anchor.y,
                                         width: size.width, height: size.height))
    }

    /// Draws text inside a rectangle, starting at its top leading corner.
    public mutating func draw(_ text: Text, in rect: LayoutRect) {
        let resolved = text.inheriting(font: environment.font, color: environment.foregroundStyle.color)
        let origin = apply(rect.origin)
        let size = resolved.sizeThatFits(proposal: ProposedLayoutSize(width: rect.width, height: nil),
                                         measurer: environment.textMeasurer)
        record(resolved, in: LayoutRect(x: origin.x, y: origin.y, width: size.width, height: size.height))
    }

    private mutating func record(_ text: Text, in rect: LayoutRect) {
        let font = Font.resolve(text.resolvedFont)
        let color = text.resolvedColor ?? Color(red: 0, green: 0, blue: 0)
        recorded.append(DisplayListItem(
            frame: rect.origin, size: rect.size, version: DisplayVersion(value: 1),
            identity: 0, payload: 1,
            content: .text(string: text.rawString, fontName: font.name, fontSize: font.size,
                           isBold: text.isBold || font.isBold, isItalic: text.isItalic,
                           colorRed: color.red, colorGreen: color.green, colorBlue: color.blue,
                           colorAlpha: color.opacity * opacity)))
    }
}

/// A view that provides an immediate-mode 2D drawing canvas (`SwiftUI.Canvas`).
///
/// The canvas takes all the space it is offered (10×10 when a side is unspecified)
/// and runs its renderer each time it is drawn. Symbols are not drawn yet.
public struct Canvas<Symbols: View>: View {
    public typealias Body = Never

    private let renderer: @Sendable (inout GraphicsContext, LayoutSize) -> Void
    private let symbols: Symbols

    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, LayoutSize) -> Void,
        @ViewBuilder symbols: () -> Symbols
    ) {
        self.renderer = renderer
        self.symbols = symbols()
    }

    public var body: Never {
        fatalError("Canvas.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let canvas = source.value
            let values = environment.value
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in
                    LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
                },
                draw: { frame in
                    var context = GraphicsContext(environment: values)
                    canvas.renderer(&context, frame.size)
                    return context.recorded.map { item in
                        var item = item
                        item.frame = LayoutPoint(x: item.frame.x + frame.origin.x, y: item.frame.y + frame.origin.y)
                        item.identity = identity
                        return item
                    }
                })
        }
    }
}
extension Canvas where Symbols == EmptyView {
    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, LayoutSize) -> Void
    ) {
        self.init(
            opaque: opaque,
            colorMode: colorMode,
            rendersAsynchronously: rendersAsynchronously,
            renderer: renderer,
            symbols: { EmptyView() }
        )
    }
}
