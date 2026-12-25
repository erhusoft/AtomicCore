import Foundation

/// A font representation in pure SwiftUICore (`SwiftUI.Font` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Font: Equatable, Hashable, Sendable {
    public enum TextStyle: CaseIterable, Equatable, Hashable, Sendable {
        case largeTitle
        case title
        case title2
        case title3
        case headline
        case subheadline
        case body
        case callout
        case footnote
        case caption
        case caption2
    }

    public struct Weight: Equatable, Hashable, Sendable {
        public let value: Double

        public init(value: Double) {
            self.value = value
        }

        public static let ultraLight = Weight(value: 100)
        public static let thin = Weight(value: 200)
        public static let light = Weight(value: 300)
        public static let regular = Weight(value: 400)
        public static let medium = Weight(value: 500)
        public static let semibold = Weight(value: 600)
        public static let bold = Weight(value: 700)
        public static let heavy = Weight(value: 800)
        public static let black = Weight(value: 900)
    }

    /// How wide the letters of the system font are (`SwiftUI.Font.Width`).
    public struct Width: Hashable, Sendable {
        public var value: CGFloat

        public init(_ value: CGFloat) {
            self.value = value
        }

        public static let compressed = Width(-0.3)
        public static let condensed = Width(-0.2)
        public static let standard = Width(0)
        public static let expanded = Width(0.2)
    }

    public enum Design: Equatable, Hashable, Sendable {
        case `default`
        case serif
        case rounded
        case monospaced
    }

    public enum Storage: Equatable, Hashable, Sendable {
        case system(size: Double, weight: Weight, design: Design)
        case textStyle(TextStyle, design: Design, weight: Weight?)
        case custom(name: String, size: Double)
    }

    /// The space between lines (`SwiftUI.Font.Leading`).
    public enum Leading: Equatable, Hashable, Sendable {
        case standard
        case tight
        case loose
    }

    /// What the modifiers of a font change in it.
    struct Traits: Equatable, Hashable, Sendable {
        var weight: Weight?
        var isBold = false
        /// Whether bold comes after the weight.
        var isBoldInside = false
        var width: Width?
        var design: Design?
        var isItalic = false
        var monospacedDigit = false
        var smallCaps: SmallCaps = []
        var leading = Leading.standard
    }

    struct SmallCaps: OptionSet, Hashable, Sendable {
        let rawValue: Int
        static let lowercase = SmallCaps(rawValue: 1)
        static let uppercase = SmallCaps(rawValue: 2)
    }

    public var storage: Storage
    var traits = Traits()

    public init(storage: Storage) {
        self.storage = storage
    }

    @_disfavoredOverload
    public static func system(size: Double, weight: Weight = .regular, design: Design = .default) -> Font {
        Font(storage: .system(size: size, weight: weight, design: design))
    }

    /// The system font of a size, with the regular weight and the default design unless others are given
    /// (`SwiftUI.Font.system(size:weight:design:)`).
    public static func system(size: Double, weight: Weight? = nil, design: Design? = nil) -> Font {
        Font(storage: .system(size: size, weight: weight ?? .regular, design: design ?? .default))
    }

    @_disfavoredOverload
    public static func system(_ style: TextStyle, design: Design = .default) -> Font {
        Font(storage: .textStyle(style, design: design, weight: nil))
    }

    /// The system font of a text style (`SwiftUI.Font.system(_:design:weight:)`).
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        Font(storage: .textStyle(style, design: design ?? .default, weight: weight))
    }

    public static func custom(_ name: String, size: Double) -> Font {
        Font(storage: .custom(name: name, size: size))
    }

    /// A named font. The Mac has no dynamic type: the size does not change with `style`
    /// (`SwiftUI.Font.custom(_:size:relativeTo:)`).
    public static func custom(_ name: String, size: Double, relativeTo style: TextStyle) -> Font {
        custom(name, size: size)
    }

    /// A named font of a size that never changes (`SwiftUI.Font.custom(_:fixedSize:)`).
    public static func custom(_ name: String, fixedSize: Double) -> Font {
        custom(name, size: fixedSize)
    }

    private func with(_ change: (inout Traits) -> Void) -> Font {
        var copy = self
        change(&copy.traits)
        return copy
    }

    /// This font in bold (`SwiftUI.Font.bold()`).
    public func bold() -> Font { with { ($0.isBold, $0.isBoldInside) = (true, true) } }

    /// This font in italics (`SwiftUI.Font.italic()`).
    public func italic() -> Font { with { $0.isItalic = true } }

    /// This font with another weight (`SwiftUI.Font.weight(_:)`).
    public func weight(_ weight: Weight) -> Font { with { ($0.weight, $0.isBoldInside) = (weight, false) } }

    /// This font with letters of another width (`SwiftUI.Font.width(_:)`).
    public func width(_ width: Width) -> Font { with { $0.width = width } }

    /// This font with letters `width` wide, 0 being the standard (`SwiftUI.Font.width(_:)`).
    public func width(_ width: CGFloat) -> Font { self.width(Width(width)) }

    /// The fixed-width font of the same family, or not (`SwiftUI.Font.monospaced(_:)`).
    public func monospaced(_ isActive: Bool) -> Font { with { $0.design = isActive ? .monospaced : nil } }

    /// The fixed-width font of the same family (`SwiftUI.Font.monospaced()`).
    public func monospaced() -> Font { with { $0.design = .monospaced } }

    /// This font with digits that all take the same width (`SwiftUI.Font.monospacedDigit()`).
    public func monospacedDigit() -> Font { with { $0.monospacedDigit = true } }

    /// This font with small capitals for all letters (`SwiftUI.Font.smallCaps()`).
    public func smallCaps() -> Font { with { $0.smallCaps = [.lowercase, .uppercase] } }

    /// This font with small capitals for the lowercase letters (`SwiftUI.Font.lowercaseSmallCaps()`).
    public func lowercaseSmallCaps() -> Font { with { $0.smallCaps.insert(.lowercase) } }

    /// This font with small capitals for the uppercase letters (`SwiftUI.Font.uppercaseSmallCaps()`).
    public func uppercaseSmallCaps() -> Font { with { $0.smallCaps.insert(.uppercase) } }

    /// This font with another space between lines (`SwiftUI.Font.leading(_:)`).
    public func leading(_ leading: Leading) -> Font { with { $0.leading = leading } }

    public static let largeTitle = Font.system(.largeTitle)
    public static let title = Font.system(.title)
    public static let title2 = Font.system(.title2)
    public static let title3 = Font.system(.title3)
    public static let headline = Font.system(.headline)
    public static let subheadline = Font.system(.subheadline)
    public static let body = Font.system(.body)
    public static let callout = Font.system(.callout)
    public static let footnote = Font.system(.footnote)
    public static let caption = Font.system(.caption)
    public static let caption2 = Font.system(.caption2)
}

extension Font {
    /// The size, weight and family name a font is measured and drawn with. No font is 16 points, regular.
    struct Resolved: Equatable {
        var name: String
        var size: Double
        var weight: Weight
        var width: Width?
        var design: Design = .default
        var isItalic = false
        var monospacedDigit = false
        var smallCaps: SmallCaps = []
        var leading = Leading.standard
        /// Whether it is a font of the system, whose weights are known.
        var isSystem = true
        /// The text style the font is, whose lines are set further apart than those of the same size.
        var textStyle: TextStyle?

        var isBold: Bool { weight.value >= Weight.semibold.value }

        /// Whether a weight set on the font in bold is the one it has. Only the system font of a size in another design
        /// stays in bold.
        var takesWeightInBold: Bool { !isSystem || textStyle != nil || design == .default }

        /// The weight of this font set in bold, given `weight`, or both, bold being the last or not.
        func weight(isBold: Bool, isLast: Bool, _ weight: Weight?) -> Weight {
            guard isBold, isLast || !takesWeightInBold || weight == nil else { return weight ?? self.weight }
            var font = self
            if isLast, let weight { font.weight = weight }
            return font.emphasizedWeight
        }

        /// The weight of this font in bold: that of its text style, or bold.
        var emphasizedWeight: Weight {
            #if ATOMIC_WINDOWS_TYPOGRAPHY
            return .bold
            #else
            switch textStyle {
            case .headline: return .heavy
            case .title3, .body, .callout, .subheadline, .footnote, .caption2: return .semibold
            case .caption: return .medium
            case .largeTitle, .title, .title2: return .bold
            // A font of a size goes to bold from regular; the other designs only have a semibold to go to.
            case nil where !isSystem: return weight.value < Weight.bold.value ? .bold : weight
            case nil where design == .default: return weight == .regular ? .bold : weight
            case nil: return weight.value < Weight.semibold.value ? .semibold : weight
            }
            #endif
        }
    }

    static let defaultName = "Segoe UI Variable"
    #if ATOMIC_WINDOWS_TYPOGRAPHY
    static let defaultSize = 16.0
    #else
    /// The size of body text on the Mac.
    static let defaultSize = 13.0
    #endif

    /// The font with letters of `design`, when what surrounds it sets one. A named font becomes the system's of that
    /// design, or Menlo when it `isFixedPitch`, the one of a fixed width that goes with it.
    static func resolve(_ font: Font?, design: Design? = nil, isFixedPitch: Bool = false) -> Resolved {
        var resolved = resolveStorage(font?.storage)
        if !resolved.isSystem, isFixedPitch || (design == nil && font?.traits.design == .monospaced) {
            resolved.name = "Menlo"
        } else if let design = design ?? font?.traits.design {
            resolved.design = design
            resolved.name = name(of: design)
            resolved.isSystem = true
        }
        #if !ATOMIC_WINDOWS_TYPOGRAPHY
        // In another design a style keeps its size, but not a weight of its own in between.
        if design != nil, resolved.textStyle == .caption2, resolved.weight == .medium { resolved.weight = .regular }
        #endif
        guard let traits = font?.traits, traits != Traits() else { return resolved }
        // The weight comes from the font by itself, before it goes to another design.
        var plain = resolved
        plain.design = font.flatMap { $0.traits.design ?? resolveStorage($0.storage).design } ?? .default
        resolved.weight = plain.weight(isBold: traits.isBold, isLast: traits.isBoldInside, traits.weight)
        #if !ATOMIC_WINDOWS_TYPOGRAPHY
        if traits.isBold, design != nil {
            switch resolved.textStyle {
            case .title3?, .headline?: resolved.weight = .bold
            case .caption?: resolved.weight = .semibold
            default: break
            }
        }
        #endif
        resolved.width = traits.width
        resolved.isItalic = traits.isItalic
        resolved.monospacedDigit = traits.monospacedDigit
        resolved.smallCaps = traits.smallCaps
        resolved.leading = traits.leading
        return resolved
    }

    private static func resolveStorage(_ storage: Storage?) -> Resolved {
        switch storage {
        case nil:
            return Resolved(name: defaultName, size: defaultSize, weight: .regular)
        case let .system(size, weight, design):
            return Resolved(name: name(of: design), size: size, weight: weight, design: design)
        case let .textStyle(style, design, weight):
            return Resolved(
                name: name(of: design),
                size: size(of: style),
                weight: weight ?? defaultWeight(of: style),
                design: design,
                textStyle: style)
        case let .custom(name, size):
            return Resolved(name: name, size: size, weight: .regular, isSystem: false)
        }
    }

    static func name(of design: Design) -> String {
        switch design {
        case .default, .rounded: return defaultName
        case .serif: return "Times New Roman"
        case .monospaced: return "Menlo"
        }
    }

    #if ATOMIC_WINDOWS_TYPOGRAPHY
    private static let headlineWeight = Weight.semibold
    #else
    /// On the Mac a headline is body text in bold.
    private static let headlineWeight = Weight.bold
    #endif

    private static func defaultWeight(of style: TextStyle) -> Weight {
        switch style {
        case .headline: return headlineWeight
        #if !ATOMIC_WINDOWS_TYPOGRAPHY
        case .caption2: return .medium
        #endif
        default: return .regular
        }
    }

    /// Text style sizes around a body of ``defaultSize``: on the Mac, those of its system text styles.
    private static func size(of style: TextStyle) -> Double {
        #if !ATOMIC_WINDOWS_TYPOGRAPHY
        switch style {
        case .largeTitle: return 26
        case .title: return 22
        case .title2: return 17
        case .title3: return 15
        case .headline, .body: return defaultSize
        case .callout: return 12
        case .subheadline: return 11
        case .footnote, .caption, .caption2: return 10
        }
        #else
        switch style {
        case .largeTitle: return 32
        case .title: return 26
        case .title2: return 21
        case .title3: return 19
        case .headline, .body: return defaultSize
        case .callout: return 15
        case .subheadline: return 14
        case .footnote: return 12
        case .caption: return 11
        case .caption2: return 10
        }
        #endif
    }
}

extension EnvironmentValues {
    private struct FontKey: EnvironmentKey {
        static let defaultValue: Font? = nil
    }

    /// The font of the text in this environment.
    public var font: Font? {
        get { self[FontKey.self] }
        set { self[FontKey.self] = newValue }
    }
}

extension Font {
    /// The size of the font, in points.
    @_spi(Host) public var _pointSize: Double { Font.resolve(self).size }
}

// MARK: - Font.Context

extension Font {
    /// What decides how a font looks in a place: the size and the weight of the letters the user wants
    /// (`SwiftUI.Font.Context`).
    public struct Context: Hashable, Sendable, CustomDebugStringConvertible {
        let sizeCategory: DynamicTypeSize
        let legibilityWeight: LegibilityWeight?

        public var debugDescription: String {
            "Font.Context(legibilityWeight: \(legibilityWeight.map { "\($0)" } ?? "nil"), sizeCategory: \(sizeCategory))"
        }
    }
}

extension EnvironmentValues {
    /// What fonts are resolved with here (`SwiftUI.EnvironmentValues.fontResolutionContext`).
    public var fontResolutionContext: Font.Context {
        Font.Context(sizeCategory: dynamicTypeSize, legibilityWeight: legibilityWeight)
    }
}
