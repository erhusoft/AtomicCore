import AtomicGraph
import AtomicRender
import Foundation
import struct AtomicGraphics.CGSize
#if canImport(CoreGraphics)
import struct CoreGraphics.CGFloat
#endif

// MARK: - Attributes of a program's own

/// Something a program says of a part of a text for its renderer to find (`SwiftUI.TextAttribute`).
public protocol TextAttribute: Hashable {}

/// The attributes of a program's own that a text has.
struct CustomTextAttributes: Hashable, @unchecked Sendable {
    var values: [ObjectIdentifier: AnyHashable] = [:]
}

extension Text {
    /// Says `value` of this text, for a `TextRenderer` to find in its runs (`SwiftUI.Text.customAttribute(_:)`).
    public func customAttribute<T: TextAttribute>(_ value: T) -> Text {
        var copy = self
        var modifier = copy.modifiers.popLast() ?? Modifier()
        modifier.attributes = modifier.attributes ?? CustomTextAttributes()
        modifier.attributes!.values[ObjectIdentifier(T.self)] = AnyHashable(value)
        copy.modifiers.append(modifier)
        return copy
    }
}

extension [Text.Modifier] {
    /// The attributes of a program's own among them, the last ones over the ones before.
    var customAttributes: CustomTextAttributes? {
        lazy.compactMap(\.attributes).reduce(into: nil) { all, next in
            all = CustomTextAttributes(values: (all?.values ?? [:]).merging(next.values) { $1 })
        }
    }
}

// MARK: - Layout

extension Text {
    /// The lines of a text as they are set, for a `TextRenderer` to draw (`SwiftUI.Text.Layout`).
    public struct Layout: RandomAccessCollection, Equatable {
        let source: RenderTextLines
        /// What is said of all the text.
        let attributes: CustomTextAttributes?
        /// Where the text is drawn, from the corner of the context.
        let size: LayoutSize
        /// The colors that go from one to another across the text, if any.
        let gradient: DisplayListContent?

        /// Whether some of the text does not fit and is left out.
        public var isTruncated: Bool { source.isTruncated }

        public var startIndex: Int { 0 }
        public var endIndex: Int { source.lines.count }
        public subscript(index: Int) -> Line {
            let line = source.lines[index]
            return Line(origin: CGPoint(x: line.x, y: line.baseline), layout: self, index: index)
        }

        public static func == (a: Layout, b: Layout) -> Bool {
            a.source === b.source && a.attributes == b.attributes && a.size == b.size && a.gradient == b.gradient
        }

        /// Where a character is among those of the text. Only the distance from one to another says something.
        @frozen public struct CharacterIndex: Comparable, Hashable, Strideable, Sendable {
            var value: Int

            public static func < (lhs: CharacterIndex, rhs: CharacterIndex) -> Bool { lhs.value < rhs.value }
            public func advanced(by n: Int) -> CharacterIndex { CharacterIndex(value: value + n) }
            public func distance(to other: CharacterIndex) -> Int { other.value - value }
        }

        /// The room letters take: from where on their line, how wide, and how far above and below it.
        @frozen public struct TypographicBounds: Equatable, Sendable {
            /// The left end, on the line the letters stand on.
            public var origin = CGPoint.zero
            public var width: CGFloat = 0
            public var ascent: CGFloat = 0
            public var descent: CGFloat = 0
            public var leading: CGFloat = 0

            public init() {}

            public var rect: CGRect { CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent) }
        }

        /// A line, made of runs of letters that look the same.
        public struct Line: RandomAccessCollection, Equatable {
            /// The left end of the line its letters stand on.
            public var origin: CGPoint
            let layout: Layout
            let index: Int

            private var line: RenderTextLines.Line { layout.source.lines[index] }

            public var startIndex: Int { 0 }
            public var endIndex: Int { line.runs.count }
            public subscript(index: Int) -> Run {
                Run(layout: layout, line: self.index, index: index, shift: shift)
            }

            /// How far it was moved from where the text has it.
            var shift: CGPoint { CGPoint(x: origin.x - line.x, y: origin.y - line.baseline) }

            public var typographicBounds: TypographicBounds {
                var bounds = TypographicBounds()
                bounds.origin = origin
                bounds.width = Swift.min(line.width, Swift.max(layout.size.width, 0))
                (bounds.ascent, bounds.descent) = (line.ascent, line.descent)
                return bounds
            }
        }

        /// Letters of a line that look the same.
        public struct Run: RandomAccessCollection, Equatable {
            let layout: Layout
            let line: Int
            let index: Int
            let shift: CGPoint

            var run: RenderTextLines.Run { layout.source.lines[line].runs[index] }

            public var startIndex: Int { 0 }
            public var endIndex: Int { run.glyphs.count }
            public subscript(index: Int) -> RunSlice { self[index..<index + 1] }
            public subscript(bounds: Range<Int>) -> RunSlice { RunSlice(run: self, indices: bounds) }

            /// What the text says of these letters with `customAttribute(_:)`.
            public subscript<T: TextAttribute>(key: T.Type) -> T? {
                let own = run.part?.tag?.value.base as? CustomTextAttributes
                return (own?.values[ObjectIdentifier(key)] ?? layout.attributes?.values[ObjectIdentifier(key)])?.base as? T
            }

            public var layoutDirection: LayoutDirection { run.isRightToLeft ? .rightToLeft : .leftToRight }
            public var typographicBounds: TypographicBounds { bounds(x: run.x, width: run.width) }
            /// The character each letter shows.
            public var characterIndices: [CharacterIndex] { run.glyphs.map { CharacterIndex(value: $0.index) } }

            func bounds(x: Double, width: Double) -> TypographicBounds {
                var bounds = TypographicBounds()
                bounds.origin = CGPoint(x: x + shift.x, y: layout.source.lines[line].baseline + shift.y)
                bounds.width = width
                (bounds.ascent, bounds.descent, bounds.leading) = (run.ascent, run.descent, run.leading)
                return bounds
            }
        }

        /// Some of the letters of a run.
        public struct RunSlice: RandomAccessCollection, Equatable {
            public var run: Run
            public var indices: Range<Int>

            public init(run: Run, indices: Range<Int>) {
                self.run = run
                self.indices = indices
            }

            public var startIndex: Int { indices.lowerBound }
            public var endIndex: Int { indices.upperBound }
            public subscript(index: Int) -> RunSlice { self[index..<index + 1] }
            public subscript(bounds: Range<Int>) -> RunSlice { RunSlice(run: run, indices: bounds) }
            public subscript<T: TextAttribute>(key: T.Type) -> T? { run[key] }

            private var glyphs: ArraySlice<RenderTextLines.Glyph> {
                let all = run.run.glyphs
                return all[indices.clamped(to: all.indices)]
            }

            public var typographicBounds: TypographicBounds {
                let glyphs = glyphs
                let start = glyphs.lazy.map(\.x).min() ?? run.run.x
                return run.bounds(x: start, width: (glyphs.lazy.map { $0.x + $0.width }.max() ?? start) - start)
            }

            public var characterIndices: [CharacterIndex] { glyphs.map { CharacterIndex(value: $0.index) } }
        }

        /// How letters are drawn (`SwiftUI.Text.Layout.DrawingOptions`).
        @frozen public struct DrawingOptions: OptionSet, Sendable {
            public let rawValue: UInt32
            public init(rawValue: UInt32) { self.rawValue = rawValue }
            /// Lets the letters stand anywhere between two pixels, for ones that move smoothly.
            public static let disablesSubpixelQuantization = DrawingOptions(rawValue: 1 << 0)
        }
    }

    /// The layouts of the texts of a view, with where each one is (`SwiftUI.Text.LayoutKey`).
    public struct LayoutKey: PreferenceKey, Sendable {
        public struct AnchoredLayout: Equatable {
            public var origin: Anchor<CGPoint>
            public var layout: Text.Layout

            public static func == (a: AnchoredLayout, b: AnchoredLayout) -> Bool {
                a.origin.value == b.origin.value && a.layout == b.layout
            }
        }

        public static var defaultValue: [AnchoredLayout] { [] }
        public static func reduce(value: inout [AnchoredLayout], nextValue: () -> [AnchoredLayout]) {
            value += nextValue()
        }
    }
}

extension Text.Layout: @unchecked Sendable {}
extension Text.Layout.Line: Sendable {}
extension Text.Layout.Run: Sendable {}
extension Text.Layout.RunSlice: Sendable {}

extension GraphicsContext {
    /// Draws a line of a text where the text has it.
    public func draw(_ line: Text.Layout.Line, options: Text.Layout.DrawingOptions = .init()) {
        draw(RenderGlyphs(lines: line.layout.source, line: line.index), of: line.layout, shift: line.shift, options)
    }

    /// Draws the letters of a run where the text has them.
    public func draw(_ run: Text.Layout.Run, options: Text.Layout.DrawingOptions = .init()) {
        draw(RenderGlyphs(lines: run.layout.source, line: run.line, run: run.index), of: run.layout, shift: run.shift, options)
    }

    /// Draws some of the letters of a run where the text has them.
    public func draw(_ slice: Text.Layout.RunSlice, options: Text.Layout.DrawingOptions = .init()) {
        guard !slice.isEmpty else { return }
        let run = slice.run
        draw(RenderGlyphs(lines: run.layout.source, line: run.line, run: run.index, range: slice.indices), of: run.layout,
             shift: run.shift, options)
    }

    private func draw(_ glyphs: RenderGlyphs, of layout: Text.Layout, shift: CGPoint, _ options: Text.Layout.DrawingOptions) {
        var glyphs = glyphs
        glyphs.opacity = opacity
        glyphs.quantizesPositions = !options.contains(.disablesSubpixelQuantization)
        var drawn = DisplayListItem(frame: LayoutPoint(x: shift.x, y: shift.y), size: layout.size,
                                    version: DisplayVersion(value: 1), identity: 0, payload: 1, content: .glyphs(glyphs))
        drawn.foregroundGradient = layout.gradient
        record(placed([drawn]))
    }
}

// MARK: - Renderer

/// Measures the text a `TextRenderer` draws (`SwiftUI.TextProxy`).
public struct TextProxy {
    let measure: (ProposedViewSize) -> LayoutSize

    /// The size the text takes in the space it is proposed.
    public func sizeThatFits(_ proposal: ProposedViewSize) -> AtomicGraphics.CGSize.PlatformValue {
        let size = measure(proposal)
        return AtomicGraphics.CGSize(width: size.width, height: size.height).platformValue
    }
}

@available(*, unavailable)
extension TextProxy: Sendable {}

/// Draws the texts of a view in place of the system (`SwiftUI.TextRenderer`).
public protocol TextRenderer: Animatable {
    /// Draws a text, whose top left corner is at the origin of `ctx`.
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext)

    /// The size the text takes, which is its own unless the renderer needs more.
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> AtomicGraphics.CGSize.PlatformValue

    /// How far it draws outside of the text.
    var displayPadding: EdgeInsets { get }
}

extension TextRenderer {
    public func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> AtomicGraphics.CGSize.PlatformValue {
        text.sizeThatFits(proposal)
    }

    public var displayPadding: EdgeInsets { EdgeInsets() }
}

/// Who draws the texts inside of a view.
final class TextRendererSource {
    /// The renderer as it is now, with the values it animates on their way. Whoever asks follows it.
    let current: () -> any TextRenderer
    init(_ current: @escaping () -> any TextRenderer) { self.current = current }
}

/// Draws the texts inside with `renderer` (`SwiftUI._TextRendererViewModifier`).
@frozen public struct _TextRendererViewModifier<Renderer: TextRenderer>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never
    @usableFromInline var renderer: Renderer

    @inlinable public init(renderer: Renderer) { self.renderer = renderer }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let renderer = animated(modifier[\.renderer].value, inputs: inputs)
        var inside = inputs
        inside.textRenderer = TextRendererSource { renderer.value }
        return body(_Graph(), inside)
    }
}

@available(*, unavailable)
extension _TextRendererViewModifier: Sendable {}

nonisolated extension View {
    /// Draws the texts of this view with `renderer` (`SwiftUI.View.textRenderer(_:)`).
    nonisolated public func textRenderer<T: TextRenderer>(_ renderer: T) -> some View {
        modifier(_TextRendererViewModifier(renderer: renderer))
    }
}

// MARK: - Making them

extension Text {
    /// How this text is set in `size`, with letters of its own colors, or of `gradient` across it.
    func layout(in size: LayoutSize, measurer: any PlatformTextMeasurer, gradient: DisplayListContent?) -> Layout {
        var text = renderText
        if size.height < measurer.size(of: self, proposal: ProposedLayoutSize(width: size.width, height: nil)).height - 0.01 {
            text.maxHeight = size.height
        }
        let color = resolvedColor ?? Color(red: 0, green: 0, blue: 0)
        text.color = gradient == nil ? RenderColor(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity) : .black
        return Layout(source: measurer.lines(of: text, in: size), attributes: modifiers.customAttributes, size: size, gradient: gradient)
    }
}

extension DefaultTextMeasurer {
    /// The lines of `text` with letters as wide as this measurer takes them to be.
    static func lines(of text: RenderText, in size: LayoutSize) -> RenderTextLines {
        let characters = Array(text.string)
        let advance = text.fontSize / 2 + text.kerning, height = text.fontSize * 1.25
        let capacity = size.width.isFinite ? Swift.max(1, Int(Swift.min(size.width / Swift.max(advance, 0.5) + 0.01, 1e9))) : Int.max
        var ranges = lineRanges(of: characters, capacity: capacity)
        let limit = Swift.max(1, text.lineLimit ?? Int.max)
        let isTruncated = ranges.count > limit
        ranges = Array(ranges.prefix(limit))
        // Where each character starts in the units the parts of the text are told in.
        var places = [0]
        for character in characters { places.append(places.last! + character.utf16.count) }
        let lines = ranges.enumerated().map { index, range -> RenderTextLines.Line in
            var line = RenderTextLines.Line()
            line.width = Double(range.count) * advance
            line.x = switch text.alignment {
            case .leading: 0
            case .center: (size.width - line.width) / 2
            case .trailing: size.width - line.width
            }
            line.baseline = Double(index) * (height + text.lineSpacing) + text.fontSize
            (line.ascent, line.descent) = (text.fontSize, height - text.fontSize)
            for (offset, character) in range.enumerated() {
                let part = text.runs.first { ($0.location..<$0.location + $0.length).contains(places[character]) }
                if line.runs.isEmpty || line.runs[line.runs.count - 1].part != part {
                    var run = RenderTextLines.Run()
                    run.x = line.x + Double(offset) * advance
                    (run.ascent, run.descent, run.part) = (line.ascent, line.descent, part)
                    line.runs.append(run)
                }
                let last = line.runs.count - 1
                line.runs[last].glyphs.append(.init(x: line.x + Double(offset) * advance, width: advance, index: places[character]))
                line.runs[last].width += advance
            }
            return line
        }
        return RenderTextLines(text: text, lines: lines, isTruncated: isTruncated)
    }
}
