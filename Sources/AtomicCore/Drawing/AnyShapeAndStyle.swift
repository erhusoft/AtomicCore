import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

/// A type-erased shape value (`SwiftUI.AnyShape`).
public struct AnyShape: Shape, @unchecked Sendable {
    private let _path: (LayoutRect) -> Path
    private let _sizeThatFits: (ProposedLayoutSize) -> LayoutSize

    public init<S: Shape>(_ shape: S) {
        self._path = { rect in shape.path(in: rect) }
        self._sizeThatFits = { proposal in shape.sizeThatFits(proposal) }
    }

    public func path(in rect: LayoutRect) -> Path {
        _path(rect)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        _sizeThatFits(proposal)
    }
}

/// A type-erased shape style (`SwiftUI.AnyShapeStyle`).
public struct AnyShapeStyle: ShapeStyle, @unchecked Sendable {
    private let _asColor: @Sendable () -> Color?

    public init<S: ShapeStyle>(_ style: S) {
        if let color = style as? Color {
            self._asColor = { color }
        } else {
            self._asColor = { nil }
        }
    }

    /// The color of the style, when it is a plain color.
    var color: Color? {
        _asColor()
    }

    public func _apply(to shape: inout any Shape) {
        // Type-erased style application
    }
}

/// A type-erased gradient (`SwiftUI.AnyGradient`).
public struct AnyGradient: ShapeStyle, Sendable {
    public let stops: [Gradient.Stop]

    public init(gradient: Gradient) {
        self.stops = gradient.stops
    }

    public init(stops: [Gradient.Stop]) {
        self.stops = stops
    }

    public init(colors: [Color]) {
        self.stops = colors.enumerated().map { index, color in
            let location = colors.count > 1 ? Double(index) / Double(colors.count - 1) : 0.0
            return Gradient.Stop(color: color, location: location)
        }
    }
}

extension ShapeStyle where Self == AnyShapeStyle {
    /// Wraps a shape style in an `AnyShapeStyle`.
    public static func style<S: ShapeStyle>(_ style: S) -> AnyShapeStyle {
        AnyShapeStyle(style)
    }
}

extension Color {
    /// Returns a gradient representation of this color.
    public var gradient: AnyGradient {
        var faded = self
        faded.opacity = self.opacity * 0.8
        return AnyGradient(colors: [faded, self])
    }
}
