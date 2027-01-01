import Foundation

extension Color {
    /// A color the environment decides on.
    enum Role: UInt8, Hashable, Sendable {
        // The levels of the text of the system, in order.
        case primary, secondary, tertiary, quaternary, quinary
        /// The color of what stands out.
        case accent

        var isLabel: Bool { rawValue <= Role.quinary.rawValue }
    }

    /// A color with other components in the dark appearance.
    init(light: (Double, Double, Double, Double), dark: (Double, Double, Double, Double), role: Role? = nil) {
        self.init(red: light.0, green: light.1, blue: light.2, opacity: light.3)
        self.dark = Components(red: dark.0, green: dark.1, blue: dark.2, opacity: dark.3)
        self.role = role
    }

    /// A color with other components in the dark appearance.
    @_spi(Host) public init(_light light: Color, dark: Color) {
        self = light.inSRGB
        if light != dark {
            let dark = dark.inSRGB
            self.dark = Components(red: dark.red, green: dark.green, blue: dark.blue, opacity: dark.opacity)
        }
    }

    private static func system(_ light: (Double, Double, Double), _ dark: (Double, Double, Double)) -> Color {
        func part(_ c: (Double, Double, Double)) -> (Double, Double, Double, Double) { (c.0 / 255, c.1 / 255, c.2 / 255, 1) }
        return Color(light: part(light), dark: part(dark))
    }

    private static func gray(_ light: Double, _ lightAlpha: Double, _ dark: Double, _ darkAlpha: Double,
                             role: Role? = nil) -> Color {
        Color(light: (light / 255, light / 255, light / 255, lightAlpha / 255),
              dark: (dark / 255, dark / 255, dark / 255, darkAlpha / 255), role: role)
    }

    public static let clear = Color(white: 0, opacity: 0)
    public static let black = Color(white: 0)
    public static let white = Color(white: 1)
    public static let red = system((255, 59, 48), (255, 69, 58))
    public static let orange = system((255, 149, 0), (255, 159, 10))
    public static let yellow = system((255, 204, 0), (255, 214, 10))
    public static let green = system((40, 205, 65), (50, 215, 75))
    public static let mint = system((0, 199, 190), (99, 230, 226))
    public static let teal = system((89, 173, 196), (106, 196, 220))
    public static let cyan = system((85, 190, 240), (90, 200, 245))
    public static let blue = system((0, 122, 255), (10, 132, 255))
    public static let indigo = system((88, 86, 214), (94, 92, 230))
    public static let purple = system((175, 82, 222), (191, 90, 242))
    public static let pink = system((255, 45, 85), (255, 55, 95))
    public static let brown = system((162, 132, 94), (172, 142, 104))
    public static let gray = system((142, 142, 147), (152, 152, 157))
    /// The accent color of the system.
    public static let accentColor = Color(light: (0, 122 / 255.0, 1, 1), dark: (0, 122 / 255.0, 1, 1), role: .accent)
    /// The color of the main text.
    public static let primary = label(.primary)
    /// The color of text that matters less.
    public static let secondary = label(.secondary)

    /// The color of a level of text.
    static func label(_ role: Role) -> Color {
        switch role {
        case .primary, .accent: gray(0, 216, 255, 216, role: .primary)
        case .secondary: gray(0, 127, 255, 140, role: .secondary)
        case .tertiary: gray(0, 66, 255, 63, role: .tertiary)
        case .quaternary: gray(0, 25, 255, 25, role: .quaternary)
        case .quinary: gray(0, 12, 255, 12, role: .quinary)
        }
    }

    // What the semantic styles draw.
    static let link = Color(light: (0, 0.4078, 0.8549, 1), dark: (0.2549, 0.6118, 1, 1))
    static let placeholder = label(.tertiary)
    static let separator = gray(0, 25, 255, 25)
    static let windowBackground = gray(246, 255, 40, 255)
    static let textBackground = gray(255, 255, 30, 255)
    static let selection = gray(220, 255, 70, 255)

    /// The color of the environment, or its components in it.
    @_spi(Host) public func resolved(in environment: EnvironmentValues) -> Color {
        guard dark != nil || role != nil || colorSpace != .sRGB || !opacityLayers.isEmpty else { return self }
        if role == .accent, let accent = environment._systemAccent {
            return accent.opacity(opacity).resolved(in: environment)
        }
        return resolved(isDark: environment.colorScheme == .dark)
    }

    func resolved(isDark: Bool) -> Color {
        if isDark, let dark { return Color(red: dark.red, green: dark.green, blue: dark.blue, opacity: dark.opacity) }
        var color = inSRGB
        (color.dark, color.role, color.unscaledOpacity, color.opacityLayers) = (nil, nil, nil, [])
        return color
    }

    /// The same color with the components of sRGB; the ones of wider colors may be out of 0 to 1.
    var inSRGB: Color {
        func encoded(_ value: Double) -> Double {
            let v = abs(value), result = v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
            return value < 0 ? -result : result
        }
        switch colorSpace {
        case .sRGB: return self
        case .sRGBLinear:
            return Color(red: encoded(red), green: encoded(green), blue: encoded(blue), opacity: opacity)
        case .displayP3:
            let (r, g, b) = (Self.linear(red), Self.linear(green), Self.linear(blue))
            return Color(red: encoded(1.2249401 * r - 0.2249402 * g),
                         green: encoded(-0.0420569 * r + 1.0420571 * g),
                         blue: encoded(-0.0196376 * r - 0.0786361 * g + 1.0982735 * b), opacity: opacity)
        }
    }

    private static func linear(_ value: Double) -> Double {
        let v = abs(value), result = v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        return value < 0 ? -result : result
    }

    // MARK: Mixing

    /// This color mixed with another one: this one alone at 0 and the other one at 1 (`SwiftUI.Color.mix(with:by:in:)`).
    public func mix(with rhs: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace = .perceptual) -> Color {
        let fraction = min(1, max(0, fraction))
        let light = resolved(isDark: false).blended(with: rhs.resolved(isDark: false), by: fraction, in: colorSpace)
        guard dark != nil || rhs.dark != nil else { return light }
        return Color(_light: light, dark: resolved(isDark: true).blended(
            with: rhs.resolved(isDark: true), by: fraction, in: colorSpace))
    }

    /// Two colors of sRGB mixed; the more opaque weighs more.
    func blended(with other: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace) -> Color {
        let alpha = opacity + (other.opacity - opacity) * fraction
        guard alpha > 0 else { return Color(red: red, green: green, blue: blue, opacity: 0) }
        func mix(_ a: Double, _ b: Double) -> Double {
            (a * opacity * (1 - fraction) + b * other.opacity * fraction) / alpha
        }
        if colorSpace == .linear {
            func light(_ a: Double, _ b: Double) -> Double { mix(Self.linear(a), Self.linear(b)) }
            return Color(.sRGBLinear, red: light(red, other.red), green: light(green, other.green), blue: light(blue, other.blue),
                         opacity: alpha).inSRGB
        }
        guard colorSpace == .perceptual else {
            return Color(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue), opacity: alpha)
        }
        let (a, b) = (oklab, other.oklab)
        return Color(oklab: (mix(a.0, b.0), mix(a.1, b.1), mix(a.2, b.2)), opacity: alpha)
    }

    /// Lightness and the two axes of color of OKLab, where equal steps look equal.
    private var oklab: (Double, Double, Double) {
        let (r, g, b) = (Self.linear(red), Self.linear(green), Self.linear(blue))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// The three components by how much the color covers, and the opacity, in the space a gradient blends them in.
    func components(in space: Gradient.ColorSpace) -> SIMD4<Float> {
        let (a, b, c) = space == .perceptual ? oklab : (red, green, blue)
        return SIMD4(Float(a * opacity), Float(b * opacity), Float(c * opacity), Float(opacity))
    }

    init(components: SIMD4<Float>, in space: Gradient.ColorSpace) {
        let opacity = Double(min(max(components.w, 0), 1))
        guard opacity > 0 else { self = Color(red: 0, green: 0, blue: 0, opacity: 0); return }
        let (a, b, c) = (Double(components.x) / opacity, Double(components.y) / opacity, Double(components.z) / opacity)
        self = space == .perceptual ? Color(oklab: (a, b, c), opacity: opacity)
            : Color(red: a, green: b, blue: c, opacity: opacity)
    }

    private init(oklab lab: (Double, Double, Double), opacity: Double) {
        func cube(_ x: Double) -> Double { x * x * x }
        let l = cube(lab.0 + 0.3963377774 * lab.1 + 0.2158037573 * lab.2)
        let m = cube(lab.0 - 0.1055613458 * lab.1 - 0.0638541728 * lab.2)
        let s = cube(lab.0 - 0.0894841775 * lab.1 - 1.2914855480 * lab.2)
        self = Color(.sRGBLinear, red: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                     green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                     blue: -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s, opacity: opacity).inSRGB
    }

    /// Creates a color from its hue, saturation and brightness.
    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        let turn = hue - hue.rounded(.down)
        func part(_ n: Double) -> Double {
            let k = (n + turn * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
        }
        self.init(red: part(5), green: part(3), blue: part(1), opacity: opacity)
    }
}

extension Color: CustomStringConvertible {
    private static let named: [(name: String, color: Color)] = [
        ("clear", .clear), ("black", .black), ("white", .white), ("red", .red), ("orange", .orange), ("yellow", .yellow),
        ("green", .green), ("mint", .mint), ("teal", .teal), ("cyan", .cyan), ("blue", .blue), ("indigo", .indigo),
        ("purple", .purple), ("pink", .pink), ("brown", .brown), ("gray", .gray), ("AccentColorProvider()", .accentColor),
        ("primary", .primary), ("secondary", .secondary),
    ]

    /// The same text as SwiftUI gives, keeping every `.opacity(_:)` wrapper (`[O: AtomicUI/Probes, \`values\`]`).
    public var description: String {
        if !opacityLayers.isEmpty {
            var base = self
            if let unscaled = base.unscaledOpacity {
                base.opacity = unscaled.light
                if base.dark != nil { base.dark?.opacity = unscaled.dark }
            }
            base.unscaledOpacity = nil
            base.opacityLayers = []
            let prefix = opacityLayers.all.reversed().map { "\(Int(($0 * 100).rounded()))% " }.joined()
            return prefix + base.description
        }
        if let name = Self.named.first(where: { $0.color == self })?.name { return name }
        if colorSpace == .displayP3, dark == nil, role == nil {
            return "DisplayP3(red: \(Float(red)), green: \(Float(green)), blue: \(Float(blue)), opacity: \(Float(opacity)))"
        }
        return Resolved(resolved(isDark: false)).description
    }
}

private struct SystemAccentKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    /// The accent color the user has chosen in the system, set by the host.
    @_spi(Host) public var _systemAccent: Color? {
        get { self[SystemAccentKey.self] }
        set { self[SystemAccentKey.self] = newValue }
    }
}

// MARK: - Gradients

extension Gradient {
    /// How the colors between two stops are found (`SwiftUI.Gradient.ColorSpace`).
    public struct ColorSpace: Hashable, Sendable {
        private enum Mix { case device, perceptual, linear }
        private let mix: Mix

        /// Mixes the components.
        public static let device = ColorSpace(mix: .device)
        /// Mixes them so that the steps look even.
        public static let perceptual = ColorSpace(mix: .perceptual)
        /// Mixes the light they stand for.
        static let linear = ColorSpace(mix: .linear)
    }

    /// This gradient with the colors between its stops found in `space`.
    public func colorSpace(_ space: Gradient.ColorSpace) -> AnyGradient {
        AnyGradient(stops: stops, colorSpace: space)
    }

    /// Where the colors between two stops are found: closer to them, where they change the most.
    private static let blends: [Double] = (1..<16).map { (1 - cos(.pi * Double($0) / 16)) / 2 }

    /// The stops in `environment`, with others between them where mixing the components would not give the same colors.
    static func resolved(_ stops: [Stop], in environment: EnvironmentValues, colorSpace: ColorSpace = .perceptual) -> [Stop] {
        var result: [Stop] = []
        result.reserveCapacity(stops.count)
        for stop in stops {
            let next = Stop(color: stop.color.resolved(in: environment), location: stop.location)
            if let last = result.last, last.color.opacity != next.color.opacity {
                // What is transparent has the color of what it goes to.
                if next.color.opacity == 0 {
                    result.append(Stop(color: last.color.opacity(0), location: next.location))
                } else if last.color.opacity == 0 {
                    result.append(Stop(color: next.color.opacity(0), location: last.location))
                }
            }
            if colorSpace != .device, let last = result.last, last.location < next.location,
               !last.color.hasSameHue(as: next.color) {
                for t in blends {
                    result.append(Stop(color: last.color.blended(with: next.color, by: t, in: colorSpace),
                                       location: last.location + (next.location - last.location) * t))
                }
            }
            result.append(next)
        }
        return result
    }
}

private extension Color {
    /// The same color but for its opacity.
    func hasSameHue(as other: Color) -> Bool { red == other.red && green == other.green && blue == other.blue }
}
