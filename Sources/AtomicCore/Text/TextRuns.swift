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
        let surrounding = Font.resolve(resolvedFont)
        for (string, modifiers) in segments {
            let shown: String = switch paragraph.textCase {
            case .uppercase?: string.uppercased()
            case .lowercase?: string.lowercased()
            case nil: string
            }
            let length = (shown as NSString).length
            if let run = Self.run(location: location, length: length, modifiers: modifiers, surrounding: surrounding) {
                result.append(run)
            }
            location += length
        }
        return result
    }

    /// The run of a part with `modifiers`, or `nil` when they change nothing.
    private static func run(location: Int, length: Int, modifiers: [Modifier], surrounding: Font.Resolved) -> RenderTextRun? {
        func last<V>(_ value: (Modifier) -> V?) -> V? { modifiers.reversed().lazy.compactMap(value).first }
        var run = RenderTextRun(location: location, length: length)
        var changed = false
        var whole = surrounding
        if let font = last({ $0.font }) {
            let resolved = Font.resolve(font)
            whole = resolved
            run.fontName = resolved.name
            run.fontSize = resolved.size
            run.design = resolved.design.rendered
            run.style = resolved.textStyle?.rendered
            if resolved.monospacedDigit { run.monospacedDigit = true }
            if resolved.weight != .regular { run.weight = resolved.weight.value }
            if resolved.isItalic { run.isItalic = true }
            changed = true
        }
        if let image = last({ $0.image }) {
            run.image = image.inText(pointSize: run.fontSize ?? whole.size)
            changed = true
        }
        if let weight = last({ $0.weight }) {
            run.weight = weight.value
            changed = true
        } else if let bold = last({ $0.boldOverride ?? ($0.bold ? true : nil) }) {
            run.weight = bold ? whole.emphasizedWeight.value : Font.Weight.regular.value
            changed = true
        }
        if let design = last({ $0.design }) {
            run.design = design.rendered
            changed = true
        }
        if let digits = last({ $0.monospacedDigit }) {
            run.monospacedDigit = digits
            changed = true
        }
        if let italic = last({ $0.italicOverride ?? ($0.italic ? true : nil) }) {
            run.isItalic = italic
            changed = true
        }
        if let width = last({ $0.width }) ?? (last { $0.font } == nil ? nil : whole.width) {
            run.width = Double(width.value)
            changed = true
        }
        if last({ $0.scale }) == .secondary {
            run.fontSize = Text.secondarySize(of: whole.size)
            changed = true
        }
        if let color = last({ $0.foregroundColor }) {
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
        let kerning = last { $0.kerning }
        let tracking = last { $0.tracking }
        if kerning != nil || tracking != nil {
            run.kerning = (kerning ?? 0) + (tracking ?? 0)
            changed = true
        }
        if let offset = last({ $0.baselineOffset }) {
            run.baselineOffset = offset
            changed = true
        }
        return changed ? run : nil
    }

    /// Raises the text by `offset` points above its line, or lowers it when negative (`SwiftUI.Text.baselineOffset(_:)`).
    public func baselineOffset(_ offset: CGFloat) -> Text {
        var copy = self
        var modifier = copy.modifiers.popLast() ?? Modifier()
        modifier.baselineOffset = Double(offset)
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
            return .init(source: .systemSymbol(name, pointSize: pointSize * scale, tint: nil, mode: mode))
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
    /// The size of the letters of a secondary text whose font has `size`, as measured in the system's.
    static func secondarySize(of size: Double) -> Double {
        let steps: [(Double, Double)] = [(9, 8), (10, 8.8), (13, 11.3), (17, 14.7), (20, 16.9), (26, 20.7), (34, 24.75),
                                         (40, 27.5), (60, 33.5)]
        guard let upper = steps.first(where: { $0.0 >= size }) else { return size * 33.5 / 60 }
        guard let lower = steps.last(where: { $0.0 < size }) else { return size * 8 / 9 }
        return lower.1 + (upper.1 - lower.1) * (size - lower.0) / (upper.0 - lower.0)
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
            if intent.contains(.stronglyEmphasized) { modifier.boldOverride = true }
            if intent.contains(.emphasized) { modifier.italicOverride = true }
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
