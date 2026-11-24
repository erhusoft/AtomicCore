import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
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
public struct GraphicsContext: @unchecked Sendable {
    public var opacity: Double = 1.0
    public var blendMode: BlendMode = .normal
    public var environment: EnvironmentValues

    public init(environment: EnvironmentValues = EnvironmentValues()) {
        self.environment = environment
    }

    public mutating func fill(_ path: Path, with style: AnyShapeStyle, fillStyle: FillStyle = FillStyle()) {
        // Immediate mode path drawing
    }

    public mutating func stroke(_ path: Path, with style: AnyShapeStyle, style strokeStyle: StrokeStyle = StrokeStyle()) {
        // Immediate mode stroke drawing
    }

    public mutating func stroke(_ path: Path, with style: AnyShapeStyle, lineWidth: Double = 1) {
        stroke(path, with: style, style: StrokeStyle(lineWidth: lineWidth))
    }

    public mutating func draw(_ text: Text, at point: LayoutPoint, anchor: UnitPoint = .center) {
        // Immediate mode text drawing
    }
}

/// A view that provides an immediate-mode 2D drawing canvas (`SwiftUI.Canvas`).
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
        _ViewOutputs()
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
