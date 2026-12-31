// A text that knows where it is translated, and the `String(localized:)` that translates it: the Foundation of the Mac
// has them, the one of Windows does not.
#if !canImport(Darwin)
import Foundation

extension String {
    /// A text to translate, with the values put in it (`Foundation.String.LocalizationValue`). Its key is the text
    /// with a format specifier where each value goes, as the tables of an app have it.
    public struct LocalizationValue: Equatable, Sendable, ExpressibleByStringInterpolation {
        /// The text with a format specifier for each value.
        let key: String
        let arguments: [Argument]

        /// A value put in a text, with what `String(format:)` needs of it.
        enum Argument: Equatable, Sendable {
            case string(String)
            case signed(Int64)
            case unsigned(UInt64)
            case double(Double)

            var formatted: any CVarArg {
                switch self {
                case .string(let string): NSString(string: string)
                case .signed(let value): value
                case .unsigned(let value): value
                case .double(let value): value
                }
            }
        }

        public init(_ value: String) {
            key = value.replacingOccurrences(of: "%", with: "%%")
            arguments = []
        }

        public init(stringLiteral value: String) { self.init(value) }

        public init(stringInterpolation: StringInterpolation) {
            key = stringInterpolation.key
            arguments = stringInterpolation.arguments
        }

        /// The text that `format`, a translation of the key, makes with the values.
        func resolved(_ format: String, locale: Locale) -> String {
            guard !arguments.isEmpty else { return format.replacingOccurrences(of: "%%", with: "%") }
            return String(format: format, locale: locale, arguments: arguments.map(\.formatted))
        }

        /// How a text with values is written (`Foundation.String.LocalizationValue.StringInterpolation`).
        public struct StringInterpolation: StringInterpolationProtocol {
            var key = ""
            var arguments: [Argument] = []

            public init(literalCapacity: Int, interpolationCount: Int) {
                key.reserveCapacity(literalCapacity + 4 * interpolationCount)
            }

            public mutating func appendLiteral(_ literal: String) {
                key += literal.replacingOccurrences(of: "%", with: "%%")
            }

            private mutating func append(_ specifier: String, _ argument: Argument) {
                key += specifier
                arguments.append(argument)
            }

            public mutating func appendInterpolation(_ string: String) { append("%@", .string(string)) }
            public mutating func appendInterpolation(_ value: Int) { append("%lld", .signed(Int64(value))) }
            public mutating func appendInterpolation(_ value: Int8) { append("%d", .signed(Int64(value))) }
            public mutating func appendInterpolation(_ value: Int16) { append("%d", .signed(Int64(value))) }
            public mutating func appendInterpolation(_ value: Int32) { append("%d", .signed(Int64(value))) }
            public mutating func appendInterpolation(_ value: Int64) { append("%lld", .signed(value)) }
            public mutating func appendInterpolation(_ value: UInt) { append("%llu", .unsigned(UInt64(value))) }
            public mutating func appendInterpolation(_ value: UInt8) { append("%u", .unsigned(UInt64(value))) }
            public mutating func appendInterpolation(_ value: UInt16) { append("%u", .unsigned(UInt64(value))) }
            public mutating func appendInterpolation(_ value: UInt32) { append("%u", .unsigned(UInt64(value))) }
            public mutating func appendInterpolation(_ value: UInt64) { append("%llu", .unsigned(value)) }
            public mutating func appendInterpolation(_ value: Float) { append("%f", .double(Double(value))) }
            public mutating func appendInterpolation(_ value: Double) { append("%lf", .double(value)) }

            /// A value as `formatter` writes it, or as it describes itself.
            public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
                append("%@", .string(formatter?.string(for: subject) ?? subject.description))
            }

            public mutating func appendInterpolation<Subject: ReferenceConvertible>(
                _ subject: Subject, formatter: Formatter? = nil
            ) {
                append("%@", .string(formatter?.string(for: subject) ?? String(describing: subject)))
            }

            /// A value as a format style writes it.
            public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F)
            where F.FormatOutput == String {
                append("%@", .string(format.format(input)))
            }

            /// Another text that knows where it is translated, translated.
            public mutating func appendInterpolation(_ resource: LocalizedStringResource) {
                append("%@", .string(String(localized: resource)))
            }
        }
    }

    /// The translation of `resource` in its table, with its values put in (`Foundation.String.init(localized:)`).
    public init(localized resource: LocalizedStringResource) {
        let format = LocalizedStringResource.lookUp(
            resource.key, default: resource.defaultValue.key, table: resource.table, bundle: resource.bundle.bundle,
            locale: resource.locale)
        self = resource.defaultValue.resolved(format, locale: resource.locale)
    }

    /// The translation of a text whose key is the text itself (`Foundation.String.init(localized:table:bundle:locale:comment:)`).
    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil,
                locale: Locale = .current, comment: StaticString? = nil) {
        let format = LocalizedStringResource.lookUp(keyAndValue.key, default: keyAndValue.key, table: table,
                                                    bundle: bundle ?? .main, locale: locale)
        self = keyAndValue.resolved(format, locale: locale)
    }

    /// The translation of `key`, or `defaultValue` where there is none
    /// (`Foundation.String.init(localized:defaultValue:table:bundle:locale:comment:)`).
    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil,
                locale: Locale = .current, comment: StaticString? = nil) {
        let format = LocalizedStringResource.lookUp("\(key)", default: defaultValue.key, table: table,
                                                    bundle: bundle ?? .main, locale: locale)
        self = defaultValue.resolved(format, locale: locale)
    }
}

/// A text that knows where it is translated: its key, its table and bundle, and the locale to translate it to
/// (`Foundation.LocalizedStringResource`).
public struct LocalizedStringResource: Equatable, Sendable, ExpressibleByStringInterpolation {
    /// Where the table of a text is (`Foundation.LocalizedStringResource.BundleDescription`).
    public enum BundleDescription: Sendable {
        /// The app's own.
        case main
        /// The one a class is in.
        case forClass(AnyClass)
        /// The one at a place on disk.
        case atURL(URL)

        /// Whether both are the same bundle. Apple's is not `Equatable`, so this one is not either.
        func isSame(as other: BundleDescription) -> Bool {
            switch (self, other) {
            case (.main, .main): true
            case let (.forClass(a), .forClass(b)): ObjectIdentifier(a) == ObjectIdentifier(b)
            case let (.atURL(a), .atURL(b)): a == b
            default: false
            }
        }

        var bundle: Bundle {
            switch self {
            case .main: .main
            case .forClass(let type): Bundle(for: type)
            case .atURL(let url): Bundle(url: url) ?? .main
            }
        }
    }

    public let key: String
    public let defaultValue: String.LocalizationValue
    public let table: String?
    public var locale: Locale
    public var bundle: BundleDescription

    public static func == (a: LocalizedStringResource, b: LocalizedStringResource) -> Bool {
        a.key == b.key && a.defaultValue == b.defaultValue && a.table == b.table && a.locale == b.locale
            && a.bundle.isSame(as: b.bundle)
    }

    /// A text whose key is the text itself.
    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current,
                bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.key = keyAndValue.key
        self.defaultValue = keyAndValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
    }

    /// A text with a key of its own, and `defaultValue` where its table has none.
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil,
                locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.key = "\(key)"
        self.defaultValue = defaultValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
    }

    /// A text whose key is the text itself, in the table of a bundle.
    @_disfavoredOverload
    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current,
                bundle: Bundle, comment: StaticString? = nil) {
        self.init(keyAndValue, table: table, locale: locale, bundle: .atURL(bundle.bundleURL), comment: comment)
    }

    /// A text with a key of its own in the table of a bundle, and `defaultValue` where the table has none.
    @_disfavoredOverload
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil,
                locale: Locale = .current, bundle: Bundle, comment: StaticString? = nil) {
        self.init(key, defaultValue: defaultValue, table: table, locale: locale, bundle: .atURL(bundle.bundleURL),
                  comment: comment)
    }

    public init(stringLiteral value: String) { self.init(String.LocalizationValue(value)) }

    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) {
        self.init(String.LocalizationValue(stringInterpolation: stringInterpolation))
    }

    /// `key` in `table` of `bundle`, in the language of `locale` when the bundle has it; `value` where there is none.
    static func lookUp(_ key: String, default value: String, table: String?, bundle: Bundle, locale: Locale) -> String {
        guard !key.isEmpty else { return value }
        var bundle = bundle
        if locale.identifier != Locale.current.identifier {
            let names = [locale.identifier(.bcp47), locale.language.languageCode?.identifier].compactMap { $0 }
            if let path = names.lazy.compactMap({ bundle.path(forResource: $0, ofType: "lproj") }).first,
               let localized = Bundle(path: path) { bundle = localized }
        }
        return bundle.localizedString(forKey: key, value: value, table: table)
    }
}
#endif
