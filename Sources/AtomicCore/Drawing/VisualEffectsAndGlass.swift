import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif

/// A shape style that sets the foreground color or style of views (`SwiftUI.ForegroundStyle`).
public struct ForegroundStyle: ShapeStyle, Sendable {
    public let style: AnyShapeStyle

    public init() {
        self.style = AnyShapeStyle(Color.black)
    }

    public init<S: ShapeStyle>(_ style: S) {
        self.style = AnyShapeStyle(style)
    }

    public static let foreground = ForegroundStyle(Color.black)
}

/// An empty visual effect that performs no visual mutation (`SwiftUI.EmptyVisualEffect`).
public struct EmptyVisualEffect: Equatable, Sendable {
    public init() {}
}

/// A 4x5 or 5x5 color transformation matrix (`SwiftUI.ColorMatrix`).
public struct ColorMatrix: Equatable, Hashable, Sendable {
    public var r0: Double; public var r1: Double; public var r2: Double; public var r3: Double; public var r4: Double
    public var g0: Double; public var g1: Double; public var g2: Double; public var g3: Double; public var g4: Double
    public var b0: Double; public var b1: Double; public var b2: Double; public var b3: Double; public var b4: Double
    public var a0: Double; public var a1: Double; public var a2: Double; public var a3: Double; public var a4: Double

    public init(
        r0: Double = 1, r1: Double = 0, r2: Double = 0, r3: Double = 0, r4: Double = 0,
        g0: Double = 0, g1: Double = 1, g2: Double = 0, g3: Double = 0, g4: Double = 0,
        b0: Double = 0, b1: Double = 0, b2: Double = 1, b3: Double = 0, b4: Double = 0,
        a0: Double = 0, a1: Double = 0, a2: Double = 0, a3: Double = 1, a4: Double = 0
    ) {
        self.r0 = r0; self.r1 = r1; self.r2 = r2; self.r3 = r3; self.r4 = r4
        self.g0 = g0; self.g1 = g1; self.g2 = g2; self.g3 = g3; self.g4 = g4
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.b3 = b3; self.b4 = b4
        self.a0 = a0; self.a1 = a1; self.a2 = a2; self.a3 = a3; self.a4 = a4
    }

    public static let identity = ColorMatrix()
}

/// A transition that blurs and replaces content (`SwiftUI.BlurReplaceTransition`).
public struct BlurReplaceTransition: Equatable, Sendable {
    public var radius: Double

    public init(radius: Double = 10) {
        self.radius = radius
    }
}

/// A material-like glass effect specification (`SwiftUI.Glass`).
public struct Glass: Hashable, Sendable {
    public var tint: Color?
    public var interactive: Bool

    public init(tint: Color? = nil, interactive: Bool = false) {
        self.tint = tint
        self.interactive = interactive
    }

    public static let regular = Glass()
}

/// The default shape used for glass effects (`SwiftUI.DefaultGlassEffectShape`).
public struct DefaultGlassEffectShape: Shape, Sendable {
    public init() {}

    public func path(in rect: LayoutRect) -> Path {
        RoundedRectangle(cornerRadius: 12).path(in: rect)
    }
}

extension EnvironmentValues {
    private struct ForegroundStyleKey: EnvironmentKey {
        static let defaultValue: AnyShapeStyle? = nil
    }

    /// The foreground shape style in this environment.
    public var foregroundStyle: AnyShapeStyle {
        get { explicitForegroundStyle ?? AnyShapeStyle(Color.black) }
        set { self[ForegroundStyleKey.self] = newValue }
    }

    var explicitForegroundStyle: AnyShapeStyle? { self[ForegroundStyleKey.self] }
}

extension View {
    /// Sets a foreground style for this view and its child hierarchy.
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        transformEnvironment(\.foregroundStyle) { $0 = AnyShapeStyle(style).inheriting($0) }
    }

    /// Sets the color of the text in this view and its child hierarchy.
    public func foregroundColor(_ color: Color?) -> some View {
        environment(\.foregroundStyle, AnyShapeStyle(color ?? Color.black))
    }

    /// Sets the font of the text in this view and its child hierarchy.
    public func font(_ font: Font?) -> some View {
        environment(\.font, font)
    }
}
