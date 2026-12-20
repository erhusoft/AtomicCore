/// A font representation in pure SwiftUICore (`SwiftUI.Font` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Font: Equatable, Hashable, Sendable {
    public enum TextStyle: Equatable, Hashable, Sendable {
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

    public var storage: Storage

    public init(storage: Storage) {
        self.storage = storage
    }

    public static func system(size: Double, weight: Weight = .regular, design: Design = .default) -> Font {
        Font(storage: .system(size: size, weight: weight, design: design))
    }

    public static func system(_ style: TextStyle, design: Design = .default) -> Font {
        Font(storage: .textStyle(style, design: design, weight: nil))
    }

    public static func custom(_ name: String, size: Double) -> Font {
        Font(storage: .custom(name: name, size: size))
    }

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
        var design: Design = .default

        var isBold: Bool { weight.value >= Weight.semibold.value }
    }

    static let defaultName = "Segoe UI Variable"
    #if os(Windows)
    static let defaultSize = 16.0
    #else
    /// The size of body text on the Mac.
    static let defaultSize = 13.0
    #endif

    static func resolve(_ font: Font?) -> Resolved {
        switch font?.storage {
        case nil:
            return Resolved(name: defaultName, size: defaultSize, weight: .regular)
        case let .system(size, weight, design):
            return Resolved(name: name(of: design), size: size, weight: weight, design: design)
        case let .textStyle(style, design, weight):
            return Resolved(
                name: name(of: design),
                size: size(of: style),
                weight: weight ?? (style == .headline ? headlineWeight : .regular),
                design: design)
        case let .custom(name, size):
            return Resolved(name: name, size: size, weight: .regular)
        }
    }

    private static func name(of design: Design) -> String {
        switch design {
        case .default, .rounded: return defaultName
        case .serif: return "Times New Roman"
        case .monospaced: return "Menlo"
        }
    }

    #if os(Windows)
    private static let headlineWeight = Weight.semibold
    #else
    /// On the Mac a headline is body text in bold.
    private static let headlineWeight = Weight.bold
    #endif

    /// Text style sizes around a body of ``defaultSize``: on the Mac, those of its system text styles.
    private static func size(of style: TextStyle) -> Double {
        #if !os(Windows)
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
