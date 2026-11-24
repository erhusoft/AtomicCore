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
}

// MARK: - TintShapeStyle

/// A shape style representing the current tint color within the environment.
public struct TintShapeStyle: ShapeStyle, Equatable, Hashable, Sendable {
    public init() {}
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
        path.addRect(rect)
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
