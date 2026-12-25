import Foundation

extension Color {
    /// A color as concrete sRGB components (`SwiftUI.Color.Resolved`).
    public struct Resolved: Hashable, Sendable, ShapeStyle {
        /// The red component in linear light.
        public var linearRed: Float
        /// The green component in linear light.
        public var linearGreen: Float
        /// The blue component in linear light.
        public var linearBlue: Float
        public var opacity: Float

        public init(red: Float, green: Float, blue: Float, opacity: Float = 1) {
            linearRed = Self.linear(red)
            linearGreen = Self.linear(green)
            linearBlue = Self.linear(blue)
            self.opacity = opacity
        }

        init(linearRed: Float, linearGreen: Float, linearBlue: Float, opacity: Float) {
            self.linearRed = linearRed
            self.linearGreen = linearGreen
            self.linearBlue = linearBlue
            self.opacity = opacity
        }

        public var red: Float {
            get { Self.encoded(linearRed) }
            set { linearRed = Self.linear(newValue) }
        }
        public var green: Float {
            get { Self.encoded(linearGreen) }
            set { linearGreen = Self.linear(newValue) }
        }
        public var blue: Float {
            get { Self.encoded(linearBlue) }
            set { linearBlue = Self.linear(newValue) }
        }

        static func linear(_ value: Float) -> Float {
            let v = abs(value)
            let result = v == 1 ? 1 : v <= 0.04045 ? v / 12.92 : pow(v * (1 / 1.055) + 0.055 / 1.055, 2.4)
            return value < 0 ? -result : result
        }

        static func encoded(_ value: Float) -> Float {
            let v = abs(value)
            let result = v == 1 ? 1 : v < 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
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

/// Kept as the list of its red, green, blue and opacity, as SwiftUI does [O: small program].
extension Color.Resolved: Codable {
    public func encode(to encoder: any Encoder) throws {
        var list = encoder.unkeyedContainer()
        for value in [red, green, blue, opacity] { try list.encode(value) }
    }

    public init(from decoder: any Decoder) throws {
        var list = try decoder.unkeyedContainer()
        self.init(red: try list.decode(Float.self), green: try list.decode(Float.self),
                  blue: try list.decode(Float.self), opacity: try list.decode(Float.self))
    }
}

extension Color.Resolved: Animatable, CustomStringConvertible {
    /// How much each of the three kinds of cone of the eye answers, so that what is between two colors looks right. They
    /// are weighed as the angles are.
    public typealias AnimatableData = AnimatablePair<Float, AnimatablePair<Float, AnimatablePair<Float, Float>>>

    /// Creates a color from components of `colorSpace`.
    public init(colorSpace: Color.RGBColorSpace = .sRGB, red: Float, green: Float, blue: Float, opacity: Float = 1) {
        switch colorSpace {
        case .sRGB:
            self.init(red: red, green: green, blue: blue, opacity: opacity)
        case .sRGBLinear:
            self.init(linearRed: red, linearGreen: green, linearBlue: blue, opacity: opacity)
        case .displayP3:
            // The same figures as SwiftUI has, which are rounded.
            let (r, g, b) = (Self.linear(red), Self.linear(green), Self.linear(blue))
            self.init(linearRed: 1.2249 * r - 0.2247 * g, linearGreen: -0.042 * r + 1.0419 * g,
                      linearBlue: -0.0197 * r - 0.0786 * g + 1.0979 * b, opacity: opacity)
        }
    }

    public var animatableData: AnimatableData {
        get {
            let (r, g, b) = (linearRed, linearGreen, linearBlue)
            let scale = opacity * 128
            let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) * scale
            let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) * scale
            let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) * scale
            return AnimatablePair(l, AnimatablePair(m, AnimatablePair(s, scale)))
        }
        set {
            let scale = newValue.second.second.second
            opacity = scale / 128
            func cube(_ x: Float) -> Float { scale == 0 ? 0 : (x / scale) * (x / scale) * (x / scale) }
            let (l, m, s) = (cube(newValue.first), cube(newValue.second.first), cube(newValue.second.second.first))
            linearRed = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
            linearGreen = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
            linearBlue = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        }
    }

    /// The components in hexadecimal, as SwiftUI writes them.
    public var description: String {
        func byte(_ value: Float) -> Int32 { Int32(value * 255 + 0.5) }
        return String(format: "#%02X%02X%02X%02X", byte(red), byte(green), byte(blue), byte(opacity))
    }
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
