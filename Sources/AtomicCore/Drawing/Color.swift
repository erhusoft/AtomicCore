import AtomicGraph

/// A color representation in RGBA (`SwiftUI.Color` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Color: _RemoveGlobalActorIsolation, View, ShapeStyle, Equatable, Hashable, Sendable {
    public typealias Body = Never

    public enum RGBColorSpace: Equatable, Hashable, Sendable {
        case sRGB
        case sRGBLinear
        case displayP3
    }

    /// The components in the light appearance.
    public var red: Double
    public var green: Double
    public var blue: Double
    public var opacity: Double

    /// Returns a new Color with modified opacity, preserving each `.opacity(_:)` layer
    /// so descriptions and equality match SwiftUI (`[O: AtomicUI/Probes, \`values\`]`).
    public func opacity(_ opacity: Double) -> Color {
        var color = self
        if color.unscaledOpacity == nil {
            color.unscaledOpacity = UnscaledOpacity(light: color.opacity, dark: color.dark?.opacity ?? color.opacity)
        }
        color.opacity *= opacity
        color.dark?.opacity *= opacity
        color.opacityLayers.append(opacity)
        return color
    }
    public var colorSpace: RGBColorSpace

    /// The components in the dark appearance, when they are others.
    var dark: Components?
    /// What the color stands for, when the environment has a say in it.
    var role: Role?
    /// Original light/dark opacity before any `.opacity(_:)` modifier was applied.
    var unscaledOpacity: UnscaledOpacity?
    /// Opacity factors applied through `.opacity(_:)`, from innermost to outermost.
    var opacityLayers = OpacityLayers()

    /// Whether it is another color in the dark appearance, or one the environment has a say in.
    @_spi(Host) public var _changesWithAppearance: Bool { dark != nil || role != nil }

    struct Components: Hashable, Sendable {
        var red: Double, green: Double, blue: Double, opacity: Double
    }

    struct UnscaledOpacity: Hashable, Sendable {
        var light: Double, dark: Double
    }

    /// The factors of `.opacity(_:)`, in the order they were applied. The first two are kept in place: a color made
    /// fainter once or twice, as most are, is copied without anything to allocate or to release.
    struct OpacityLayers: Hashable, Sendable, ExpressibleByArrayLiteral {
        private var first: Double?
        private var second: Double?
        private var more: [Double] = []

        init() {}

        init(arrayLiteral elements: Double...) {
            for element in elements { append(element) }
        }

        var isEmpty: Bool { first == nil }

        mutating func append(_ factor: Double) {
            if first == nil { first = factor } else if second == nil { second = factor } else { more.append(factor) }
        }

        /// All of them, from the first applied.
        var all: [Double] { [first, second].compactMap { $0 } + more }
    }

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
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let value = color.value.resolved(in: environment.value)
            let identity = displayIdentity(color.id)
            return LayoutEngineBox(
                measure: { proposal in LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10) },
                draw: { frame in [colorItem(value, frame: frame, identity: identity)] })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Color>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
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
