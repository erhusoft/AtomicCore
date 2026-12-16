import AtomicGraph
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

/// A view that displays one or more lines of text (`SwiftUI.Text` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Text: View, Equatable, Sendable {
    public typealias Body = Never

    public indirect enum Storage: Equatable, Sendable {
        case verbatim(String)
        case combined(Text, Text)
    }

    public struct Modifier: Equatable, Sendable {
        public var font: Font?
        public var foregroundColor: Color?
        public var bold: Bool = false
        public var italic: Bool = false

        public init(font: Font? = nil, foregroundColor: Color? = nil, bold: Bool = false, italic: Bool = false) {
            self.font = font
            self.foregroundColor = foregroundColor
            self.bold = bold
            self.italic = italic
        }
    }

    public var storage: Storage
    public var modifiers: [Modifier]

    public init(verbatim content: String) {
        self.storage = .verbatim(content)
        self.modifiers = []
    }

    public init<S: StringProtocol>(_ content: S) {
        self.storage = .verbatim(String(content))
        self.modifiers = []
    }

    public init(_ key: LocalizedStringKey) {
        self.storage = .verbatim(key.key)
        self.modifiers = []
    }

    public init(_ first: Text, _ second: Text) {
        self.storage = .combined(first, second)
        self.modifiers = []
    }

    public static func + (lhs: Text, rhs: Text) -> Text {
        Text(lhs, rhs)
    }

    public var rawString: String {
        switch storage {
        case .verbatim(let str): return str
        case .combined(let t1, let t2): return t1.rawString + t2.rawString
        }
    }

    public var isBold: Bool {
        modifiers.contains(where: { $0.bold })
    }

    public var isItalic: Bool {
        modifiers.contains(where: { $0.italic })
    }

    public var body: Never {
        fatalError("Text.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Text>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        var outputs = _ViewOutputs()

        // Provide layout computer
        let source = view.value
        outputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            let text = source.value
            return LayoutEngineBox { proposal in text.sizeThatFits(proposal: proposal) }
        }

        // Provide display list item with typed content
        outputs[DisplayListOutputKey.self] = makeDisplayListOutput(in: inputs.owner) {
            let textVal = source.value
            return [DisplayListItem(
                frame: LayoutPoint(x: 0, y: 0),
                size: textVal.sizeThatFits(proposal: ProposedLayoutSize.unspecified),
                version: DisplayVersion(value: 1),
                identity: UInt32(truncatingIfNeeded: source.id.rawValue),
                payload: 1,
                content: .text(
                    string: textVal.rawString,
                    fontName: "Segoe UI Variable",
                    fontSize: 16.0,
                    isBold: textVal.isBold,
                    isItalic: textVal.isItalic,
                    colorRed: 0.0,
                    colorGreen: 0.0,
                    colorBlue: 0.0,
                    colorAlpha: 1.0
                )
            )]
        }
        return outputs
    }

    /// Measures this text using the provided measurer and proposed size.
    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        measurer: PlatformTextMeasurer = DefaultTextMeasurer()
    ) -> LayoutSize {
        measurer.size(of: self, proposal: proposal)
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Text>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }

    public func font(_ font: Font?) -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.font = font
        copy.modifiers.append(mod)
        return copy
    }

    public func foregroundColor(_ color: Color?) -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.foregroundColor = color
        copy.modifiers.append(mod)
        return copy
    }

    public func bold() -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.bold = true
        copy.modifiers.append(mod)
        return copy
    }

    public func italic() -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.italic = true
        copy.modifiers.append(mod)
        return copy
    }
}

extension Text {
    /// The truncation mode for text that is too long to fit in the available space (`SwiftUI.Text.TruncationMode`).
    public enum TruncationMode: Hashable, CaseIterable, Sendable {
        case head
        case middle
        case tail
    }

    /// A multi-line rendered layout of text lines and glyph runs (`SwiftUI.Text.Layout`).
    public struct Layout: RandomAccessCollection, Equatable, @unchecked Sendable {
        public struct Line: Equatable, Sendable {
            public var text: String
            public var size: CGSize

            public init(text: String = "", size: CGSize = .zero) {
                self.text = text
                self.size = size
            }
        }

        public var lines: [Line]
        public var isTruncated: Bool

        public init(lines: [Line] = [], isTruncated: Bool = false) {
            self.lines = lines
            self.isTruncated = isTruncated
        }

        public var startIndex: Int { 0 }
        public var endIndex: Int { lines.count }

        public subscript(position: Int) -> Line {
            lines[position]
        }
    }

    /// A style for text lines such as underline or strikethrough (`SwiftUI.Text.LineStyle`).
    public struct LineStyle: Hashable, Sendable {
        public struct Pattern: Hashable, Sendable {
            public static let solid = Pattern(rawValue: 1)
            public static let dot = Pattern(rawValue: 2)
            public static let dash = Pattern(rawValue: 3)
            public static let dashDot = Pattern(rawValue: 4)
            public static let dashDotDot = Pattern(rawValue: 5)

            public let rawValue: Int
            public init(rawValue: Int) {
                self.rawValue = rawValue
            }
        }

        public var pattern: Pattern
        public var color: Color?

        public init(pattern: Pattern = .solid, color: Color? = nil) {
            self.pattern = pattern
            self.color = color
        }

        public static let single = LineStyle(pattern: .solid)
    }
}
