import Foundation
import AtomicGraph
import AtomicRender
import struct AtomicGraphics.CGSize

/// A protocol for measuring text metrics across platforms (DirectWrite on Windows, CoreText on Apple)
/// without coupling `SwiftUICore` to platform-specific SDKs.
public protocol PlatformTextMeasurer: Sendable {
    /// Measures the size needed to display `text` given a font and size proposal.
    func size(
        of text: Text,
        proposal: ProposedLayoutSize
    ) -> LayoutSize

    /// How far below its top the first and the last baselines of `text` are when it takes `width`, or `nil` when they
    /// are not known and have to be estimated.
    func baselines(of text: Text, width: Double) -> (first: Double, last: Double)?

    /// The space `text` wants around it in a stack that sets none, or `nil` for the standard one.
    func spacing(of text: Text) -> TextSpacing?

    /// The height of the capital letters of `font`, or `nil` when it is not known.
    func capHeight(of font: Font?) -> Double?

    /// The height of a line in a text field, which a platform can round in its own way. Without one it is that of a text.
    /// A field that takes the size it likes, `isIdeal`, can have another one than in a width it is given.
    func fieldLineHeight(of font: Font?, isIdeal: Bool) -> Double?

    /// The lines of `text` drawn in `size`, to be drawn apart.
    func lines(of text: RenderText, in size: LayoutSize) -> RenderTextLines

    /// `text` ready to be measured many times, as a view that shows it does, or `nil` to ask with the text each time.
    func prepared(_ text: Text) -> (any PreparedText)?
}

/// A text a measurer has already read (see `PlatformTextMeasurer.prepared(_:)`).
public protocol PreparedText: AnyObject {
    func size(proposal: ProposedLayoutSize) -> LayoutSize
    func baselines(in size: LayoutSize) -> (first: Double, last: Double)?
    var spacing: TextSpacing? { get }
}

extension PlatformTextMeasurer {
    public func prepared(_ text: Text) -> (any PreparedText)? { nil }
    public func baselines(of text: Text, width: Double) -> (first: Double, last: Double)? { nil }
    public func spacing(of text: Text) -> TextSpacing? { nil }
    public func capHeight(of font: Font?) -> Double? { nil }
    public func fieldLineHeight(of font: Font?, isIdeal: Bool) -> Double? { nil }
    public func lines(of text: RenderText, in size: LayoutSize) -> RenderTextLines { DefaultTextMeasurer.lines(of: text, in: size) }
}

/// A default text measurer for headless or testing environments that provides proportional approximations.
public struct DefaultTextMeasurer: PlatformTextMeasurer {
    public init() {}

    public func size(
        of text: Text,
        proposal: ProposedLayoutSize
    ) -> LayoutSize {
        // Approximate font metrics: at 16 points, 8 per character and lines of 20.
        let fontSize = text.fullFont.size
        let style = text.textStyle
        let characterWidth = fontSize / 2 + style.kerning + style.tracking
        let lineHeight = fontSize * 1.25

        var capacity = Int.max
        if let width = proposal.width, width.isFinite {
            capacity = max(1, Int(min(width / max(characterWidth, 0.5), Double(Int32.max))))
        }
        var lines = Self.lineRanges(of: Array(text.displayString), capacity: capacity).map(\.count)
        if let limit = style.lineLimit, lines.count > max(1, limit) {
            lines = Array(lines.prefix(max(1, limit)))
        }
        if let height = proposal.height, height.isFinite, lines.count > 1 {
            // The lines there is room for, and always one.
            let shown = ((height + style.lineSpacing + 0.01) / (lineHeight + style.lineSpacing)).rounded(.down)
            lines = Array(lines.prefix(max(1, Int(min(shown, Double(lines.count))))))
        }
        return LayoutSize(
            width: Double(lines.max() ?? 0) * characterWidth,
            height: Double(lines.count) * lineHeight + Double(max(0, lines.count - 1)) * style.lineSpacing
        )
    }

    /// The characters of each line when they are broken between words into lines of at most `capacity`. A word longer
    /// than a line is split.
    static func lineRanges(of characters: [Character], capacity: Int) -> [Range<Int>] {
        var lines: [Range<Int>] = []
        var start = 0
        while true {
            let end = characters[start...].firstIndex(of: "\n") ?? characters.count
            var line: Range<Int>?
            var word = start
            while true {
                let wordEnd = characters[word..<end].firstIndex(of: " ") ?? end
                if let used = line, wordEnd - used.lowerBound <= capacity {
                    line = used.lowerBound..<wordEnd
                } else {
                    if let line { lines.append(line) }
                    var from = word
                    while wordEnd - from > capacity {
                        lines.append(from..<from + capacity)
                        from += capacity
                    }
                    line = from..<wordEnd
                }
                guard wordEnd < end else { break }
                word = wordEnd + 1
            }
            lines.append(line ?? start..<start)
            guard end < characters.count else { return lines }
            start = end + 1
        }
    }
}

extension EnvironmentValues {
    private struct TextMeasurerKey: EnvironmentKey {
        static let defaultValue: any PlatformTextMeasurer = DefaultTextMeasurer()
        static func _valuesEqual(_ lhs: any PlatformTextMeasurer, _ rhs: any PlatformTextMeasurer) -> Bool { isSameTool(lhs, rhs) }
    }

    /// How text is measured. A host that draws with real fonts sets the measurer that matches its drawing.
    public var textMeasurer: any PlatformTextMeasurer {
        get { self[TextMeasurerKey.self] }
        set { self[TextMeasurerKey.self] = newValue }
    }
}

extension Text {
    /// The font a measurer has to measure with.
    public var measuredStyle: (fontName: String, size: Double, isBold: Bool, isItalic: Bool) {
        let font = fullFont
        return (font.name, font.size, font.isBold, isItalic)
    }
}
