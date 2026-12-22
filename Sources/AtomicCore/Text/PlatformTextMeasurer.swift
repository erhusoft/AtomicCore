import Foundation
import AtomicGraph
import struct AtomicGraphics.CGSize
#if canImport(AtomicText)
import AtomicText
#endif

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
}

extension PlatformTextMeasurer {
    public func baselines(of text: Text, width: Double) -> (first: Double, last: Double)? { nil }
    public func spacing(of text: Text) -> TextSpacing? { nil }
    public func capHeight(of font: Font?) -> Double? { nil }
}

/// A default text measurer for headless or testing environments that provides proportional approximations.
public struct DefaultTextMeasurer: PlatformTextMeasurer {
    public init() {}

    public func size(
        of text: Text,
        proposal: ProposedLayoutSize
    ) -> LayoutSize {
        // Approximate font metrics: at 16 points, 8 per character and lines of 20.
        let fontSize = Font.resolve(text.resolvedFont).size
        let style = text.textStyle
        let characterWidth = fontSize / 2 + style.kerning + style.tracking
        let lineHeight = fontSize * 1.25

        var capacity = Int.max
        if let width = proposal.width, width.isFinite {
            capacity = max(1, Int(min(width / max(characterWidth, 0.5), Double(Int32.max))))
        }
        var lines = Self.lineLengths(of: text.displayString, capacity: capacity)
        if let limit = style.lineLimit, lines.count > max(1, limit) {
            lines = Array(lines.prefix(max(1, limit)))
        }
        return LayoutSize(
            width: Double(lines.max() ?? 0) * characterWidth,
            height: Double(lines.count) * lineHeight + Double(max(0, lines.count - 1)) * style.lineSpacing
        )
    }

    /// The length of each line when `string` is broken between words into lines of at most `capacity` characters. A
    /// word longer than a line is split.
    private static func lineLengths(of string: String, capacity: Int) -> [Int] {
        var lines: [Int] = []
        for paragraph in string.split(separator: "\n", omittingEmptySubsequences: false) {
            var current: Int?
            for word in paragraph.split(separator: " ", omittingEmptySubsequences: false) {
                var length = word.count
                if let used = current {
                    if length <= capacity - used - 1 {
                        current = used + 1 + length
                        continue
                    }
                    lines.append(used)
                }
                while length > capacity {
                    lines.append(capacity)
                    length -= capacity
                }
                current = length
            }
            lines.append(current ?? 0)
        }
        return lines
    }
}

/// A text measurer backed by DirectWrite typography on Windows (`IDWriteTextLayout`).
public struct DirectWriteTextMeasurer: PlatformTextMeasurer {
    public let fontName: String
    public let fontSize: Double

    public init(fontName: String = "Segoe UI Variable", fontSize: Double = 16.0) {
        self.fontName = fontName
        self.fontSize = fontSize
    }

    public func size(
        of text: Text,
        proposal: ProposedLayoutSize
    ) -> LayoutSize {
        #if os(Windows) && canImport(AtomicText)
        let str: String
        switch text.storage {
        case .verbatim(let s): str = s
        case .combined(let f, let s):
            let s1 = size(of: f, proposal: proposal)
            let s2 = size(of: s, proposal: proposal)
            return LayoutSize(width: s1.width + s2.width, height: max(s1.height, s2.height))
        }

        let font = CTFont(name: fontName, size: fontSize)
        let framesetter = CTFramesetter(text: str, font: font)
        let constraintWidth = proposal.width ?? 0
        let constraintHeight = proposal.height ?? 0
        let constraints = AtomicGraphics.CGSize(width: constraintWidth, height: constraintHeight)
        let bounds = framesetter.suggestFrameSize(constraints: constraints)
        return LayoutSize(width: bounds.width, height: bounds.height)
        #else
        return DefaultTextMeasurer().size(of: text, proposal: proposal)
        #endif
    }
}

extension EnvironmentValues {
    private struct TextMeasurerKey: EnvironmentKey {
        static let defaultValue: any PlatformTextMeasurer = DefaultTextMeasurer()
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
        let font = Font.resolve(resolvedFont)
        return (font.name, font.size, isBold || font.isBold, isItalic)
    }
}
