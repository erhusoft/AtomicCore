import Foundation
import AtomicRender

// MARK: - Parts of a text with styles of their own

extension Text {
    /// The texts this one is made of, in order, each with the modifiers of the texts between it and this one, its own
    /// last. This text's own modifiers are not among them: they apply to all.
    var segments: [(string: String, modifiers: [Modifier])] {
        guard case let .combined(first, second) = storage else { return [] }
        var result: [(String, [Modifier])] = []
        var pending: [(Text, [Modifier])] = [(second, []), (first, [])]
        while let (text, outer) = pending.popLast() {
            let modifiers = outer + text.modifiers
            switch text.storage {
            case .verbatim(let string):
                result.append((string, modifiers))
            case let .combined(first, second):
                pending.append((second, modifiers))
                pending.append((first, modifiers))
            }
        }
        return result
    }

    /// The parts of the text set differently from the rest, measured in the string the text shows.
    var runs: [RenderTextRun] {
        var location = 0
        var result: [RenderTextRun] = []
        // The parts are raised by themselves: a line is as tall as they need.
        let raised = self.modifiers.last { $0.baselineOffset != nil }?.baselineOffset ?? 0
        if case .verbatim = storage, raised != 0 {
            return [RenderTextRun(location: 0, length: (displayString as NSString).length, baselineOffset: raised)]
        }
        for (string, modifiers) in segments {
            let shown: String = switch paragraph.textCase {
            case .uppercase?: string.uppercased()
            case .lowercase?: string.lowercased()
            case nil: string
            }
            let length = (shown as NSString).length
            if let run = Self.run(location: location, length: length, modifiers: modifiers, surrounding: self.modifiers, raised: raised) {
                result.append(run)
            }
            location += length
        }
        return result
    }

    /// The run of a part with `modifiers`, or `nil` when they change nothing.
    private static func run(location: Int, length: Int, modifiers: [Modifier], surrounding: [Modifier],
                            raised: Double) -> RenderTextRun? {
        func last<V>(_ value: (Modifier) -> V?) -> V? { modifiers.reversed().lazy.compactMap(value).first }
        var run = RenderTextRun(location: location, length: length)
        var changed = false
        let setsFont = modifiers.contains { $0.font != nil }
        let setsDesign = modifiers.contains { $0.design != nil }, setsWeight = modifiers.contains { $0.bold != nil || $0.weight != nil }
        var size: Double?
        if setsFont || setsDesign || setsWeight {
            let font = (surrounding + modifiers).fullFont
            size = font.size
            if setsFont || setsDesign {
                run.fontName = font.name
                run.fontSize = font.size
                run.design = font.design.rendered
                run.style = font.textStyle?.rendered
                if font.monospacedDigit { run.monospacedDigit = true }
                if font.isItalic { run.isItalic = true }
            }
            run.weight = font.weight.value
            changed = true
        }
        if let image = last({ $0.image }) {
            run.image = image.inText(pointSize: size ?? surrounding.fullFont.size)
            changed = true
        }
        if let digits = last({ $0.monospacedDigit }) {
            run.monospacedDigit = digits
            changed = true
        }
        if let italic = last({ $0.italic }) {
            run.isItalic = italic
            changed = true
        }
        if let width = (last { $0.width } ?? nil) ?? (setsFont ? (surrounding + modifiers).last { $0.font != nil }?.font?.traits.width : nil) {
            run.width = Double(width.value)
            changed = true
        }
        var spacing = 0.0
        if last({ $0.scale }) == .secondary {
            let font = (surrounding + modifiers).fullFont
            let secondary = Text.secondary(size: font.size, weight: font.weight.value)
            (run.fontSize, run.weight, run.lineFontSize, spacing) = (secondary.size, secondary.weight, font.size, secondary.spacing)
            changed = true
        }
        if let color = last({ $0.foregroundColor }) {
            run.gradient = modifiers.last { $0.foregroundColor != nil }?.foregroundGradient
            run.color = RenderColor(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
            changed = true
        }
        if let color = last({ $0.backgroundColor }) {
            run.background = RenderColor(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
            changed = true
        }
        if let underline = last({ $0.underline }) {
            run.isUnderlined = underline
            run.underlineStyle = last { $0.underlineStyle }?.rendered
            changed = true
        }
        if let strikethrough = last({ $0.strikethrough }) {
            run.isStrikethrough = strikethrough
            run.strikethroughStyle = last { $0.strikethroughStyle }?.rendered
            changed = true
        }
        if last({ $0.kerning }) != nil || last({ $0.tracking }) != nil {
            let all = surrounding + modifiers
            run.kerning = all.last { $0.tracking != nil }?.tracking ?? all.last { $0.kerning != nil }?.kerning
            changed = true
        }
        if spacing != 0 { run.kerning = (run.kerning ?? surrounding.last { $0.tracking ?? $0.kerning != nil }.map { $0.tracking ?? $0.kerning! } ?? 0) + spacing }
        let offset = last { $0.baselineOffset } ?? raised
        if offset != 0 {
            run.baselineOffset = offset
            changed = true
        }
        if let attributes = modifiers.customAttributes {
            run.tag = .init(AnyHashable(attributes))
            changed = true
        }
        return changed ? run : nil
    }

    /// Raises the text by `offset` points above its line, or lowers it when negative (`SwiftUI.Text.baselineOffset(_:)`).
    public func baselineOffset(_ offset: CGFloat) -> Text {
        var copy = self
        var modifier = copy.modifiers.popLast() ?? Modifier()
        if modifier.baselineOffset == nil { modifier.baselineOffset = Double(offset) }
        copy.modifiers.append(modifier)
        return copy
    }
}

extension Text {
    /// An image in a line of text (`SwiftUI.Text.init(_:)` for `Image`). A symbol takes the font and the color of the text.
    public init(_ image: Image) {
        var part = Text(verbatim: "\u{FFFC}")
        var modifier = Modifier()
        modifier.image = image
        part.modifiers = [modifier]
        self.init(part, Text(verbatim: ""))
    }
}

extension Image {
    /// What is drawn for this image among letters of `pointSize`.
    func inText(pointSize: Double) -> RenderTextRun.Image {
        let scale = givenScale == .small ? 0.8 : givenScale == .large ? 1.25 : 1
        switch storage {
        case .system(let name):
            let mode: RenderSymbolMode = switch givenSymbolMode {
            case .hierarchical?: .hierarchical
            case .multicolor?: .multicolor
            default: .monochrome
            }
            var image = RenderTextRun.Image(source: .systemSymbol(name, pointSize: pointSize * scale, tint: nil, mode: mode))
            image.scale = surroundings.scale
            image.isDark = surroundings.isDark
            return image
        case let .named(name, bundle):
            return .init(source: .named(name, bundlePath: bundle.flatMap {
                Bundle(identifier: $0)?.bundlePath ?? Bundle(path: $0)?.bundlePath
            }))
        case .loaded(let image):
            return .init(source: image.bitmap.map { .bitmap($0) } ?? .encoded(image.data),
                         width: image.width, height: image.height)
        }
    }
}

extension Text {
    /// The size and the weight of letters of secondary scale, and the space between them: smaller, and heavier so that
    /// they look as strong as those they go with.
    static func secondary(size: Double, weight: Double) -> (size: Double, weight: Double, spacing: Double) {
        let steps: [(Double, Double)] = [(9, 7.25), (10, 8.05), (12, 9.6), (13, 10.35), (15, 11.75), (17, 13.3), (20, 15.7),
                                         (22, 16.9), (26, 19.3), (34, 23.35), (40, 25.95), (60, 31.55)]
        let heavier = min(900, weight + (size < 19 ? 200 : 100)), spacing = size * (size < 19 ? 0.0135 : 0.008)
        guard let upper = steps.first(where: { $0.0 >= size }) else { return (size * 31.55 / 60, heavier, spacing) }
        guard let lower = steps.last(where: { $0.0 < size }) else { return (size * 7.25 / 9, heavier, spacing) }
        return (lower.1 + (upper.1 - lower.1) * (size - lower.0) / (upper.0 - lower.0), heavier, spacing)
    }
}

extension Text.LineStyle {
    var rendered: RenderText.LineStyle {
        let pattern: RenderText.LineStyle.Pattern = switch pattern {
        case .dot: .dot
        case .dash: .dash
        case .dashDot: .dashDot
        case .dashDotDot: .dashDotDot
        default: .solid
        }
        return RenderText.LineStyle(pattern: pattern, color: color.map {
            RenderColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: $0.opacity)
        })
    }
}

// MARK: - Attributed strings

extension AttributeScopes {
    /// The attributes of an attributed string that `Text` draws (`SwiftUI.AttributeScopes.SwiftUIAttributes`).
    public struct SwiftUIAttributes: AttributeScope {
        public let font: FontAttribute
        public let foregroundColor: ForegroundColorAttribute
        public let backgroundColor: BackgroundColorAttribute
        public let strikethroughStyle: StrikethroughStyleAttribute
        public let underlineStyle: UnderlineStyleAttribute
        public let kern: KerningAttribute
        public let tracking: TrackingAttribute
        public let baselineOffset: BaselineOffsetAttribute
        public let adaptiveImageGlyph: AdaptiveImageGlyphAttribute
        public let foundation: FoundationAttributes

        /// The font of the characters.
        public enum FontAttribute: AttributedStringKey {
            public typealias Value = Font
            public static let name = "SwiftUI.Font"
        }

        /// The color of the characters.
        public enum ForegroundColorAttribute: AttributedStringKey {
            public typealias Value = Color
            public static let name = "SwiftUI.ForegroundColor"
        }

        /// The color behind the characters.
        public enum BackgroundColorAttribute: AttributedStringKey {
            public typealias Value = Color
            public static let name = "SwiftUI.BackgroundColor"
        }

        /// A line through the characters.
        public enum StrikethroughStyleAttribute: AttributedStringKey {
            public typealias Value = Text.LineStyle
            public static let name = "SwiftUI.StrikethroughStyle"
        }

        /// A line below the characters.
        public enum UnderlineStyleAttribute: AttributedStringKey {
            public typealias Value = Text.LineStyle
            public static let name = "SwiftUI.UnderlineStyle"
        }

        /// Extra space after each character, in points.
        public enum KerningAttribute: AttributedStringKey {
            public typealias Value = CGFloat
            public static let name = "SwiftUI.Kern"
        }

        /// Extra space after each character, in points.
        public enum TrackingAttribute: AttributedStringKey {
            public typealias Value = CGFloat
            public static let name = "SwiftUI.Tracking"
        }

        /// How far the characters are raised above the line, in points.
        public enum BaselineOffsetAttribute: AttributedStringKey {
            public typealias Value = CGFloat
            public static let name = "SwiftUI.BaselineOffset"
        }

        /// An image that stands in the text like a character. The data of its image is kept, not drawn.
        public enum AdaptiveImageGlyphAttribute: AttributedStringKey {
            public typealias Value = Data
            public static let name = "SwiftUI.AdaptiveImageGlyph"
        }
    }

    /// The attributes that `Text` draws (`SwiftUI.AttributeScopes.swiftUI`).
    public var swiftUI: SwiftUIAttributes.Type { SwiftUIAttributes.self }
}

extension AttributeDynamicLookup {
    /// Reads and writes the attributes `Text` draws by name, such as `string.foregroundColor = .red`.
    public subscript<T: AttributedStringKey>(
        dynamicMember keyPath: KeyPath<AttributeScopes.SwiftUIAttributes, T>
    ) -> T {
        self[T.self]
    }
}

public typealias BackgroundColorAttribute = AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute
public typealias AdaptiveImageGlyphAttribute = AttributeScopes.SwiftUIAttributes.AdaptiveImageGlyphAttribute
public typealias FontAttribute = AttributeScopes.SwiftUIAttributes.FontAttribute
public typealias ForegroundColorAttribute = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
public typealias StrikethroughStyleAttribute = AttributeScopes.SwiftUIAttributes.StrikethroughStyleAttribute
public typealias UnderlineStyleAttribute = AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute

extension Text {
    /// A text that shows `attributedContent` with the fonts, colors and lines of its runs
    /// (`SwiftUI.Text.init(_:)` for `AttributedString`). Bold, italic, code and strikethrough presentation intents, as
    /// markdown gives them, are drawn too.
    @_disfavoredOverload
    public init(_ attributedContent: AttributedString) {
        let parts = attributedContent.runs.map {
            Text.part(String(attributedContent[$0.range].characters), $0.attributes)
        }
        guard var whole = parts.first else {
            self.init(verbatim: "")
            return
        }
        for part in parts.dropFirst() { whole = whole + part }
        // A single part keeps its look as a part, so that it is drawn as a run like the rest.
        self = parts.count == 1 ? Text(whole, Text(verbatim: "")) : whole
    }

    /// `string` with the look of `swiftUI`.
    static func part(_ string: String, _ swiftUI: AttributeContainer) -> Text {
        var modifier = Modifier()
        modifier.font = swiftUI[AttributeScopes.SwiftUIAttributes.FontAttribute.self]
        modifier.foregroundColor = swiftUI[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        modifier.backgroundColor = swiftUI[AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute.self]
        if let style = swiftUI[AttributeScopes.SwiftUIAttributes.StrikethroughStyleAttribute.self] {
            modifier.strikethrough = true
            if style != .single { modifier.strikethroughStyle = style }
        }
        if let style = swiftUI[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] {
            modifier.underline = true
            if style != .single { modifier.underlineStyle = style }
        }
        modifier.kerning = swiftUI[AttributeScopes.SwiftUIAttributes.KerningAttribute.self].map { Double($0) }
        modifier.tracking = swiftUI[AttributeScopes.SwiftUIAttributes.TrackingAttribute.self].map { Double($0) }
        modifier.baselineOffset = swiftUI[AttributeScopes.SwiftUIAttributes.BaselineOffsetAttribute.self]
            .map { Double($0) }
        #if canImport(Darwin)
        if let intent = swiftUI.inlinePresentationIntent {
            if intent.contains(.stronglyEmphasized) { modifier.bold = true }
            if intent.contains(.emphasized) { modifier.italic = true }
            if intent.contains(.strikethrough) { modifier.strikethrough = true }
            if intent.contains(.code) { modifier.design = .monospaced }
        }
        #endif
        var part = Text(verbatim: string)
        if modifier != Modifier() { part.modifiers = [modifier] }
        return part
    }

    /// The text of `key`, with the bold, italic, code and strikethrough of its markdown drawn, as `Text` does with a
    /// string literal. Without markdown in it, or where Foundation cannot read markdown, the key is shown as it is.
    static func markdown(_ key: String) -> Text? {
        #if canImport(Darwin)
        guard mayHaveMarkdown(key),
              let parsed = try? AttributedString(
                markdown: key,
                options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)),
              parsed.runs.contains(where: { $0.inlinePresentationIntent != nil }) else { return nil }
        return Text(parsed)
        #else
        return nil
        #endif
    }
}
