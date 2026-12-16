import AtomicGraph

/// A color representation in RGBA (`SwiftUI.Color` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Color: View, ShapeStyle, Equatable, Hashable, Sendable {
    public typealias Body = Never

    public enum RGBColorSpace: Equatable, Hashable, Sendable {
        case sRGB
        case sRGBLinear
        case displayP3
    }

    public var red: Double
    public var green: Double
    public var blue: Double
    public var opacity: Double

    /// Returns a new Color with modified opacity.
    public func opacity(_ opacity: Double) -> Color {
        Color(red: red, green: green, blue: blue, opacity: self.opacity * opacity)
    }
    public var colorSpace: RGBColorSpace

    public init(
        _ colorSpace: RGBColorSpace = .sRGB,
        red: Double,
        green: Double,
        blue: Double,
        opacity: Double = 1.0
    ) {
        self.colorSpace = colorSpace
        self.red = red
        self.green = green
        self.blue = blue
        self.opacity = opacity
    }

    public init(
        _ colorSpace: RGBColorSpace = .sRGB,
        white: Double,
        opacity: Double = 1.0
    ) {
        self.init(colorSpace, red: white, green: white, blue: white, opacity: opacity)
    }

    public var body: Never {
        fatalError("Color.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Color>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let color = view.value
        return makeNodeOutputs(in: inputs.owner) {
            let value = color.value
            let identity = UInt32(truncatingIfNeeded: color.id.rawValue)
            return LayoutEngineBox(
                measure: { proposal in LayoutSize(width: proposal.width ?? 0, height: proposal.height ?? 0) },
                draw: { frame in [colorItem(value, frame: frame, identity: identity)] })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Color>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }

    // Standard palette colors
    public static let clear = Color(white: 0, opacity: 0)
    public static let black = Color(white: 0)
    public static let white = Color(white: 1)
    public static let red = Color(red: 1, green: 0.231, blue: 0.188)
    public static let green = Color(red: 0.204, green: 0.780, blue: 0.349)
    public static let blue = Color(red: 0, green: 0.478, blue: 1)
    public static let yellow = Color(red: 1, green: 0.8, blue: 0)
    public static let orange = Color(red: 1, green: 0.584, blue: 0)
    public static let purple = Color(red: 0.686, green: 0.322, blue: 0.871)
    public static let pink = Color(red: 1, green: 0.176, blue: 0.333)
    public static let gray = Color(white: 0.6)
    public static let accentColor = Color(red: 0, green: 0.478, blue: 1)
}

private func colorItem(_ color: Color, frame: LayoutRect, identity: UInt32) -> DisplayListItem {
    DisplayListItem(
        frame: frame.origin,
        size: frame.size,
        version: DisplayVersion(value: 1),
        identity: identity,
        payload: 2,
        content: .fillRect(
            colorRed: color.red,
            colorGreen: color.green,
            colorBlue: color.blue,
            colorAlpha: color.opacity
        )
    )
}
