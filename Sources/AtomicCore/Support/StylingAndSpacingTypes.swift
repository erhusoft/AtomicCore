import Foundation

// MARK: - SymbolVariants

/// A set of variants to apply to system symbol images.
public struct SymbolVariants: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let none = SymbolVariants([])
    public static let fill = SymbolVariants(rawValue: 1 << 0)
    public static let slash = SymbolVariants(rawValue: 1 << 1)
    public static let circle = SymbolVariants(rawValue: 1 << 2)
    public static let square = SymbolVariants(rawValue: 1 << 3)
    public static let rectangle = SymbolVariants(rawValue: 1 << 4)

    /// The variants added to a variant, as in `.circle.fill`.
    public var fill: SymbolVariants { union(.fill) }
    public var slash: SymbolVariants { union(.slash) }
    public var circle: SymbolVariants { union(.circle) }
    public var square: SymbolVariants { union(.square) }
    public var rectangle: SymbolVariants { union(.rectangle) }

    /// Whether this set holds `other`, ignoring the variants it adds (`SwiftUI.SymbolVariants.contains(_:)`).
    public func contains(_ other: SymbolVariants) -> Bool {
        isSuperset(of: other)
    }

    /// The name of the symbol `name` with these variants: slash, then the enclosing shape, then fill, as in
    /// `bell.slash.circle.fill`. Suffixes the name already has are not repeated.
    func applied(to name: String) -> String {
        var result = name
        func add(_ suffix: String) {
            if !result.hasSuffix(suffix), !result.contains(suffix + ".") { result += suffix }
        }
        if isSuperset(of: .slash) { add(".slash") }
        if isSuperset(of: .circle) { add(".circle") }
        else if isSuperset(of: .square) { add(".square") }
        else if isSuperset(of: .rectangle) { add(".rectangle") }
        if isSuperset(of: .fill) { add(".fill") }
        return result
    }
}

// MARK: - TintShapeStyle

/// A shape style representing the current tint color within the environment.
public struct TintShapeStyle: ShapeStyle, Equatable, Hashable, Sendable {
    public init() {}
}

extension ShapeStyle where Self == TintShapeStyle {
    /// The tint of the environment, or the accent color when there is none (`SwiftUI.ShapeStyle.tint`).
    public static var tint: TintShapeStyle { TintShapeStyle() }
}

// MARK: - TypesettingLanguage

/// A specification of language and script preferences for typography and hyphenation.
public struct TypesettingLanguage: Equatable, Hashable, Sendable {
    public let languageCode: String?
    public let scriptCode: String?

    public init(languageCode: String? = nil, scriptCode: String? = nil) {
        self.languageCode = languageCode
        self.scriptCode = scriptCode
    }

    public static let explicit = TypesettingLanguage()

    /// The language of the text itself, or of the locale (`SwiftUI.TypesettingLanguage.automatic`).
    public static let automatic = TypesettingLanguage()

    /// Sets text as `language` is set (`SwiftUI.TypesettingLanguage.explicit(_:)`).
    public static func explicit(_ language: Locale.Language) -> TypesettingLanguage {
        TypesettingLanguage(languageCode: language.languageCode?.identifier, scriptCode: language.script?.identifier)
    }
}

private struct TypesettingLanguageKey: EnvironmentKey {
    static let defaultValue = TypesettingLanguage.automatic
}

extension EnvironmentValues {
    /// The language texts inside are set in (`SwiftUI.EnvironmentValues.typesettingLanguage`).
    public var typesettingLanguage: TypesettingLanguage {
        get { self[TypesettingLanguageKey.self] }
        set { self[TypesettingLanguageKey.self] = newValue }
    }
}

extension View {
    /// Sets the texts inside in `language` (`SwiftUI.View.typesettingLanguage(_:isEnabled:)`).
    nonisolated public func typesettingLanguage(_ language: TypesettingLanguage, isEnabled: Bool = true) -> some View {
        transformEnvironment(\.typesettingLanguage) { if isEnabled { $0 = language } }
    }

    /// Sets the texts inside in `language` (`SwiftUI.View.typesettingLanguage(_:isEnabled:)`).
    nonisolated public func typesettingLanguage(_ language: Locale.Language, isEnabled: Bool = true) -> some View {
        typesettingLanguage(.explicit(language), isEnabled: isEnabled)
    }
}

// MARK: - UnevenRoundedRectangle

/// A rectangular shape with independently specified corner radii.
public struct UnevenRoundedRectangle: Shape, Equatable, Sendable {
    public var topLeadingRadius: CGFloat
    public var bottomLeadingRadius: CGFloat
    public var bottomTrailingRadius: CGFloat
    public var topTrailingRadius: CGFloat
    public var style: RoundedCornerStyle

    public init(
        topLeadingRadius: CGFloat = 0,
        bottomLeadingRadius: CGFloat = 0,
        bottomTrailingRadius: CGFloat = 0,
        topTrailingRadius: CGFloat = 0,
        style: RoundedCornerStyle = .circular
    ) {
        self.topLeadingRadius = topLeadingRadius
        self.bottomLeadingRadius = bottomLeadingRadius
        self.bottomTrailingRadius = bottomTrailingRadius
        self.topTrailingRadius = topTrailingRadius
        self.style = style
    }

    public init(
        cornerRadii: RectangleCornerRadii,
        style: RoundedCornerStyle = .circular
    ) {
        self.topLeadingRadius = cornerRadii.topLeading
        self.bottomLeadingRadius = cornerRadii.bottomLeading
        self.bottomTrailingRadius = cornerRadii.bottomTrailing
        self.topTrailingRadius = cornerRadii.topTrailing
        self.style = style
    }

    public func path(in rect: LayoutRect) -> Path {
        var path = Path()
        guard !rect.isEmpty else { return path }
        let limit = min(rect.size.width, rect.size.height) / 2
        let tl = min(max(0, topLeadingRadius), limit), tr = min(max(0, topTrailingRadius), limit)
        let br = min(max(0, bottomTrailingRadius), limit), bl = min(max(0, bottomLeadingRadius), limit)
        let (minX, minY) = (rect.origin.x, rect.origin.y)
        let (maxX, maxY) = (minX + rect.size.width, minY + rect.size.height)
        // How far along a quarter circle's tangent its cubic control points sit.
        let k = 0.5522847498
        path.move(to: LayoutPoint(x: minX + tl, y: minY))
        path.addLine(to: LayoutPoint(x: maxX - tr, y: minY))
        if tr > 0 {
            path.addCurve(to: LayoutPoint(x: maxX, y: minY + tr), control1: LayoutPoint(x: maxX - tr + tr * k, y: minY),
                          control2: LayoutPoint(x: maxX, y: minY + tr - tr * k))
        }
        path.addLine(to: LayoutPoint(x: maxX, y: maxY - br))
        if br > 0 {
            path.addCurve(to: LayoutPoint(x: maxX - br, y: maxY), control1: LayoutPoint(x: maxX, y: maxY - br + br * k),
                          control2: LayoutPoint(x: maxX - br + br * k, y: maxY))
        }
        path.addLine(to: LayoutPoint(x: minX + bl, y: maxY))
        if bl > 0 {
            path.addCurve(to: LayoutPoint(x: minX, y: maxY - bl), control1: LayoutPoint(x: minX + bl - bl * k, y: maxY),
                          control2: LayoutPoint(x: minX, y: maxY - bl + bl * k))
        }
        path.addLine(to: LayoutPoint(x: minX, y: minY + tl))
        if tl > 0 {
            path.addCurve(to: LayoutPoint(x: minX + tl, y: minY), control1: LayoutPoint(x: minX, y: minY + tl - tl * k),
                          control2: LayoutPoint(x: minX + tl - tl * k, y: minY))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - ViewSpacing

/// The geometric spacing requirements around a view's edges.
public struct ViewSpacing: Equatable, Sendable {
    public var top: CGFloat
    public var leading: CGFloat
    public var bottom: CGFloat
    public var trailing: CGFloat

    public init(
        top: CGFloat = 0,
        leading: CGFloat = 0,
        bottom: CGFloat = 0,
        trailing: CGFloat = 0
    ) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }

    public static let zero = ViewSpacing(top: 0, leading: 0, bottom: 0, trailing: 0)

    public mutating func formUnion(_ other: ViewSpacing) {
        self.top = max(self.top, other.top)
        self.leading = max(self.leading, other.leading)
        self.bottom = max(self.bottom, other.bottom)
        self.trailing = max(self.trailing, other.trailing)
    }

    public func union(_ other: ViewSpacing) -> ViewSpacing {
        var copy = self
        copy.formUnion(other)
        return copy
    }

    public func distance(to other: ViewSpacing, along axis: Axis) -> CGFloat {
        switch axis {
        case .horizontal:
            return max(self.trailing, other.leading)
        case .vertical:
            return max(self.bottom, other.top)
        }
    }
}
