import AtomicRender

/// How a text is set: its weight and design, its decorations, its spacing and its lines. Everything here is plain by
/// default, so that a text nobody styled has ``plain``.
public struct _TextStyle: Equatable, Hashable, Sendable {
    /// The weight from 100 to 900, when it is not the regular one.
    public var weight: Double?
    public var design: Font.Design = .default
    public var isUnderlined = false
    public var isStrikethrough = false
    public var kerning: Double = 0
    public var tracking: Double = 0
    public var monospacedDigit = false
    public var lineSpacing: Double = 0
    public var lineLimit: Int?
    public var alignment: TextAlignment = .leading
    public var truncation: Text.TruncationMode = .tail
    /// How small the text may become to fit, as a fraction of its size.
    public var minimumScaleFactor: Double = 1
    /// Whether the characters may come closer to fit.
    public var allowsTightening = false
    /// The parts of the text set differently from the rest.
    public var runs: [RenderTextRun] = []

    public init() {}

    public static let plain = _TextStyle()
}

/// What a text takes from its surroundings to set its lines.
struct _TextParagraph: Equatable, Hashable, Sendable {
    var lineSpacing: Double = 0
    var lineLimit: Int?
    var alignment: TextAlignment = .leading
    var truncation: Text.TruncationMode = .tail
    var textCase: Text.Case?
    var minimumScaleFactor: Double = 1
    var allowsTightening = false
}

extension Text {
    /// This text with the weight, design, decorations, spacing and lines its surroundings set. Its own settings win.
    func styled(in values: EnvironmentValues) -> Text {
        var copy = formattingDate(in: values)
        var surrounding = Modifier()
        // Bold text, asked for to read more easily, makes the regular weight bold.
        surrounding.boldOverride = values.textBold ?? (values.legibilityWeight == .bold ? true : nil)
        surrounding.italicOverride = values.textItalic
        surrounding.weight = values._textWeight
        surrounding.design = values._fontDesign
        surrounding.underline = values._underline
        surrounding.strikethrough = values._strikethrough
        surrounding.kerning = values._kerning
        surrounding.tracking = values._tracking
        surrounding.monospacedDigit = values._monospacedDigit
        copy.modifiers.insert(surrounding, at: 0)
        copy.paragraph = _TextParagraph(
            lineSpacing: values.lineSpacing, lineLimit: values.lineLimit, alignment: values.multilineTextAlignment,
            truncation: values.truncationMode, textCase: values.textCase,
            minimumScaleFactor: values.minimumScaleFactor, allowsTightening: values.allowsTightening)
        return copy
    }

    /// The setting of the last modifier that has one.
    private func last<V>(_ value: (Modifier) -> V?) -> V? {
        modifiers.reversed().lazy.compactMap(value).first
    }

    /// How this text is set.
    public var textStyle: _TextStyle {
        var style = _TextStyle()
        let font = Font.resolve(resolvedFont)
        if let weight = last({ $0.weight }) {
            style.weight = weight.value
        } else if isBold {
            style.weight = Font.Weight.bold.value
        } else if font.weight != .regular {
            style.weight = font.weight.value
        }
        style.design = last { $0.design } ?? font.design
        style.isUnderlined = last { $0.underline } ?? false
        style.isStrikethrough = last { $0.strikethrough } ?? false
        style.kerning = last { $0.kerning } ?? 0
        style.tracking = last { $0.tracking } ?? 0
        style.monospacedDigit = last { $0.monospacedDigit } ?? false
        style.lineSpacing = paragraph.lineSpacing
        style.lineLimit = paragraph.lineLimit
        style.alignment = paragraph.alignment
        style.truncation = paragraph.truncation
        style.minimumScaleFactor = paragraph.minimumScaleFactor
        style.allowsTightening = paragraph.allowsTightening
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
private struct KerningKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct TrackingKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct MonospacedDigitKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private struct LineSpacingKey: EnvironmentKey { static let defaultValue: Double = 0 }
private struct TextCaseKey: EnvironmentKey { static let defaultValue: Text.Case? = nil }

extension EnvironmentValues {
    fileprivate var textBold: Bool? {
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

    public var _underline: Bool? {
        get { self[UnderlineKey.self] }
        set { self[UnderlineKey.self] = newValue }
    }

    public var _strikethrough: Bool? {
        get { self[StrikethroughKey.self] }
        set { self[StrikethroughKey.self] = newValue }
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

extension View {
    /// Applies or removes bold styling from text in this view.
    nonisolated public func bold(_ isActive: Bool = true) -> some View {
        environment(\.textBold, isActive)
    }

    /// Applies or removes italic styling from text in this view.
    nonisolated public func italic(_ isActive: Bool = true) -> some View {
        environment(\.textItalic, isActive)
    }

    /// Sets the font weight of the text in this view (`SwiftUI.View.fontWeight(_:)`).
    nonisolated public func fontWeight(_ weight: Font.Weight?) -> some View { environment(\._textWeight, weight) }

    /// Sets the font design of the text in this view (`SwiftUI.View.fontDesign(_:)`).
    nonisolated public func fontDesign(_ design: Font.Design?) -> some View { environment(\._fontDesign, design) }

    /// Underlines the text in this view (`SwiftUI.View.underline(_:pattern:color:)`; solid, in the text's color).
    nonisolated public func underline(_ isActive: Bool = true, color: Color? = nil) -> some View {
        environment(\._underline, isActive)
    }

    /// Strikes the text in this view through (`SwiftUI.View.strikethrough(_:pattern:color:)`).
    nonisolated public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> some View {
        environment(\._strikethrough, isActive)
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

extension View {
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
