import AtomicGraph
import Foundation
import struct AtomicGraphics.CGSize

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
        var foregroundStyle: AnyShapeStyle?
        public var bold: Bool = false
        public var italic: Bool = false
        var boldOverride: Bool?
        var italicOverride: Bool?
        public var weight: Font.Weight?
        public var design: Font.Design?
        public var underline: Bool?
        public var strikethrough: Bool?
        public var kerning: Double?
        public var tracking: Double?
        public var monospacedDigit: Bool?
        var backgroundColor: Color?
        var baselineOffset: Double?

        public init(font: Font? = nil, foregroundColor: Color? = nil, bold: Bool = false, italic: Bool = false) {
            self.font = font
            self.foregroundColor = foregroundColor
            self.bold = bold
            self.italic = italic
        }
    }

    /// The case text is shown in (`SwiftUI.Text.Case`).
    public enum Case: Hashable, Sendable {
        case uppercase
        case lowercase
    }

    public var storage: Storage
    public var modifiers: [Modifier]
    /// How the lines are set, from the text's surroundings.
    var paragraph = _TextParagraph()
    /// The date this text shows, formatted again where it is drawn.
    var date: _TextDate?

    public init(verbatim content: String) {
        self.storage = .verbatim(content)
        self.modifiers = []
    }

    /// A literal goes to the localized key instead, as in SwiftUI, so that its markdown is drawn.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ content: S) {
        self.storage = .verbatim(String(content))
        self.modifiers = []
    }

    public init(_ key: LocalizedStringKey) {
        if let styled = Text.markdown(key.key) {
            self = styled
            return
        }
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
        modifiers.reversed().lazy.compactMap { $0.boldOverride ?? ($0.bold ? true : nil) }.first ?? false
    }

    public var isItalic: Bool {
        modifiers.reversed().lazy.compactMap { $0.italicOverride ?? ($0.italic ? true : nil) }.first ?? false
    }

    public var body: Never {
        fatalError("Text.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Text>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        let selection = inputs.owner.apply { Attribute(value: StaticTextSelection()) }
        let weakSelection = WeakAttribute(selection)
        return makeNodeOutputs(in: inputs.owner) {
            let values = environment.value
            let original = source.value
            let foreground = original.modifiers.last { $0.foregroundStyle != nil || $0.foregroundColor != nil }
            let styleInEnvironment = foreground?.foregroundStyle?.inheriting(values.foregroundStyle)
                ?? foreground?.foregroundColor.map(AnyShapeStyle.init)
                ?? values.foregroundStyle
            let text = original.inheriting(font: values.font, color: styleInEnvironment.color).styled(in: values)
            let measurer = values.textMeasurer
            let scale = values.displayScale
            let identity = displayIdentity(source.id)
            let font = Font.resolve(text.resolvedFont)
            let color = text.resolvedColor ?? Color(red: 0, green: 0, blue: 0)
            let style = text.textStyle
            let redacted = values.redactionReasons.obscuresContent
            let selecting: SelectableTextDrawing?
            if !redacted, values.isEnabled, values.textSelectability?.allowsSelection == true {
                selecting = SelectableTextDrawing(text: text, measurer: measurer,
                    selectionColor: _ControlPalette(values.colorScheme).selection,
                    state: selection.value, location: weakSelection, identity: UInt64(source.id.rawValue))
            } else {
                selecting = nil
            }
            // The same wherever it is drawn, so that drawing it again only changes its place.
            var drawn = DisplayListItem(
                frame: LayoutPoint(x: 0, y: 0),
                size: .zero,
                version: DisplayVersion(value: 1),
                identity: identity,
                payload: 1,
                content: .text(
                    string: text.displayString,
                    fontName: font.name,
                    fontSize: font.size,
                    isBold: text.isBold || font.isBold,
                    isItalic: text.isItalic,
                    colorRed: color.red,
                    colorGreen: color.green,
                    colorBlue: color.blue,
                    colorAlpha: color.opacity
                )
            )
            if !redacted {
                drawn.textStyle = style
                drawn.foregroundGradient = styleInEnvironment.gradient
            }
            let template = drawn
            let sizes = LastValue<Double, LayoutSize>()
            let node = LayoutEngineBox(
                measure: { proposal in text.sizeThatFits(proposal: proposal, measurer: measurer, scale: scale) },
                draw: { frame in
                    let size = sizes.value(for: frame.width) {
                        text.sizeThatFits(proposal: ProposedLayoutSize(width: frame.width, height: nil),
                                          measurer: measurer, scale: scale)
                    }
                    var item = template
                    item.frame = frame.origin
                    item.size = size
                    if redacted { item.content = .redactionPlaceholder(size: size, color: color) }
                    let selectionFrame = LayoutRect(origin: frame.origin, size: size)
                    return (selecting?.items(in: selectionFrame) ?? []) + [item]
                })
            node.alignmentGuides[VerticalAlignment.firstTextBaseline.guide] = { dimensions in
                TextBaselines.first(fontSize: font.size, height: dimensions.height)
            }
            node.alignmentGuides[VerticalAlignment.lastTextBaseline.guide] = { dimensions in
                TextBaselines.last(fontSize: font.size, height: dimensions.height)
            }
            return node
        }
    }

    /// The font set on this text, if any.
    var resolvedFont: Font? {
        modifiers.last(where: { $0.font != nil })?.font
    }

    /// The color set on this text, if any.
    var resolvedColor: Color? {
        modifiers.last(where: { $0.foregroundColor != nil })?.foregroundColor
    }

    /// This text with the font and color of its surroundings, which its own modifiers override.
    func inheriting(font: Font?, color: Color?) -> Text {
        var copy = self
        copy.modifiers.insert(Modifier(font: font, foregroundColor: color), at: 0)
        return copy
    }

    /// Measures this text using the provided measurer and proposed size. The size takes whole pixels, `scale` to a
    /// point, so that the text is never drawn across one.
    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        measurer: PlatformTextMeasurer = DefaultTextMeasurer(),
        scale: Double = 1
    ) -> LayoutSize {
        let size = measurer.size(of: self, proposal: proposal)
        let scale = scale > 0 && scale.isFinite ? scale : 1
        return LayoutSize(width: (size.width * scale).rounded(.up) / scale,
                          height: (size.height * scale).rounded(.up) / scale)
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
        mod.foregroundStyle = nil
        copy.modifiers.append(mod)
        return copy
    }

    /// Sets the style used to paint this text.
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text {
        with { modifier in
            let erased = AnyShapeStyle(style)
            modifier.foregroundStyle = erased
            modifier.foregroundColor = erased.color
        }
    }

    /// Emphasizes the text.
    public func bold() -> Text { bold(true) }

    /// Applies or removes bold styling.
    public func bold(_ isActive: Bool) -> Text {
        with { modifier in
            modifier.bold = isActive
            modifier.boldOverride = isActive
        }
    }

    /// Italicizes the text.
    public func italic() -> Text { italic(true) }

    /// Applies or removes italic styling.
    public func italic(_ isActive: Bool) -> Text {
        with { modifier in
            modifier.italic = isActive
            modifier.italicOverride = isActive
        }
    }

    private func with(_ change: (inout Modifier) -> Void) -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        change(&mod)
        copy.modifiers.append(mod)
        return copy
    }

    /// Sets the weight of this text's font (`SwiftUI.Text.fontWeight(_:)`).
    public func fontWeight(_ weight: Font.Weight?) -> Text { with { $0.weight = weight } }

    /// Sets the design of this text's font (`SwiftUI.Text.fontDesign(_:)`).
    public func fontDesign(_ design: Font.Design?) -> Text { with { $0.design = design } }

    /// Underlines this text (`SwiftUI.Text.underline(_:color:)`; the color is the text's).
    public func underline(_ isActive: Bool = true, color: Color? = nil) -> Text { with { $0.underline = isActive } }

    /// Strikes this text through (`SwiftUI.Text.strikethrough(_:color:)`; the color is the text's).
    public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> Text {
        with { $0.strikethrough = isActive }
    }

    /// Adds `kerning` points after each character (`SwiftUI.Text.kerning(_:)`).
    public func kerning(_ kerning: CGFloat) -> Text { with { $0.kerning = Double(kerning) } }

    /// Adds `tracking` points after each character (`SwiftUI.Text.tracking(_:)`).
    public func tracking(_ tracking: CGFloat) -> Text { with { $0.tracking = Double(tracking) } }

    /// Gives all digits the same width (`SwiftUI.Text.monospacedDigit()`).
    public func monospacedDigit() -> Text { with { $0.monospacedDigit = true } }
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
            private var graphicsSize: AtomicGraphics.CGSize

            public var size: AtomicGraphics.CGSize.PlatformValue {
                get { graphicsSize.platformValue }
                set { graphicsSize = .init(platformValue: newValue) }
            }

            public init(text: String = "", size: AtomicGraphics.CGSize.PlatformValue = .zero) {
                self.text = text
                graphicsSize = .init(platformValue: size)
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
