import AtomicRender

/// How a text is set: its weight and design, its decorations, its spacing and its lines. Everything here is plain by
/// default, so that a text nobody styled has ``plain``.
public struct _TextStyle: Equatable, Hashable, Sendable {
    /// The weight from 100 to 900, when it is not the regular one.
    public var weight: Double?
    public var design: Font.Design = .default
    public var isUnderlined = false
    public var isStrikethrough = false
    public var underlineStyle: Text.LineStyle?
    public var strikethroughStyle: Text.LineStyle?
    /// How wide the letters are: 0 is the standard width of the font.
    public var width: Double = 0
    /// Whether the letters are smaller than the lines, as `Text.Scale.secondary` makes them.
    public var isSecondaryScale = false
    public var kerning: Double = 0
    public var tracking: Double = 0
    public var monospacedDigit = false
    public var lowercaseSmallCaps = false
    public var uppercaseSmallCaps = false
    /// The text style of the font, when it is one: its lines have a height of their own.
    public var fontStyle: Font.TextStyle?
    public var fontLeading = Font.Leading.standard
    public var lineSpacing: Double = 0
    public var lineLimit: Int?
    /// The room there is for the lines, when it is less than they take.
    public var maxHeight: Double?
    public var alignment: TextAlignment = .leading
    public var truncation: Text.TruncationMode = .tail
    /// How small the text may become to fit, as a fraction of its size.
    public var minimumScaleFactor: Double = 1
    /// Whether the characters may come closer to fit.
    public var allowsTightening = false
    /// The pixels in a point of the screen the text is on.
    var displayScale = 1.0
    /// BCP-47 language tag from `typesettingLanguage`, when explicitly set.
    public var language: String?
    /// What colors the letters in place of the color of the text.
    var gradient: RenderTextGradient?
    /// The parts of the text set differently from the rest.
    public var runs: [RenderTextRun] = []

    public init() {}

    public static let plain = _TextStyle()
}

/// What a text takes from its surroundings to set its lines.
struct _TextParagraph: Equatable, Hashable, Sendable {
    var lineSpacing: Double = 0
    var lineLimit: Int?
    /// The lines the text takes at least.
    var reservedLines: Int?
    var alignment: TextAlignment = .leading
    var truncation: Text.TruncationMode = .tail
    var textCase: Text.Case?
    var minimumScaleFactor: Double = 1
    var allowsTightening = false
    var displayScale = 1.0
    var language: String?
}

extension Text {
    /// What the surroundings of a text set for it: its weight, design, decorations and spacing, and its lines.
    struct Surroundings {
        var modifier: Modifier
        var paragraph: _TextParagraph

        init(_ values: EnvironmentValues) {
            var surrounding = Modifier()
            // Bold text, asked for to read more easily, makes the regular weight bold.
            surrounding.bold = values.textBold ?? (values.legibilityWeight == .bold ? true : nil)
            surrounding.italic = values.textItalic
            surrounding.weight = values._textWeight.map { $0 }
            surrounding.isBoldInside = values._isBoldInside
            surrounding.design = values._fontDesign.map { $0 }
            surrounding.isFixedPitch = values._isFixedPitch
            surrounding.underline = values._underline
            surrounding.underlineStyle = values._underlineStyle
            surrounding.strikethrough = values._strikethrough
            surrounding.strikethroughStyle = values._strikethroughStyle
            surrounding.width = values._fontWidth.map { $0 }
            surrounding.baselineOffset = values._baselineOffset
            surrounding.scale = values._textScale
            surrounding.kerning = values._kerning
            surrounding.tracking = values._tracking
            surrounding.monospacedDigit = values._monospacedDigit
            modifier = surrounding
            let langTag: String? = if let code = values.typesettingLanguage.languageCode, !code.isEmpty {
                if let script = values.typesettingLanguage.scriptCode, !script.isEmpty { "\(code)-\(script)" } else { code }
            } else { nil }
            paragraph = _TextParagraph(
                lineSpacing: values.lineSpacing, lineLimit: values.lineLimit, reservedLines: values._reservedLines,
                alignment: values.multilineTextAlignment,
                truncation: values.truncationMode, textCase: values.textCase,
                minimumScaleFactor: values.minimumScaleFactor, allowsTightening: values.allowsTightening,
                displayScale: values.displayScale > 0 ? values.displayScale : 1,
                language: langTag)
        }
    }

    /// This text with the weight, design, decorations, spacing and lines its surroundings set. Its own settings win.
    func styled(in values: EnvironmentValues) -> Text {
        styled(in: values, surroundings: Surroundings(values))
    }

    /// The same, with what the surroundings set already read: a canvas reads it once for all of its texts.
    func styled(in values: EnvironmentValues, surroundings: Surroundings) -> Text {
        var copy = resolvingColors(in: values)
        copy.modifiers.insert(surroundings.modifier, at: 0)
        copy.paragraph = surroundings.paragraph
        return copy
    }

    /// The text with the colors `values` gives its parts.
    func resolvingColors(in values: EnvironmentValues) -> Text {
        var copy = self
        // What the parts inside of this one are levels of.
        var inner: AnyShapeStyle?
        for index in copy.modifiers.indices {
            if let color = copy.modifiers[index].foregroundColor {
                let resolved = color.resolved(in: values)
                copy.modifiers[index].foregroundColor = resolved
                inner = AnyShapeStyle(resolved)
            } else if let style = copy.modifiers[index].foregroundStyle {
                let resolved = style.resolved(in: values)
                copy.modifiers[index].foregroundColor = resolved.firstColor
                copy.modifiers[index].foregroundGradient = resolved.textGradient
                inner = resolved
            }
            if let color = copy.modifiers[index].underlineStyle?.color {
                copy.modifiers[index].underlineStyle?.color = color.resolved(in: values)
            }
            if let color = copy.modifiers[index].strikethroughStyle?.color {
                copy.modifiers[index].strikethroughStyle?.color = color.resolved(in: values)
            }
            if copy.modifiers[index].image != nil {
                copy.modifiers[index].image?.surroundings = .init(scale: values.displayScale, isDark: values.colorScheme == .dark)
            }
            if let color = copy.modifiers[index].backgroundColor {
                copy.modifiers[index].backgroundColor = color.resolved(in: values)
            }
        }
        if case let .combined(lhs, rhs) = copy.storage {
            var values = values
            if let inner { values.foregroundStyle = inner }
            copy.storage = .combined(lhs.resolvingColors(in: values), rhs.resolvingColors(in: values))
        }
        return copy
    }

    /// The setting of the last modifier that has one.
    private func last<V>(_ value: (Modifier) -> V?) -> V? {
        modifiers.reversed().lazy.compactMap(value).first
    }

    /// How this text is set.
    public var textStyle: _TextStyle {
        var style = _TextStyle()
        let font = fullFont
        if font.weight != .regular { style.weight = font.weight.value }
        style.design = font.design
        style.isUnderlined = last { $0.underline } ?? false
        style.isStrikethrough = last { $0.strikethrough } ?? false
        style.underlineStyle = last { $0.underlineStyle }
        style.strikethroughStyle = last { $0.strikethroughStyle }
        style.width = Double(((last { $0.width } ?? nil) ?? font.width)?.value ?? 0)
        style.isSecondaryScale = last { $0.scale } == .secondary
        // Tracking takes the place of kerning.
        style.tracking = last { $0.tracking } ?? 0
        style.kerning = style.tracking == 0 ? last { $0.kerning } ?? 0 : 0
        style.monospacedDigit = last { $0.monospacedDigit } ?? font.monospacedDigit
        style.lowercaseSmallCaps = font.smallCaps.contains(.lowercase)
        style.uppercaseSmallCaps = font.smallCaps.contains(.uppercase)
        style.fontStyle = font.textStyle
        style.fontLeading = font.leading
        style.lineSpacing = paragraph.lineSpacing
        style.lineLimit = paragraph.lineLimit
        style.alignment = paragraph.alignment
        style.truncation = paragraph.truncation
        style.minimumScaleFactor = paragraph.minimumScaleFactor
        style.allowsTightening = paragraph.allowsTightening
        style.displayScale = paragraph.displayScale
        style.language = paragraph.language
        style.runs = runs
        return style
    }

    /// The string as it is shown, in the case its surroundings ask for.
    public var displayString: String {
        switch paragraph.textCase {
        case .uppercase?: rawString.uppercased()
        case .lowercase?: rawString.lowercased()
        case nil: rawString
        }
    }
}

private struct TextBoldKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct TextItalicKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct TextWeightKey: EnvironmentKey { static let defaultValue: Font.Weight? = nil }
private struct FontDesignKey: EnvironmentKey { static let defaultValue: Font.Design? = nil }
private struct UnderlineKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct StrikethroughKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct UnderlineStyleKey: EnvironmentKey { static let defaultValue: Text.LineStyle? = nil }
private struct StrikethroughStyleKey: EnvironmentKey { static let defaultValue: Text.LineStyle? = nil }
private struct FontWidthKey: EnvironmentKey { static let defaultValue: Font.Width? = nil }
private struct BaselineOffsetKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct TextScaleKey: EnvironmentKey { static let defaultValue: Text.Scale? = nil }
private struct BoldInsideKey: EnvironmentKey { static let defaultValue = false }
private struct FixedPitchKey: EnvironmentKey { static let defaultValue = false }
private struct ReservedLinesKey: EnvironmentKey { static let defaultValue: Int? = nil }
private struct KerningKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct TrackingKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct MonospacedDigitKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct LineSpacingKey: EnvironmentKey { static let defaultValue: Double = 0 }
private struct TextCaseKey: EnvironmentKey { static let defaultValue: Text.Case? = nil }

extension EnvironmentValues {
    var textBold: Bool? {
        get { self[TextBoldKey.self] }
        set { self[TextBoldKey.self] = newValue }
    }

    fileprivate var textItalic: Bool? {
        get { self[TextItalicKey.self] }
        set { self[TextItalicKey.self] = newValue }
    }

    public var _textWeight: Font.Weight? {
        get { self[TextWeightKey.self] }
        set { self[TextWeightKey.self] = newValue }
    }

    public var _fontDesign: Font.Design? {
        get { self[FontDesignKey.self] }
        set { self[FontDesignKey.self] = newValue }
    }

    /// Whether text is set in bold inside of where its weight is set.
    var _isBoldInside: Bool {
        get { self[BoldInsideKey.self] }
        set { self[BoldInsideKey.self] = newValue }
    }

    /// Whether the design of text is the font of a fixed width that goes with its own.
    fileprivate var _isFixedPitch: Bool {
        get { self[FixedPitchKey.self] }
        set { self[FixedPitchKey.self] = newValue }
    }

    public var _underline: Bool? {
        get { self[UnderlineKey.self] }
        set { self[UnderlineKey.self] = newValue }
    }

    public var _strikethrough: Bool? {
        get { self[StrikethroughKey.self] }
        set { self[StrikethroughKey.self] = newValue }
    }

    var _underlineStyle: Text.LineStyle? {
        get { self[UnderlineStyleKey.self] }
        set { self[UnderlineStyleKey.self] = newValue }
    }

    var _strikethroughStyle: Text.LineStyle? {
        get { self[StrikethroughStyleKey.self] }
        set { self[StrikethroughStyleKey.self] = newValue }
    }

    var _fontWidth: Font.Width? {
        get { self[FontWidthKey.self] }
        set { self[FontWidthKey.self] = newValue }
    }

    var _baselineOffset: Double? {
        get { self[BaselineOffsetKey.self] }
        set { self[BaselineOffsetKey.self] = newValue }
    }

    var _textScale: Text.Scale? {
        get { self[TextScaleKey.self] }
        set { self[TextScaleKey.self] = newValue }
    }

    /// The lines the texts within take at least, which text inputs of several lines follow too.
    @_spi(Host) public var _reservedLines: Int? {
        get { self[ReservedLinesKey.self] }
        set { self[ReservedLinesKey.self] = newValue }
    }

    public var _kerning: Double? {
        get { self[KerningKey.self] }
        set { self[KerningKey.self] = newValue }
    }

    public var _tracking: Double? {
        get { self[TrackingKey.self] }
        set { self[TrackingKey.self] = newValue }
    }

    public var _monospacedDigit: Bool? {
        get { self[MonospacedDigitKey.self] }
        set { self[MonospacedDigitKey.self] = newValue }
    }

    /// The extra space between the lines of text, in points (`SwiftUI.EnvironmentValues.lineSpacing`).
    public var lineSpacing: Double {
        get { self[LineSpacingKey.self] }
        set { self[LineSpacingKey.self] = newValue }
    }

    /// The case text is shown in, if any (`SwiftUI.EnvironmentValues.textCase`).
    public var textCase: Text.Case? {
        get { self[TextCaseKey.self] }
        set { self[TextCaseKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Applies or removes bold styling from text in this view.
    nonisolated public func bold(_ isActive: Bool = true) -> some View {
        environment(\.textBold, isActive).environment(\._isBoldInside, true)
    }

    /// Applies or removes italic styling from text in this view.
    nonisolated public func italic(_ isActive: Bool = true) -> some View {
        environment(\.textItalic, isActive)
    }

    /// Sets the font weight of the text in this view (`SwiftUI.View.fontWeight(_:)`).
    nonisolated public func fontWeight(_ weight: Font.Weight?) -> some View {
        environment(\._textWeight, weight).environment(\._isBoldInside, false)
    }

    /// Sets the font design of the text in this view (`SwiftUI.View.fontDesign(_:)`).
    nonisolated public func fontDesign(_ design: Font.Design?) -> some View {
        environment(\._fontDesign, design).environment(\._isFixedPitch, false)
    }

    /// Sets the width of the letters of the text in this view (`SwiftUI.View.fontWidth(_:)`).
    nonisolated public func fontWidth(_ width: Font.Width?) -> some View { environment(\._fontWidth, width) }

    /// Shows the text in this view in the fixed-width font of its family (`SwiftUI.View.monospaced(_:)`).
    nonisolated public func monospaced(_ isActive: Bool = true) -> some View {
        transformEnvironment(\.self) {
            guard isActive else { return }
            $0._fontDesign = .monospaced
            $0._isFixedPitch = true
        }
    }

    /// Raises the text in this view above its line (`SwiftUI.View.baselineOffset(_:)`).
    nonisolated public func baselineOffset(_ baselineOffset: CGFloat) -> some View {
        environment(\._baselineOffset, Double(baselineOffset))
    }

    /// Makes the letters of the text in this view smaller than its lines, for what goes with the main text
    /// (`SwiftUI.View.textScale(_:isEnabled:)`).
    nonisolated public func textScale(_ scale: Text.Scale, isEnabled: Bool = true) -> some View {
        transformEnvironment(\._textScale) { if isEnabled { $0 = scale } }
    }

    /// Underlines the text in this view (`SwiftUI.View.underline(_:pattern:color:)`).
    nonisolated public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid,
                                      color: Color? = nil) -> some View {
        environment(\._underline, isActive)
            .environment(\._underlineStyle, Text.LineStyle(pattern: pattern, color: color))
    }

    /// Strikes the text in this view through (`SwiftUI.View.strikethrough(_:pattern:color:)`).
    nonisolated public func strikethrough(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid,
                                          color: Color? = nil) -> some View {
        environment(\._strikethrough, isActive)
            .environment(\._strikethroughStyle, Text.LineStyle(pattern: pattern, color: color))
    }

    /// Adds `kerning` points after each character of the text in this view (`SwiftUI.View.kerning(_:)`).
    nonisolated public func kerning(_ kerning: CGFloat) -> some View { environment(\._kerning, Double(kerning)) }

    /// Adds `tracking` points after each character of the text in this view (`SwiftUI.View.tracking(_:)`).
    nonisolated public func tracking(_ tracking: CGFloat) -> some View { environment(\._tracking, Double(tracking)) }

    /// Gives all digits of the text in this view the same width (`SwiftUI.View.monospacedDigit()`).
    nonisolated public func monospacedDigit() -> some View { environment(\._monospacedDigit, true) }

    /// Adds `lineSpacing` points between the lines of text in this view (`SwiftUI.View.lineSpacing(_:)`).
    nonisolated public func lineSpacing(_ lineSpacing: CGFloat) -> some View {
        environment(\.lineSpacing, Double(lineSpacing))
    }

    /// Shows the text in this view in upper or lower case; `nil` leaves it as written (`SwiftUI.View.textCase(_:)`).
    nonisolated public func textCase(_ textCase: Text.Case?) -> some View { environment(\.textCase, textCase) }
}

private struct MinimumScaleFactorKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

private struct AllowsTighteningKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// How small the texts within may become to fit, as a fraction of their size
    /// (`SwiftUI.EnvironmentValues.minimumScaleFactor`).
    public var minimumScaleFactor: Double {
        get { self[MinimumScaleFactorKey.self] }
        set { self[MinimumScaleFactorKey.self] = newValue }
    }

    /// Whether the characters of the texts within may come closer to fit
    /// (`SwiftUI.EnvironmentValues.allowsTightening`).
    public var allowsTightening: Bool {
        get { self[AllowsTighteningKey.self] }
        set { self[AllowsTighteningKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Lets the texts within shrink, down to `factor` of their size, before they are truncated
    /// (`SwiftUI.View.minimumScaleFactor(_:)`).
    nonisolated public func minimumScaleFactor(_ factor: Double) -> some View {
        environment(\.minimumScaleFactor, min(1, max(0.01, factor)))
    }

    /// Lets the characters of the texts within come closer to fit before they shrink or are truncated
    /// (`SwiftUI.View.allowsTightening(_:)`).
    nonisolated public func allowsTightening(_ flag: Bool) -> some View {
        environment(\.allowsTightening, flag)
    }
}
