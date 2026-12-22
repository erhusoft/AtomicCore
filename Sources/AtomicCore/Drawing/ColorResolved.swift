import Foundation

extension Color {
    /// A color as concrete sRGB components (`SwiftUI.Color.Resolved`).
    public struct Resolved: Hashable, Sendable, ShapeStyle {
        public var red: Float
        public var green: Float
        public var blue: Float
        public var opacity: Float

        public init(red: Float, green: Float, blue: Float, opacity: Float = 1) {
            self.red = red
            self.green = green
            self.blue = blue
            self.opacity = opacity
        }

        /// The red component in linear light.
        public var linearRed: Float { Self.linear(red) }
        /// The green component in linear light.
        public var linearGreen: Float { Self.linear(green) }
        /// The blue component in linear light.
        public var linearBlue: Float { Self.linear(blue) }

        static func linear(_ value: Float) -> Float {
            let v = abs(value)
            let result = v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            return value < 0 ? -result : result
        }
    }

    /// A resolved color that may be brighter than standard white (`SwiftUI.Color.ResolvedHDR`).
    public struct ResolvedHDR: Hashable, Sendable {
        public var red: Float
        public var green: Float
        public var blue: Float
        public var opacity: Float
        /// How many times brighter than standard white the color may get; 1 for standard dynamic range.
        public var headroom: Float

        public init(red: Float, green: Float, blue: Float, opacity: Float = 1, headroom: Float = 1) {
            self.red = red
            self.green = green
            self.blue = blue
            self.opacity = opacity
            self.headroom = headroom
        }

        /// The color clamped to standard dynamic range.
        public var resolved: Resolved {
            Resolved(red: min(red, 1), green: min(green, 1), blue: min(blue, 1), opacity: opacity)
        }
    }

    /// The color's components in `environment`.
    public func resolve(in environment: EnvironmentValues) -> Resolved {
        let color = resolved(in: environment)
        return Resolved(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.opacity))
    }

    /// The color's components in `environment`, with standard dynamic range: colors here do not go past white.
    public func resolveHDR(in environment: EnvironmentValues) -> ResolvedHDR {
        let color = resolved(in: environment)
        return ResolvedHDR(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.opacity))
    }

    /// A color with the components of `resolved`.
    public init(_ resolved: Resolved) {
        self.init(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue),
                  opacity: Double(resolved.opacity))
    }

    /// A color with the components of `resolved`, clamped to standard dynamic range.
    public init(_ resolved: ResolvedHDR) {
        self.init(resolved.resolved)
    }
}

extension Color.Resolved: Animatable, CustomStringConvertible {
    /// Linear light, so that what is between two colors looks right.
    public typealias AnimatableData = AnimatablePair<Float, AnimatablePair<Float, AnimatablePair<Float, Float>>>

    /// Creates a color from components of `colorSpace`.
    public init(colorSpace: Color.RGBColorSpace = .sRGB, red: Float, green: Float, blue: Float, opacity: Float = 1) {
        let color = Color(colorSpace, red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(opacity)).inSRGB
        self.init(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: opacity)
    }

    public var animatableData: AnimatableData {
        get { AnimatablePair(red, AnimatablePair(green, AnimatablePair(blue, opacity))) }
        set {
            (red, green) = (newValue.first, newValue.second.first)
            (blue, opacity) = (newValue.second.second.first, newValue.second.second.second)
        }
    }

    public var description: String { Color(self).description }
}

#if canImport(CoreGraphics)
import CoreGraphics

extension Color {
    /// The color of Core Graphics (`SwiftUI.Color.init(cgColor:)`).
    public init(cgColor: CoreGraphics.CGColor) {
        guard let space = CGColorSpace(name: CGColorSpace.extendedSRGB),
              let color = cgColor.converted(to: space, intent: .defaultIntent, options: nil),
              let parts = color.components, parts.count >= 3
        else {
            self = .clear
            return
        }
        self.init(red: Double(parts[0]), green: Double(parts[1]), blue: Double(parts[2]), opacity: Double(color.alpha))
    }

    /// The color for Core Graphics, when it does not depend on the environment.
    public var cgColor: CoreGraphics.CGColor? {
        dark == nil && role == nil ? Resolved(self).cgColor : nil
    }
}

extension Color.Resolved {
    init(_ color: Color) {
        let color = color.inSRGB
        self.init(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.opacity))
    }

    /// The color for Core Graphics.
    public var cgColor: CoreGraphics.CGColor {
        CoreGraphics.CGColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(opacity))
    }
}
#endif
