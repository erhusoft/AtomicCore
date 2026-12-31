// The markdown of a line of text read into an attributed string, with the inline presentation intents Foundation gives
// it on the Mac: the Foundation of Windows reads no markdown and has no presentation intents.
#if !canImport(Darwin)
import Foundation

/// How a run of a text is shown, as markdown says (`Foundation.InlinePresentationIntent`).
public struct InlinePresentationIntent: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let emphasized = InlinePresentationIntent(rawValue: 1 << 0)
    public static let stronglyEmphasized = InlinePresentationIntent(rawValue: 1 << 1)
    public static let code = InlinePresentationIntent(rawValue: 1 << 2)
    public static let strikethrough = InlinePresentationIntent(rawValue: 1 << 5)
    public static let softBreak = InlinePresentationIntent(rawValue: 1 << 6)
    public static let lineBreak = InlinePresentationIntent(rawValue: 1 << 7)
    public static let inlineHTML = InlinePresentationIntent(rawValue: 1 << 8)
    public static let blockHTML = InlinePresentationIntent(rawValue: 1 << 9)
}

extension AttributeScopes.FoundationAttributes {
    /// The attribute that holds the inline presentation intent of a run
    /// (`Foundation.AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute`).
    public enum InlinePresentationIntentAttribute: CodableAttributedStringKey {
        public typealias Value = InlinePresentationIntent
        public static let name = "NSInlinePresentationIntent"
    }
}

extension AttributeScopes {
    /// The attributes the Foundation of Windows lacks; on the Mac they are among `FoundationAttributes`.
    public struct FoundationAdditionsAttributes: AttributeScope {
        public let inlinePresentationIntent: AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute
    }
}

extension AttributeDynamicLookup {
    /// `run.inlinePresentationIntent` and the like, as on the Mac.
    public subscript<T: AttributedStringKey>(
        dynamicMember keyPath: KeyPath<AttributeScopes.FoundationAdditionsAttributes, T>
    ) -> T {
        self[T.self]
    }
}

extension AttributedString {
    /// How markdown is read (`Foundation.AttributedString.MarkdownParsingOptions`).
    public struct MarkdownParsingOptions: Hashable, Sendable {
        /// Which markdown is read.
        public enum InterpretedSyntax: Hashable, Sendable {
            /// Blocks and inline syntax. Here only the inline syntax is read, as with `inlineOnly`.
            case full
            /// The inline syntax, with the whitespace collapsed as markdown does.
            case inlineOnly
            /// The inline syntax, with the whitespace as it is.
            case inlineOnlyPreservingWhitespace
        }

        /// What is done with markdown that cannot be read. This reader reads every text, so neither ever throws.
        public enum FailurePolicy: Hashable, Sendable {
            case throwError
            case returnPartiallyParsedIfPossible
        }

        public var allowsExtendedAttributes: Bool
        public var interpretedSyntax: InterpretedSyntax
        public var failurePolicy: FailurePolicy
        public var languageCode: String?
        public var appliesSourcePositionAttributes: Bool

        public init(allowsExtendedAttributes: Bool = false, interpretedSyntax: InterpretedSyntax = .full,
                    failurePolicy: FailurePolicy = .throwError, languageCode: String? = nil,
                    appliesSourcePositionAttributes: Bool = false) {
            self.allowsExtendedAttributes = allowsExtendedAttributes
            self.interpretedSyntax = interpretedSyntax
            self.failurePolicy = failurePolicy
            self.languageCode = languageCode
            self.appliesSourcePositionAttributes = appliesSourcePositionAttributes
        }
    }

    /// `markdown` read: emphasis, strong emphasis, code, strikethrough and links, as CommonMark and GitHub read them
    /// (`Foundation.AttributedString.init(markdown:options:baseURL:)`). Blocks are not read.
    public init(markdown: String, options: MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws {
        var text = markdown
        if options.interpretedSyntax != .inlineOnlyPreservingWhitespace {
            text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        self.init()
        for node in InlineMarkdown(text, baseURL: baseURL).nodes where !node.text.isEmpty {
            var part = AttributedString(node.text)
            if !node.intent.isEmpty { part[AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute.self] = node.intent }
            if let link = node.link { part.link = link }
            append(part)
        }
    }
}

/// Reads the inline syntax of markdown into pieces of text, each with how it is shown.
struct InlineMarkdown {
    struct Node {
        var text: String
        var intent: InlinePresentationIntent = []
        var link: URL?
        /// A run of `*`, `_` or `~` that may open or close emphasis, while it is not yet matched.
        var delimiter: Delimiter?
        /// A `[` that may begin a link.
        var bracket: Bool = false
    }

    struct Delimiter {
        let character: Character
        var count: Int
        let original: Int
        let canOpen: Bool
        let canClose: Bool
    }

    private(set) var nodes: [Node] = []
    private let baseURL: URL?

    init(_ text: String, baseURL: URL?) {
        self.baseURL = baseURL
        read(Array(text))
        processEmphasis(above: -1)
        for index in nodes.indices where nodes[index].delimiter != nil || nodes[index].bracket {
            nodes[index].delimiter = nil
            nodes[index].bracket = false
        }
    }

    private static func isPunctuation(_ c: Character?) -> Bool {
        guard let c else { return false }
        return c.isPunctuation || c.isSymbol
    }

    private static func isWhitespace(_ c: Character?) -> Bool {
        guard let c else { return true }
        return c.isWhitespace
    }

    private mutating func appendText(_ string: String) {
        if let last = nodes.last, last.delimiter == nil, !last.bracket, last.intent.isEmpty, last.link == nil {
            nodes[nodes.count - 1].text += string
        } else {
            nodes.append(Node(text: string))
        }
    }

    private mutating func read(_ c: [Character]) {
        var i = 0
        while i < c.count {
            let ch = c[i]
            switch ch {
            case "\\" where i + 1 < c.count && c[i + 1].isASCII && Self.isPunctuation(c[i + 1]):
                appendText(String(c[i + 1]))
                i += 2
            case "`":
                var run = 0
                while i + run < c.count, c[i + run] == "`" { run += 1 }
                if let end = closingBackticks(c, from: i + run, count: run) {
                    var code = String(c[(i + run)..<end]).replacingOccurrences(of: "\n", with: " ")
                    if code.count >= 2, code.first == " ", code.last == " ", code.contains(where: { $0 != " " }) {
                        code = String(code.dropFirst().dropLast())
                    }
                    nodes.append(Node(text: code, intent: .code))
                    i = end + run
                } else {
                    appendText(String(repeating: "`", count: run))
                    i += run
                }
            case "*", "_", "~":
                var run = 0
                while i + run < c.count, c[i + run] == ch { run += 1 }
                let before: Character? = i > 0 ? c[i - 1] : nil
                let after: Character? = i + run < c.count ? c[i + run] : nil
                let left = !Self.isWhitespace(after)
                    && (!Self.isPunctuation(after) || Self.isWhitespace(before) || Self.isPunctuation(before))
                let right = !Self.isWhitespace(before)
                    && (!Self.isPunctuation(before) || Self.isWhitespace(after) || Self.isPunctuation(after))
                let canOpen: Bool, canClose: Bool
                if ch == "_" {
                    canOpen = left && (!right || Self.isPunctuation(before))
                    canClose = right && (!left || Self.isPunctuation(after))
                } else {
                    canOpen = left
                    canClose = right
                }
                let usable = ch != "~" || run <= 2
                nodes.append(Node(text: String(repeating: ch, count: run),
                                  delimiter: usable ? Delimiter(character: ch, count: run, original: run,
                                                                canOpen: canOpen, canClose: canClose) : nil))
                i += run
            case "[":
                nodes.append(Node(text: "[", bracket: true))
                i += 1
            case "]":
                i = closeBracket(c, at: i)
            default:
                appendText(String(ch))
                i += 1
            }
        }
    }

    private func closingBackticks(_ c: [Character], from start: Int, count: Int) -> Int? {
        var j = start
        while j < c.count {
            if c[j] == "`" {
                var run = 0
                while j + run < c.count, c[j + run] == "`" { run += 1 }
                if run == count { return j }
                j += run
            } else {
                j += 1
            }
        }
        return nil
    }

    /// At a `]`: a link when a `[` is open and `(destination)` follows, or else the bracket as it is.
    private mutating func closeBracket(_ c: [Character], at i: Int) -> Int {
        guard let opener = nodes.lastIndex(where: { $0.bracket }), i + 1 < c.count, c[i + 1] == "(" else {
            appendText("]")
            return i + 1
        }
        var j = i + 2
        while j < c.count, c[j] == " " { j += 1 }
        var destination = ""
        var depth = 0
        while j < c.count {
            let ch = c[j]
            if ch == "\\", j + 1 < c.count, Self.isPunctuation(c[j + 1]) { destination.append(c[j + 1]); j += 2; continue }
            if ch == "(" { depth += 1 } else if ch == ")" { if depth == 0 { break }; depth -= 1 }
            if ch.isWhitespace { break }
            destination.append(ch)
            j += 1
        }
        // A title after the destination, in quotes, is read and left out.
        while j < c.count, c[j] == " " { j += 1 }
        if j < c.count, c[j] == "\"" || c[j] == "'" {
            let quote = c[j]
            j += 1
            while j < c.count, c[j] != quote { j += 1 }
            j += 1
            while j < c.count, c[j] == " " { j += 1 }
        }
        guard j < c.count, c[j] == ")", let url = URL(string: destination, relativeTo: baseURL) else {
            nodes[opener].bracket = false
            appendText("]")
            return i + 1
        }
        processEmphasis(above: opener)
        nodes[opener].bracket = false
        nodes[opener].text = ""
        // Foundation on the Mac keeps no intent of what is inside a link, code included; the emphasis around it stays.
        for index in (opener + 1)..<nodes.count where nodes[index].link == nil {
            nodes[index].link = url.baseURL == nil ? url : url.absoluteURL
            nodes[index].intent = []
        }
        // There are no links in links.
        for index in 0..<opener where nodes[index].bracket {
            nodes[index].bracket = false
        }
        return j + 1
    }

    /// Matches the delimiters after `bottom` into emphasis, strong emphasis and strikethrough, as CommonMark does.
    private mutating func processEmphasis(above bottom: Int) {
        var closer = bottom + 1
        while closer < nodes.count {
            guard let close = nodes[closer].delimiter, close.canClose else { closer += 1; continue }
            var opener = closer - 1
            var found: Int?
            while opener > bottom {
                if let open = nodes[opener].delimiter, open.character == close.character, open.canOpen {
                    let oddMatch = (open.canClose || close.canOpen) && (open.original + close.original) % 3 == 0
                        && !(open.original % 3 == 0 && close.original % 3 == 0)
                    let tildes = close.character == "~" && open.count != close.count
                    if !(oddMatch && close.character != "~") && !tildes { found = opener; break }
                }
                opener -= 1
            }
            guard let openIndex = found, var open = nodes[openIndex].delimiter, var shut = nodes[closer].delimiter else {
                closer += 1
                continue
            }
            let used: Int
            let intent: InlinePresentationIntent
            if close.character == "~" {
                used = open.count
                intent = .strikethrough
            } else {
                used = open.count >= 2 && shut.count >= 2 ? 2 : 1
                intent = used == 2 ? .stronglyEmphasized : .emphasized
            }
            for index in (openIndex + 1)..<closer {
                nodes[index].intent.formUnion(intent)
                // Delimiters between them are left as text.
                nodes[index].delimiter = nil
            }
            open.count -= used
            shut.count -= used
            nodes[openIndex].text = String(repeating: open.character, count: open.count)
            nodes[openIndex].delimiter = open.count > 0 ? open : nil
            nodes[closer].text = String(repeating: shut.character, count: shut.count)
            nodes[closer].delimiter = shut.count > 0 ? shut : nil
            if shut.count == 0 { closer += 1 }
        }
    }
}
#endif
