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
