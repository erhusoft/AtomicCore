import AtomicRender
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

nonisolated extension View {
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
    /// How much each corner is rounded.
    public var cornerRadii: RectangleCornerRadii
    /// How the corners are rounded.
    public var style: RoundedCornerStyle

    public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        self.cornerRadii = cornerRadii
        self.style = style
    }

    public init(
        topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0,
        topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous
    ) {
        self.init(cornerRadii: .init(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius,
                                     bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style)
    }

    public var animatableData: RectangleCornerRadii.AnimatableData {
        get { cornerRadii.animatableData }
        set { cornerRadii.animatableData = newValue }
    }

    public func path(in rect: LayoutRect) -> Path {
        guard !rect.isEmpty else { return Path() }
        return Path(rounded: rect, corners: .init(
            topLeft: cornerRadii.topLeading, topRight: cornerRadii.topTrailing,
            bottomRight: cornerRadii.bottomTrailing, bottomLeft: cornerRadii.bottomLeading), style: style)
    }
}

// MARK: - ViewSpacing

/// The space a view wants to its neighbours (`SwiftUI.ViewSpacing`).
public struct ViewSpacing: @unchecked Sendable {
    let node: NodeSpacing

    /// The standard distance to any view.
    public init() { node = NodeSpacing(top: .unset, bottom: .unset) }

    init(_ node: NodeSpacing) { self.node = node }

    /// No distance to any view.
    public static let zero = ViewSpacing(.zero)

    /// What a view that covers the ones of both wants, on some edges.
    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) {
        self = union(other, edges: edges)
    }

    /// What a view that covers the ones of both wants, on some edges.
    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing {
        func both(_ own: NodeSpacing.Edge, _ next: NodeSpacing.Edge) -> NodeSpacing.Edge {
            if case .none = own { return .none }
            if case .none = next { return .none }
            return .union([own, next])
        }
        var result = node
        if edges.contains(.top) { result.top = both(node.top, other.node.top) }
        if edges.contains(.bottom) { result.bottom = both(node.bottom, other.node.bottom) }
        if edges.contains(.leading) { result.leading = min(node.leading, other.node.leading) }
        if edges.contains(.trailing) { result.trailing = min(node.trailing, other.node.trailing) }
        return ViewSpacing(result)
    }

    /// The distance from a view to the next one, that wants `other`, along an axis.
    public func distance(to other: ViewSpacing, along axis: Axis) -> CGFloat {
        node.distance(to: other.node, horizontal: axis == .horizontal)
    }
}
