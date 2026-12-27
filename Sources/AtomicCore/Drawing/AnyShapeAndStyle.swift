import AtomicRender
import Foundation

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
public struct AnyShapeStyle: ShapeStyle, Equatable, Sendable {
    /// A style the environment gives.
    enum Semantic: Equatable, Sendable {
        case foreground, tint, background
        case material(Material)
        /// A style of the app, which says what it is in each environment.
        case custom(CustomShapeStyle)
    }

    var color: Color?
    @Boxed var gradient: DisplayListContent?
    /// How the colors between the stops of the gradient are found.
    var gradientSpace: Gradient.ColorSpace = .perceptual
    var emphasis: HierarchicalShapeStyle.Level?
    @Boxed var semantic: Semantic?
    /// What multiplies the opacity of the style.
    var alpha = 1.0
    /// The styles of the secondary and the next levels, when they are not this one made fainter.
    var variants: [AnyShapeStyle] = []
    /// The radii of an elliptical gradient as fractions of the sides of what it fills.
    var radiusFractions: (start: Double, end: Double)?
    /// The shadows drawn under what the style fills, or inside of it.
    var shadows: [ShadowStyle] = []
    /// The function of the app that colors what the style fills. Once it is resolved, it is the gradient.
    @Boxed var shader: Shader?
    /// The image an image paint tiles over what the style fills.
    @Boxed var imagePaint: ImagePaint?
    /// The mesh drawn over what the style fills.
    @Boxed var mesh: MeshGradient?

    public static func == (lhs: AnyShapeStyle, rhs: AnyShapeStyle) -> Bool {
        lhs.color == rhs.color && lhs.gradient == rhs.gradient && lhs.emphasis == rhs.emphasis
            && lhs.gradientSpace == rhs.gradientSpace && lhs.semantic == rhs.semantic && lhs.alpha == rhs.alpha
            && lhs.variants == rhs.variants
            && lhs.radiusFractions?.start == rhs.radiusFractions?.start
            && lhs.radiusFractions?.end == rhs.radiusFractions?.end && lhs.shadows == rhs.shadows && lhs.shader == rhs.shader
            && lhs.imagePaint == rhs.imagePaint && lhs.mesh == rhs.mesh
    }

    public init<S: ShapeStyle>(_ style: S) {
        switch style {
        case let erased as AnyShapeStyle: self = erased
        case let color as Color: self.color = color
        case let level as HierarchicalShapeStyle: emphasis = level.level
        case let foreground as ForegroundStyle:
            if let style = foreground.style { self = style } else { semantic = .foreground }
        case is TintShapeStyle: semantic = .tint
        case is BackgroundStyle:
            semantic = .background
            func gray(_ light: Double, _ dark: Double) -> AnyShapeStyle {
                AnyShapeStyle(Color(light: (light / 255, light / 255, light / 255, 1), dark: (dark / 255, dark / 255, dark / 255, 1)))
            }
            variants = [gray(248, 36), gray(255, 42), gray(248, 48)]
        case let material as Material: semantic = .material(material)
        case let resolved as Color.Resolved: color = Color(resolved)
        case let paint as ImagePaint: imagePaint = paint
        case let mesh as MeshGradient: self.mesh = mesh
        case let shader as Shader: self.shader = shader
        case let elliptical as EllipticalGradient:
            self = AnyShapeStyle(RadialGradient(gradient: elliptical.gradient, center: elliptical.center, startRadius: 0, endRadius: 1))
            radiusFractions = (elliptical.startRadiusFraction, elliptical.endRadiusFraction)
        case let linear as LinearGradient:
            gradient = .linearGradient(startX: linear.startPoint.x, startY: linear.startPoint.y,
                endX: linear.endPoint.x, endY: linear.endPoint.y, stopCount: linear.gradient.stops.count,
                stops: linear.gradient.stops)
            gradientSpace = linear.gradient.space
        case let radial as RadialGradient:
            gradient = .radialGradient(centerX: radial.center.x, centerY: radial.center.y, startRadius: radial.startRadius,
                endRadius: radial.endRadius, stops: radial.gradient.stops)
            gradientSpace = radial.gradient.space
        case let angular as AngularGradient:
            gradient = angular.displayListContent
            gradientSpace = angular.gradient.space
        case let any as AnyGradient:
            gradient = .linearGradient(startX: 0.5, startY: 0, endX: 0.5, endY: 1,
                                       stopCount: any.stops.count, stops: any.stops)
            gradientSpace = any.colorSpace
        case let composed as any _ErasableShapeStyle: self = composed._erased
        default:
            if S.Resolved.self != Never.self { semantic = .custom(CustomShapeStyle(style)) }
        }
    }

    /// This style, or what its level is of `base`.
    func inheriting(_ base: AnyShapeStyle) -> AnyShapeStyle {
        guard let emphasis else { return self }
        var style = base.level(emphasis.index)
        style.alpha *= alpha
        if !shadows.isEmpty { style.shadows = shadows }
        return style
    }

    /// `base` when this is the foreground style, which cannot stand for itself.
    func withoutForeground(_ base: AnyShapeStyle) -> AnyShapeStyle {
        guard semantic == .foreground else { return self }
        var style = base
        style.alpha *= alpha
        return style
    }

    /// The style of a level under this one: 0 is the style itself, 1 the secondary one and so on.
    func level(_ index: Int) -> AnyShapeStyle {
        if index > 0, !variants.isEmpty { return variants[min(index, variants.count) - 1] }
        if let color, let role = color.role, role.isLabel, let level = Color.Role(rawValue: UInt8(min(index, 4))) {
            // The levels of the system's text have colors of their own.
            guard index > 0 else { return self }
            var label = AnyShapeStyle(Color.label(level))
            label.alpha = alpha * color.opacity / Color.label(role).opacity
            return label
        }
        if semantic == .foreground, index > 0 {
            var style = AnyShapeStyle(HierarchicalShapeStyle.primary)
            style.emphasis = HierarchicalShapeStyle.Level(index: index)
            style.alpha = alpha
            return style
        }
        if emphasis != nil, index > 0 {
            var style = self
            style.emphasis = HierarchicalShapeStyle.Level(index: index)
            return style
        }
        var style = self
        let factor = [1, 0.5, 0.25, 0.18, 0.18][min(index, 4)]
        if let color = style.color { style.color = color.opacity(factor) } else { style.alpha *= factor }
        return style
    }

    /// The style with the colors `environment` gives it: no semantic style, level nor color of the system is left.
    func resolved(in environment: EnvironmentValues) -> AnyShapeStyle {
        var style = self
        if emphasis != nil { style = inheriting(environment._foregroundStyle) }
        if let semantic = style.semantic {
            let alpha = style.alpha, shadows = style.shadows
            switch semantic {
            case .foreground: style = environment._foregroundStyle
            case .tint: style = environment._tintStyle ?? AnyShapeStyle(Color.accentColor)
            case .background: style = environment.backgroundStyle ?? AnyShapeStyle(Color.textBackground)
            case .material(let material): style = AnyShapeStyle(material.color(in: environment))
            case .custom(let custom): style = custom.resolve(environment)
            }
            // A style that is again one of the environment, such as a background with the tint.
            if style.semantic == semantic { style = AnyShapeStyle(semantic == .background ? Color.textBackground : .primary) }
            style = style.resolved(in: environment)
            style.alpha *= alpha
            if !shadows.isEmpty { style.shadows = shadows }
        }
        if let color = style.color {
            var resolved = color.resolved(in: environment)
            if style.alpha != 1 { resolved.opacity *= style.alpha }
            style.color = resolved
        }
        if let gradient = style.gradient {
            style.gradient = gradient.mappingStops {
                Gradient.resolved($0, in: environment, colorSpace: style.gradientSpace).map {
                    var color = $0.color
                    if style.alpha != 1 { color.opacity *= style.alpha }
                    return Gradient.Stop(color: color, location: $0.location)
                }
            }
            // The stops between the ones given are already there.
            style.gradientSpace = .device
        }
        if let shader = style.shader {
            var paint = shader.rendered(in: environment)
            paint.opacity = style.alpha
            style.gradient = .shaderPaint(paint, isPlaced: false)
            style.shader = nil
        }
        if style.color != nil || style.gradient != nil { style.alpha = 1 }
        for index in style.shadows.indices { style.shadows[index].color = style.shadows[index].color.resolved(in: environment) }
        return style
    }

    /// Whether `resolved(in:)` would change nothing.
    var isResolved: Bool {
        semantic == nil && emphasis == nil && gradient == nil && alpha == 1 && shadows.isEmpty && shader == nil
            && (color.map { $0.dark == nil && $0.role == nil && $0.colorSpace == .sRGB && $0.opacityLayers.isEmpty } ?? true)
    }

    public func _apply(to shape: inout any Shape) {}
}

/// A style of the app kept in an `AnyShapeStyle`.
struct CustomShapeStyle: Equatable, Sendable {
    private let style: any ShapeStyle
    let resolve: @Sendable (EnvironmentValues) -> AnyShapeStyle

    init<S: ShapeStyle>(_ style: S) {
        self.style = style
        resolve = { AnyShapeStyle(style.resolve(in: $0)) }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        func equal<E: Equatable>(_ value: E, _ other: Any) -> Bool { (other as? E) == value }
        guard let value = lhs.style as? any Equatable else { return false }
        return equal(value, rhs.style)
    }
}

extension HierarchicalShapeStyle.Level {
    init(index: Int) {
        self = [.primary, .secondary, .tertiary, .quaternary, .quinary][Swift.min(Swift.max(index, 0), 4)]
    }

    var index: Int {
        switch self {
        case .primary: 0
        case .secondary: 1
        case .tertiary: 2
        case .quaternary: 3
        case .quinary: 4
        }
    }
}

extension DisplayListContent {
    /// The colors of a gradient; `nil` when this is none.
    var gradientStops: [Gradient.Stop]? {
        switch self {
        case let .linearGradient(_, _, _, _, _, stops), let .radialGradient(_, _, _, _, _, stops), let .conicGradient(_, _, _, stops): stops
        default: nil
        }
    }

    /// A gradient, or what a function paints, with its opacity multiplied by `opacity`.
    func faded(by opacity: Double) -> DisplayListContent {
        if case .shaderPaint(var shader, let isPlaced) = self {
            shader.opacity *= opacity
            return .shaderPaint(shader, isPlaced: isPlaced)
        }
        return mappingStops { $0.map { Gradient.Stop(color: $0.color.opacity(opacity), location: $0.location) } }
    }

    /// A gradient with other stops.
    func mappingStops(_ transform: ([Gradient.Stop]) -> [Gradient.Stop]) -> DisplayListContent {
        switch self {
        case let .linearGradient(startX, startY, endX, endY, _, stops):
            let stops = transform(stops)
            return .linearGradient(startX: startX, startY: startY, endX: endX, endY: endY, stopCount: stops.count, stops: stops)
        case let .radialGradient(x, y, start, end, tall, stops):
            return .radialGradient(centerX: x, centerY: y, startRadius: start, endRadius: end, heightScale: tall, stops: transform(stops))
        case let .conicGradient(x, y, angle, stops):
            return .conicGradient(centerX: x, centerY: y, angle: angle, stops: transform(stops))
        default:
            return self
        }
    }
}

/// A style made from another one, or that stands for a color.
public protocol _ErasableShapeStyle {
    var _erased: AnyShapeStyle { get }
}

extension AnyShapeStyle {
    /// A style with a level of its own color: `Color.red.secondary`.
    static func leveled(_ base: some ShapeStyle, _ index: Int) -> AnyShapeStyle {
        AnyShapeStyle(base).level(index)
    }

    // The colors of the semantic styles.
    @_spi(Host) public static var _link: AnyShapeStyle { AnyShapeStyle(Color.link) }
    @_spi(Host) public static var _placeholder: AnyShapeStyle { AnyShapeStyle(Color.placeholder) }
    @_spi(Host) public static var _selection: AnyShapeStyle { AnyShapeStyle(Color.selection) }
    @_spi(Host) public static var _windowBackground: AnyShapeStyle {
        var style = AnyShapeStyle(Color.windowBackground)
        style.variants = [AnyShapeStyle(Color.windowBackground)]
        return style
    }
    /// The filling of a shape that stands out little, and its fainter levels.
    @_spi(Host) public static var _fill: AnyShapeStyle {
        func fill(_ alpha: Double) -> AnyShapeStyle {
            AnyShapeStyle(Color(light: (0, 0, 0, alpha / 255), dark: (1, 1, 1, alpha / 255)))
        }
        var style = fill(25)
        style.variants = [fill(20), fill(12), fill(7), fill(2)]
        return style
    }
}

extension HierarchicalShapeStyleModifier: _ErasableShapeStyle {
    public var _erased: AnyShapeStyle {
        return .leveled(base, level)
    }
}

extension _OpacityShapeStyle: _ErasableShapeStyle {
    public var _erased: AnyShapeStyle {
        var erased = AnyShapeStyle(style)
        erased.alpha *= opacity
        return erased
    }
}

extension _BlendModeShapeStyle: _ErasableShapeStyle {
    public var _erased: AnyShapeStyle { AnyShapeStyle(style) }
}

extension _AnchoredShapeStyle: _ErasableShapeStyle {
    public var _erased: AnyShapeStyle { AnyShapeStyle(style) }
}

extension SeparatorShapeStyle: _ErasableShapeStyle {
    public var _erased: AnyShapeStyle {
        var style = AnyShapeStyle(Color.separator)
        // The separator has no levels: it gives the ones of the text.
        style.variants = [Color.Role.secondary, .tertiary, .quaternary, .quinary].map { AnyShapeStyle(Color.label($0)) }
        return style
    }
}

extension _ShadowShapeStyle: _ErasableShapeStyle {
    public var _erased: AnyShapeStyle {
        var erased = AnyShapeStyle(style)
        erased.shadows.append(ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: isInner))
        return erased
    }
}

/// A type-erased gradient (`SwiftUI.AnyGradient`).
public struct AnyGradient: ShapeStyle, Hashable, Sendable {
    public let stops: [Gradient.Stop]
    let colorSpace: Gradient.ColorSpace

    public init(gradient: Gradient) {
        self.init(stops: gradient.stops)
    }

    public init(_ gradient: Gradient) {
        self.init(stops: gradient.stops)
    }

    public init(stops: [Gradient.Stop]) {
        self.init(stops: stops, colorSpace: .perceptual)
    }

    init(stops: [Gradient.Stop], colorSpace: Gradient.ColorSpace) {
        self.stops = stops
        self.colorSpace = colorSpace
    }

    public init(colors: [Color]) {
        self.init(gradient: Gradient(colors: colors))
    }

    /// This gradient with the colors between its stops found in `space`.
    public func colorSpace(_ space: Gradient.ColorSpace) -> AnyGradient {
        AnyGradient(stops: stops, colorSpace: space)
    }
}

extension ShapeStyle where Self == AnyShapeStyle {
    /// Wraps a shape style in an `AnyShapeStyle`.
    public static func style<S: ShapeStyle>(_ style: S) -> AnyShapeStyle {
        AnyShapeStyle(style)
    }
}

extension Color {
    /// A soft gradient made from this color (`SwiftUI.Color.gradient`): lighter at the top, or darker at the bottom when
    /// the color is a light one.
    public var gradient: AnyGradient {
        // The colors at the top, at 0.3, at 0.7 and at the bottom.
        func colors(_ color: Color) -> [Color] {
            func luma(_ r: Double, _ g: Double, _ b: Double) -> Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
            let level = luma(color.red, color.green, color.blue)
            let isLight = level > 0.75
            let white = level > 0.5 ? 0.3 : level > 0.25 ? 0.25 : 0.2
            func moved(_ value: Double) -> Double { isLight ? value * 0.9 : value + (1 - value) * white }
            let (r, g, b) = (moved(color.red), moved(color.green), moved(color.blue)), gray = luma(r, g, b)
            /// Without going paler for it.
            func vivid(_ value: Double) -> Double { min(1, max(0, gray + 1.2 * (value - gray))) }
            let other = Color(red: vivid(r), green: vivid(g), blue: vivid(b), opacity: color.opacity)
            return isLight ? [color, color, color.blended(with: other, by: 4.0 / 7, in: .device), other]
                : [other, other.blended(with: color, by: 3.0 / 7, in: .device), color, color]
        }
        let light = colors(resolved(isDark: false)), dark = colors(resolved(isDark: true))
        return AnyGradient(stops: zip(zip(light, dark), [0, 0.3, 0.7, 1]).map {
            Gradient.Stop(color: Color(_light: $0.0.0, dark: $0.0.1), location: $0.1)
        }, colorSpace: .device)
    }
}
