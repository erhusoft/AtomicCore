import Foundation

/// A key to look up a text by, with the values that go in it (`SwiftUI.LocalizedStringKey`).
///
/// The values are formatted for the locale of the text: `"\(1234)"` shows "1,234" in English.
public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation, Sendable {
    /// What a table of strings lists the text under, with a format specifier for each value.
    public var key: String
    var arguments: [FormatArgument] = []

    public init(_ value: String) {
        self.key = value
    }

    public init(stringLiteral value: String) {
        self.key = value
    }

    public init(stringInterpolation: StringInterpolation) {
        let arguments = stringInterpolation.arguments
        self.arguments = arguments
        self.key = arguments.isEmpty ? stringInterpolation.literal : stringInterpolation.format
    }

    /// A value in the text (`SwiftUI.LocalizedStringKey.FormatArgument`).
    public struct FormatArgument: Equatable, @unchecked Sendable {
        enum Storage {
            /// A number, or anything else a format specifier shows.
            case value(any CVarArg, description: String)
            case string(String)
            case text(Text)
        }
        let storage: Storage

        init(_ storage: Storage) { self.storage = storage }

        public static func == (lhs: FormatArgument, rhs: FormatArgument) -> Bool {
            switch (lhs.storage, rhs.storage) {
            case let (.value(_, first), .value(_, second)): first == second
            case let (.string(first), .string(second)): first == second
            case let (.text(first), .text(second)): first == second
            default: false
            }
        }
    }

    public struct StringInterpolation: StringInterpolationProtocol, Sendable {
        /// The text without values in it, and the format of the one with them, where "%" is written "%%".
        fileprivate var literal = ""
        fileprivate var format = ""
        fileprivate var arguments: [FormatArgument] = []

        public init(literalCapacity: Int, interpolationCount: Int) {
            literal.reserveCapacity(literalCapacity)
        }

        public mutating func appendLiteral(_ literal: String) {
            self.literal += literal
            format += literal.contains("%") ? literal.replacingOccurrences(of: "%", with: "%%") : literal
        }

        fileprivate mutating func append(_ specifier: String, _ argument: FormatArgument.Storage) {
            format += specifier
            arguments.append(FormatArgument(argument))
        }

        public mutating func appendInterpolation(_ string: String) {
            append("%@", .string(string))
        }

        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) {
            append(value._specifier, .value(value._arg, description: "\(value)"))
        }

        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) {
            append(specifier, .value(value._arg, description: "\(value)"))
        }

        public mutating func appendInterpolation(_ text: Text) {
            append("%@", .text(text))
        }

        public mutating func appendInterpolation(_ image: Image) {
            append("%@", .text(Text(image)))
        }

        /// The name of `color`, such as "dark blue" (`SwiftUI.LocalizedStringKey.StringInterpolation`).
        public mutating func appendInterpolation(accessibilityName color: Color) {
            append("%@", .text(Text(live: .colorName(color))))
        }

        public mutating func appendInterpolation(_ attributedString: AttributedString) {
            append("%@", .text(Text(attributedString)))
        }

        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F)
        where F.FormatInput: Equatable, F.FormatOutput == String {
            append("%@", .text(Text(input, format: format)))
        }

        @_disfavoredOverload
        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F)
        where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
            append("%@", .text(Text(input, format: format)))
        }

        public mutating func appendInterpolation<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F)
        where V == F.FormatInput, F.FormatOutput == AttributedString {
            append("%@", .text(Text(source, format: format)))
        }

        @_disfavoredOverload
        public mutating func appendInterpolation<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F)
        where V == F.FormatInput, F.FormatOutput == String {
            append("%@", .text(Text(source, format: format)))
        }

        public mutating func appendInterpolation<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter? = nil) {
            append("%@", .string(describe(subject, formatter)))
        }

        #if canImport(Darwin)
        @_disfavoredOverload
        public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
            append("%@", .string(describe(subject, formatter)))
        }
        #endif

        public mutating func appendInterpolation(_ date: Date, style: Text.DateStyle) {
            append("%@", .text(Text(date, style: style)))
        }

        public mutating func appendInterpolation(_ dates: ClosedRange<Date>) {
            append("%@", .text(Text(dates)))
        }

        public mutating func appendInterpolation(_ interval: DateInterval) {
            append("%@", .text(Text(interval)))
        }

        public mutating func appendInterpolation(
            timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true
        ) {
            append("%@", .text(Text(timerInterval: timerInterval, pauseTime: pauseTime, countsDown: countsDown,
                                    showsHours: showsHours)))
        }

        #if canImport(Darwin)
        public mutating func appendInterpolation(_ resource: LocalizedStringResource) {
            append("%@", .text(Text(resource)))
        }
        #endif

        /// Anything else is shown as it describes itself.
        @_disfavoredOverload
        public mutating func appendInterpolation<T>(_ value: T) {
            append("%@", .string(String(describing: value)))
        }
    }

    // MARK: Showing it

    /// Whether what it shows can change with the locale.
    var dependsOnLocale: Bool { !arguments.isEmpty || LocalizedStrings.mainHasTable }

    /// The text it stands for: the one listed under the key, or else the key itself, with the values in place.
    func text(locale: Locale, table: String? = nil, bundle: Bundle? = nil) -> Text {
        let format = LocalizedStrings.string(key, table: table, bundle: bundle, locale: locale)
        guard !arguments.isEmpty else { return Text.markdown(format) ?? Text(verbatim: format) }
        // The markdown is that of the key only, so the strings in it take their places once it has been read.
        let hasMarkdown = Text.mayHaveMarkdown(format)
        var parts: [Text] = []
        let values: [any CVarArg] = arguments.map { argument in
            switch argument.storage {
            case .value(let value, _): return value
            case .string(let string) where !hasMarkdown: return LocalizedStrings.argument(string)
            case .string(let string): parts.append(Text(verbatim: string))
            case .text(let text): parts.append(text)
            }
            return LocalizedStrings.argument("\(LocalizedStrings.mark)\(parts.count - 1)\(LocalizedStrings.mark)")
        }
        let string = String(format: format, locale: locale, arguments: values)
        let whole = (hasMarkdown ? Text.markdown(string) : nil) ?? Text(verbatim: string)
        return parts.isEmpty ? whole : whole.replacingMarks(with: parts)
    }

    /// What it says, without its styles.
    @_spi(Host) public var plainString: String { text(locale: .current).rawString }
}

/// A value with a format specifier of its own (`SwiftUI._FormatSpecifiable`).
public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: _Arg { get }
    var _specifier: String { get }
}

extension _FormatSpecifiable where Self: CVarArg {
    public var _arg: Self { self }
}

extension Int: _FormatSpecifiable { public var _specifier: String { "%lld" } }
extension Int8: _FormatSpecifiable { public var _specifier: String { "%d" } }
extension Int16: _FormatSpecifiable { public var _specifier: String { "%d" } }
extension Int32: _FormatSpecifiable { public var _specifier: String { "%d" } }
extension Int64: _FormatSpecifiable { public var _specifier: String { "%lld" } }
extension UInt: _FormatSpecifiable { public var _specifier: String { "%llu" } }
extension UInt8: _FormatSpecifiable { public var _specifier: String { "%u" } }
extension UInt16: _FormatSpecifiable { public var _specifier: String { "%u" } }
extension UInt32: _FormatSpecifiable { public var _specifier: String { "%u" } }
extension UInt64: _FormatSpecifiable { public var _specifier: String { "%llu" } }
extension Float: _FormatSpecifiable { public var _specifier: String { "%f" } }
extension Double: _FormatSpecifiable { public var _specifier: String { "%lf" } }
#if canImport(CoreGraphics)
extension CGFloat: _FormatSpecifiable {
    public var _arg: Double { Double(self) }
    public var _specifier: String { "%lf" }
}
#endif

/// Looks texts up in the tables of a bundle.
enum LocalizedStrings {
    /// Stands around the number of a part of a text, which no text has.
    static let mark: Character = "\u{F7FE}"

    /// Whether the app has a table to look texts up in: most have none, and each text would ask.
    static let mainHasTable = ["strings", "stringsdict", "loctable"].contains {
        Bundle.main.path(forResource: "Localizable", ofType: $0) != nil
    }

    static func string(_ key: String, table: String?, bundle: Bundle?, locale: Locale) -> String {
        if table == nil, bundle == nil, !mainHasTable { return key }
        guard !key.isEmpty else { return key }
        var bundle = bundle ?? .main
        // A locale set around the text has it in its language, when the bundle has it.
        if locale.identifier != Locale.current.identifier {
            let names = [locale.identifier(.bcp47), locale.language.languageCode?.identifier].compactMap { $0 }
            if let path = names.lazy.compactMap({ bundle.path(forResource: $0, ofType: "lproj") }).first,
               let localized = Bundle(path: path) { bundle = localized }
        }
        return bundle.localizedString(forKey: key, value: nil, table: table)
    }

    static func argument(_ string: String) -> any CVarArg {
        #if canImport(Darwin)
        string as NSString
        #else
        NSString(string: string)
        #endif
    }
}

/// What `formatter` makes of `value`, or what it says of itself.
func describe(_ value: Any, _ formatter: Formatter?) -> String {
    formatter?.string(for: value) ?? String(describing: value)
}

extension Text {
    /// This text with `parts` where their marks are.
    fileprivate func replacingMarks(with parts: [Text]) -> Text {
        switch storage {
        case let .combined(first, second):
            var copy = self
            copy.storage = .combined(first.replacingMarks(with: parts), second.replacingMarks(with: parts))
            return copy
        case .verbatim(let string):
            guard string.contains(LocalizedStrings.mark) else { return self }
            // Every other piece is the number of a part.
            var pieces: [Text] = []
            for (index, piece) in string.split(separator: LocalizedStrings.mark, omittingEmptySubsequences: false).enumerated() {
                if index % 2 == 1, let number = Int(piece), parts.indices.contains(number) {
                    pieces.append(parts[number])
                } else if !piece.isEmpty {
                    pieces.append(Text(verbatim: String(piece)))
                }
            }
            var copy = self
            let whole = pieces.dropFirst().reduce(pieces.first ?? Text(verbatim: "")) { $0 + $1 }
            copy.storage = pieces.count == 1 ? .combined(whole, Text(verbatim: "")) : whole.storage
            return copy
        }
    }

    /// Whether `string` has a character markdown gives a meaning to.
    static func mayHaveMarkdown(_ string: String) -> Bool {
        string.utf8.contains { $0 == 42 || $0 == 95 || $0 == 126 || $0 == 96 || $0 == 91 }
    }

    /// A text looked up in the tables of an app or a package (`SwiftUI.Text.init(_:tableName:bundle:comment:)`).
    public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {
        self = key.text(locale: .current, table: tableName, bundle: bundle)
        if key.dependsOnLocale || tableName != nil || bundle != nil {
            // Kept apart from this text's own modifiers, as it may be made of parts with theirs.
            live = LiveText(.localized(key, table: tableName, bundle: bundle))
        }
    }

    #if canImport(Darwin)
    /// A text that knows where it is translated (`SwiftUI.Text.init(_:)` for `LocalizedStringResource`).
    @_disfavoredOverload
    public init(_ resource: LocalizedStringResource) {
        self.init(verbatim: String(localized: resource))
        live = LiveText(.resource(resource))
    }
    #endif
}
