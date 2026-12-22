import AtomicGraph
import Foundation
#if os(macOS)
import struct AppKit.NSUnderlineStyle
#endif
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
        var underlineStyle: LineStyle?
        var strikethroughStyle: LineStyle?
        var width: Font.Width?
        var scale: Scale?
        /// The image in place of this part, which is a single character.
        var image: Image?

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
    /// What this text shows that is worked out where it is drawn.
    var live: LiveText?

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
        modifiers.reversed().lazy.compactMap { $0.italicOverride ?? ($0.italic ? true : nil) }.first
            ?? resolvedFont?.traits.isItalic ?? false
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
            var original = source.value
            if original.isLive {
                _ = selection.value.ticks
                let now = Date()
                original = original.updating(in: values, at: now)
                if let next = original.nextChange(after: now) { TextClock.wait(until: next, for: weakSelection) }
            }
            let foreground = original.modifiers.last { $0.foregroundStyle != nil || $0.foregroundColor != nil }
            let styleInEnvironment = foreground?.foregroundStyle?.resolved(in: values)
                ?? foreground?.foregroundColor.map { AnyShapeStyle($0.resolved(in: values)) }
                ?? values.foregroundStyle
            let text = original.inheriting(font: values.font, color: styleInEnvironment.color).styled(in: values)
            let measurer = values.textMeasurer
            let scale = values.displayScale
            let identity = displayIdentity(source.id)
            let font = Font.resolve(text.resolvedFont)
            let color = text.resolvedColor ?? Color(red: 0, green: 0, blue: 0)
            let style = text.textStyle
            let redacted = values.obscuresContent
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
            node.spacingSource = .made { .text(measurer.spacing(of: text)) }
            func baselines(_ width: Double, _ height: Double) -> (first: Double, last: Double) {
                TextBaselines.of(text, size: LayoutSize(width: width, height: height), measurer: measurer)
            }
            node.alignmentGuides[VerticalAlignment.firstTextBaseline.guide] = { dimensions in
                baselines(dimensions.width, dimensions.height).first
            }
            node.alignmentGuides[VerticalAlignment._capitalCenter.guide] = { dimensions in
                guard let height = measurer.capHeight(of: text.resolvedFont) else { return dimensions.height / 2 }
                return baselines(dimensions.width, dimensions.height).first - height / 2
            }
            node.alignmentGuides[VerticalAlignment.lastTextBaseline.guide] = { dimensions in
                baselines(dimensions.width, dimensions.height).last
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
        var size = measurer.size(of: self, proposal: proposal)
        if let lines = paragraph.reservedLines, lines > 1 {
            var filled = self
            filled.storage = .verbatim(String(repeating: "\n", count: lines - 1) + "A")
            filled.paragraph.lineLimit = nil
            size.height = max(size.height, measurer.size(of: filled, proposal: ProposedLayoutSize(width: nil, height: nil)).height)
        }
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

    /// Sets the width of this text's letters (`SwiftUI.Text.fontWidth(_:)`).
    public func fontWidth(_ width: Font.Width?) -> Text { with { $0.width = width } }

    /// Shows this text in the fixed-width font of its family (`SwiftUI.Text.monospaced(_:)`).
    public func monospaced(_ isActive: Bool = true) -> Text { with { $0.design = isActive ? .monospaced : nil } }

    /// Makes the letters smaller than their lines, for what goes with the main text
    /// (`SwiftUI.Text.textScale(_:isEnabled:)`).
    public func textScale(_ scale: Scale, isEnabled: Bool = true) -> Text { isEnabled ? with { $0.scale = scale } : self }

    /// Underlines this text (`SwiftUI.Text.underline(_:color:)`).
    public func underline(_ isActive: Bool = true, color: Color? = nil) -> Text {
        underline(isActive, pattern: .solid, color: color)
    }

    /// Underlines this text with a pattern (`SwiftUI.Text.underline(_:pattern:color:)`).
    public func underline(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text {
        with {
            $0.underline = isActive
            $0.underlineStyle = pattern == .solid && color == nil ? nil : LineStyle(pattern: pattern, color: color)
        }
    }

    /// Strikes this text through (`SwiftUI.Text.strikethrough(_:color:)`).
    public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> Text {
        strikethrough(isActive, pattern: .solid, color: color)
    }

    /// Strikes this text through with a pattern (`SwiftUI.Text.strikethrough(_:pattern:color:)`).
    public func strikethrough(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text {
        with {
            $0.strikethrough = isActive
            $0.strikethroughStyle = pattern == .solid && color == nil ? nil : LineStyle(pattern: pattern, color: color)
        }
    }

    /// Adds `kerning` points after each character (`SwiftUI.Text.kerning(_:)`).
    public func kerning(_ kerning: CGFloat) -> Text { with { $0.kerning = Double(kerning) } }

    /// Adds `tracking` points after each character (`SwiftUI.Text.tracking(_:)`).
    public func tracking(_ tracking: CGFloat) -> Text { with { $0.tracking = Double(tracking) } }

    /// Gives all digits the same width (`SwiftUI.Text.monospacedDigit()`).
    public func monospacedDigit() -> Text { with { $0.monospacedDigit = true } }
}

extension Text {
    /// How large the letters of a text are for its font (`SwiftUI.Text.Scale`).
    public struct Scale: Hashable, Sendable {
        private let isSecondary: Bool

        /// The size of the font.
        public static let `default` = Scale(isSecondary: false)
        /// Smaller, for what goes with the main text, such as a unit.
        public static let secondary = Scale(isSecondary: true)
    }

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

        #if os(macOS)
        /// The style an AppKit underline style draws, or `nil` when it draws none.
        public init?(nsUnderlineStyle: NSUnderlineStyle) {
            guard nsUnderlineStyle.rawValue & 0xF != 0 else { return nil }
            let pattern: Pattern = switch nsUnderlineStyle.rawValue & 0x700 {
            case 0x100: .dot
            case 0x200: .dash
            case 0x300: .dashDot
            case 0x400: .dashDotDot
            default: .solid
            }
            self.init(pattern: pattern)
        }
        #endif
    }
}
