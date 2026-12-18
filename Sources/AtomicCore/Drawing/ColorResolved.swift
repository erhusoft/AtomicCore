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
        Resolved(red: Float(red), green: Float(green), blue: Float(blue), opacity: Float(opacity))
    }

    /// The color's components in `environment`, with standard dynamic range: colors here do not go past white.
    public func resolveHDR(in environment: EnvironmentValues) -> ResolvedHDR {
        ResolvedHDR(red: Float(red), green: Float(green), blue: Float(blue), opacity: Float(opacity))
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
