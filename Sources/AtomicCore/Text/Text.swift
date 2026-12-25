import AtomicGraph
import struct AtomicRender.RenderTextGradient
import Foundation
#if os(macOS)
import struct AppKit.NSUnderlineStyle
#endif
import struct AtomicGraphics.CGSize

/// A view that displays one or more lines of text (`SwiftUI.Text` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Text: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public typealias Body = Never

    public indirect enum Storage: Equatable, Sendable {
        case verbatim(String)
        case combined(Text, Text)
    }

    public struct Modifier: Equatable, Sendable {
        public var font: Font?
        /// Whether the font is the one that texts have without any.
        var hasDefaultFont = false
        public var foregroundColor: Color?
        @Boxed var foregroundStyle: AnyShapeStyle?
        /// The gradient of the style, once resolved; the color is then its first one.
        @Boxed var foregroundGradient: RenderTextGradient?
        public var bold: Bool?
        public var italic: Bool?
        /// The weight, which may be that of the font again.
        var weight: Font.Weight??
        /// Whether the text is in bold inside of its weight, and not around it.
        var isBoldInside = false
        /// The design, which may be that of the font again.
        var design: Font.Design??
        /// Whether the design is the font of a fixed width that goes with the text's.
        var isFixedPitch = false
        public var underline: Bool?
        public var strikethrough: Bool?
        public var kerning: Double?
        public var tracking: Double?
        public var monospacedDigit: Bool?
        var backgroundColor: Color?
        var baselineOffset: Double?
        var underlineStyle: LineStyle?
        var strikethroughStyle: LineStyle?
        var width: Font.Width??
        var scale: Scale?
        /// The image in place of this part, which is a single character.
        @Boxed var image: Image?
        /// What is read of this part.
        @Boxed var accessibility: TextAccessibility?
        /// What a program says of this part for its text renderer.
        var attributes: CustomTextAttributes?

        public init(font: Font? = nil, foregroundColor: Color? = nil, bold: Bool = false, italic: Bool = false) {
            self.font = font
            self.foregroundColor = foregroundColor
            self.bold = bold ? true : nil
            self.italic = italic ? true : nil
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
        modifiers.last { $0.bold != nil }?.bold ?? false
    }

    public var isItalic: Bool {
        modifiers.last { $0.italic != nil }?.italic ?? resolvedFont?.traits.isItalic ?? false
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
        let selectionMemory = inputs.rowScope.map { _ in TextSelectionMemory(selection: weakSelection) }
        if let selectionMemory { inputs.rowScope?.memory.add(selectionMemory) }
        let rendering = inputs.textRenderer
        let shownLayout = inputs.wantsTextLayouts ? ShownTextLayout(inputs) : nil
        var outputs = makeNodeOutputs(in: inputs.owner) {
            _ = selectionMemory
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
            if let font = values.controlSize.defaultFont { original = original.settingDefaultFont(font) }
            let text = original.inheriting(font: values._textFont, color: styleInEnvironment.firstColor).styled(in: values)
            let measurer = values.textMeasurer
            let scale = values.displayScale
            let identity = displayIdentity(source.id)
            let font = text.fullFont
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
                    isBold: font.isBold,
                    isItalic: text.isItalic,
                    colorRed: color.red,
                    colorGreen: color.green,
                    colorBlue: color.blue,
                    colorAlpha: color.opacity
                )
            )
            if !redacted {
                drawn.accessibilityLabel = text.accessibilityReading
                drawn.textAccessibility = text.accessibilityTraits
                drawn.textStyle = style
                drawn.textStyle.gradient = styleInEnvironment.textGradient
            }
            let template = drawn
            let ruler = TextRuler(text, measurer: measurer, scale: scale)
            let sizes = LastValue<Double, LayoutSize>()
            let renderer = redacted ? nil : rendering?.current()
            let layouts = LastValue<LayoutSize, Layout>()
            let node = LayoutEngineBox(
                measure: { proposal in
                    guard let renderer else { return ruler.size(proposal) }
                    let size = renderer.sizeThatFits(proposal: proposal, text: TextProxy { ruler.size($0) })
                    return LayoutSize(width: size.width, height: size.height)
                },
                draw: { frame in
                    var size = sizes.value(for: frame.width) {
                        ruler.size(ProposedLayoutSize(width: frame.width, height: nil))
                    }
                    var item = template
                    // With less room than they take, only the lines that have it are shown.
                    if frame.height < size.height - 0.01 {
                        item.textStyle.maxHeight = frame.height
                        size = ruler.size(ProposedLayoutSize(width: frame.width, height: frame.height))
                    }
                    item.frame = frame.origin
                    item.size = size
                    if redacted { item.content = .redactionPlaceholder(size: size, color: color) }
                    let selectionFrame = LayoutRect(origin: frame.origin, size: size)
                    var items = selecting?.items(in: selectionFrame) ?? []
                    /// The text with the shadows of its style.
                    func shadowedText() -> [DisplayListItem] {
                        guard !styleInEnvironment.shadows.isEmpty, !redacted else { return [item] }
                        return shadowed([item], opacity: styleInEnvironment.gradient == nil ? color.opacity : 1, isOpaque: styleInEnvironment.isOpaque,
                                        by: styleInEnvironment.shadows,
                                        in: selectionFrame, reach: font.size / 4, identity: identity) { _ in
                            var stencil = item.stencil
                            stencil.frame = .zero
                            return [stencil]
                        }
                    }
                    guard renderer != nil || shownLayout != nil else { return items + shadowedText() }
                    let area = renderer == nil ? size : frame.size
                    let layout = layouts.value(for: area) {
                        text.layout(in: area, measurer: measurer, gradient: styleInEnvironment.gradient)
                    }
                    shownLayout?.show(layout, at: frame.origin)
                    guard let renderer else { return items + shadowedText() }
                    // The text is still there for whoever reads it.
                    item.isDrawnApart = true
                    items.append(item)
                    var context = GraphicsContext(environment: values)
                    renderer.draw(layout: layout, in: &context)
                    return items + context.finish(at: frame.origin, identity: identity)
                })
            node.spacingSource = .made { .text(ruler.spacing) }
            node.alignmentGuides = [
                VerticalAlignment.firstTextBaseline.guide: {
                    CGFloat(ruler.baselines(in: LayoutSize(width: $0.width, height: $0.height)).first)
                },
                VerticalAlignment._capitalCenter.guide: {
                    CGFloat(ruler.capitalCenter(in: LayoutSize(width: $0.width, height: $0.height)))
                },
                VerticalAlignment.lastTextBaseline.guide: {
                    CGFloat(ruler.baselines(in: LayoutSize(width: $0.width, height: $0.height)).last)
                },
            ]
            return node
        }
        shownLayout?.export(to: &outputs)
        return outputs
    }

    /// The font of this text, with the weight and the design of its modifiers.
    var fullFont: Font.Resolved { modifiers.fullFont }

    /// The font set on this text, if any.
    var resolvedFont: Font? {
        modifiers.last(where: { $0.font != nil })?.font
    }

    /// The color set on this text, if any.
    var resolvedColor: Color? {
        modifiers.last(where: { $0.foregroundColor != nil })?.foregroundColor
    }

    /// This text with `font` where it goes back to the one of texts without any.
    func settingDefaultFont(_ font: Font) -> Text {
        var copy = self
        for index in copy.modifiers.indices where copy.modifiers[index].hasDefaultFont { copy.modifiers[index].font = font }
        if case let .combined(first, second) = storage {
            copy.storage = .combined(first.settingDefaultFont(font), second.settingDefaultFont(font))
        }
        return copy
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
        if proposal.width == 0, proposal.height == 0 { return .zero }
        var size: LayoutSize
        if let lines = paragraph.reservedLines, lines > 1 {
            var filled = self
            filled.storage = .verbatim(String(repeating: "\n", count: lines - 1) + "A")
            filled.paragraph.lineLimit = nil
            let reserved = measurer.size(of: filled, proposal: .unspecified).height
            size = measurer.size(of: self, proposal: ProposedLayoutSize(
                width: proposal.width, height: proposal.height.map { max($0, reserved) }))
            size.height = max(size.height, reserved)
        } else {
            size = measurer.size(of: self, proposal: proposal)
        }
        return Self.wholePixels(size, scale: scale)
    }

    static func wholePixels(_ size: LayoutSize, scale: Double) -> LayoutSize {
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

    // Of two settings of the same kind the one closest to the text wins, as in views.

    /// Sets the font of this text; `nil` is the one texts have without any (`SwiftUI.Text.font(_:)`).
    public func font(_ font: Font?) -> Text {
        with {
            guard $0.font == nil else { return }
            $0.font = font ?? .system(size: Font.defaultSize)
            $0.hasDefaultFont = font == nil
        }
    }

    public func foregroundColor(_ color: Color?) -> Text {
        with { if $0.foregroundStyle == nil, $0.foregroundColor == nil { $0.foregroundColor = color } }
    }

    /// Sets the style used to paint this text.
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text {
        with { modifier in
            guard modifier.foregroundStyle == nil, modifier.foregroundColor == nil else { return }
            let erased = AnyShapeStyle(style)
            modifier.foregroundStyle = erased
            modifier.foregroundColor = erased.color
        }
    }

    /// Emphasizes the text.
    public func bold() -> Text { bold(true) }

    /// Applies or removes bold styling.
    public func bold(_ isActive: Bool) -> Text {
        with {
            guard $0.bold == nil else { return }
            $0.bold = isActive
            $0.isBoldInside = $0.weight == nil
        }
    }

    /// Italicizes the text.
    public func italic() -> Text { italic(true) }

    /// Applies or removes italic styling.
    public func italic(_ isActive: Bool) -> Text { with { if $0.italic == nil { $0.italic = isActive } } }

    private func with(_ change: (inout Modifier) -> Void) -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        change(&mod)
        copy.modifiers.append(mod)
        return copy
    }

    /// Sets the weight of this text's font (`SwiftUI.Text.fontWeight(_:)`).
    public func fontWeight(_ weight: Font.Weight?) -> Text { with { if $0.weight == nil { $0.weight = .some(weight) } } }

    /// Sets the design of this text's font (`SwiftUI.Text.fontDesign(_:)`).
    public func fontDesign(_ design: Font.Design?) -> Text { with { if $0.design == nil { $0.design = .some(design) } } }

    /// Sets the width of this text's letters (`SwiftUI.Text.fontWidth(_:)`).
    public func fontWidth(_ width: Font.Width?) -> Text { with { if $0.width == nil { $0.width = .some(width) } } }

    /// Shows this text in the fixed-width font of its family (`SwiftUI.Text.monospaced(_:)`).
    public func monospaced(_ isActive: Bool = true) -> Text {
        with {
            guard isActive, $0.design == nil else { return }
            $0.design = .monospaced
            $0.isFixedPitch = true
        }
    }

    /// Makes the letters smaller than their lines, for what goes with the main text
    /// (`SwiftUI.Text.textScale(_:isEnabled:)`).
    public func textScale(_ scale: Scale, isEnabled: Bool = true) -> Text {
        isEnabled ? with { if $0.scale == nil { $0.scale = scale } } : self
    }

    /// Underlines this text (`SwiftUI.Text.underline(_:color:)`).
    public func underline(_ isActive: Bool = true, color: Color? = nil) -> Text {
        underline(isActive, pattern: .solid, color: color)
    }

    /// Underlines this text with a pattern (`SwiftUI.Text.underline(_:pattern:color:)`).
    public func underline(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text {
        with {
            guard $0.underline == nil else { return }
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
            guard $0.strikethrough == nil else { return }
            $0.strikethrough = isActive
            $0.strikethroughStyle = pattern == .solid && color == nil ? nil : LineStyle(pattern: pattern, color: color)
        }
    }

    /// Adds `kerning` points after each character (`SwiftUI.Text.kerning(_:)`).
    public func kerning(_ kerning: CGFloat) -> Text { with { if $0.kerning == nil { $0.kerning = Double(kerning) } } }

    /// Adds `tracking` points after each character (`SwiftUI.Text.tracking(_:)`).
    public func tracking(_ tracking: CGFloat) -> Text { with { if $0.tracking == nil { $0.tracking = Double(tracking) } } }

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

extension [Text.Modifier] {
    /// The font these set, the last ones closest to the text.
    var fullFont: Font.Resolved {
        let designed = last { $0.design != nil }
        var font = Font.resolve(last { $0.font != nil }?.font, design: designed?.design ?? nil, isFixedPitch: designed?.isFixedPitch ?? false)
        font.weight = weight(of: font)
        return font
    }

    /// The weight these give `font`.
    func weight(of font: Font.Resolved) -> Font.Weight {
        var isBold = false, isBoldInside = false
        var weight: Font.Weight?
        for modifier in self where modifier.bold != nil || modifier.weight != nil {
            if modifier.isBoldInside, let given = modifier.weight { (weight, isBoldInside) = (given, false) }
            if let bold = modifier.bold { (isBold, isBoldInside) = (bold, true) }
            if !modifier.isBoldInside, let given = modifier.weight { (weight, isBoldInside) = (given, false) }
        }
        return font.weight(isBold: isBold, isLast: isBoldInside, weight)
    }
}
