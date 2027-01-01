import AtomicRender
import AtomicGraph
import Foundation
import struct AtomicGraphics.CGAffineTransform
import struct AtomicGraphics.CGPoint
import struct AtomicGraphics.CGSize

/// A hierarchical shape style with varying levels of emphasis (`SwiftUI.HierarchicalShapeStyle`).
public struct HierarchicalShapeStyle: ShapeStyle, Sendable {
    public enum Level: Hashable, Sendable {
        case primary
        case secondary
        case tertiary
        case quaternary
        case quinary
    }

    public let level: Level

    public init(level: Level) {
        self.level = level
    }

    public static let primary = HierarchicalShapeStyle(level: .primary)
    public static let secondary = HierarchicalShapeStyle(level: .secondary)
    public static let tertiary = HierarchicalShapeStyle(level: .tertiary)
    public static let quaternary = HierarchicalShapeStyle(level: .quaternary)
    public static let quinary = HierarchicalShapeStyle(level: .quinary)
}

extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
    public static var quinary: HierarchicalShapeStyle { .quinary }
}

/// A schedule that updates at the start of each minute (`SwiftUI.EveryMinuteTimelineSchedule`).
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable {
    public init() {}

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> Entries {
        Entries(upcoming: Calendar.current.dateInterval(of: .minute, for: startDate)?.start ?? startDate)
    }

    /// The start of each minute from the one that a date is in.
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        var upcoming: Date

        public mutating func next() -> Date? {
            defer { upcoming = upcoming.addingTimeInterval(60) }
            return upcoming
        }
    }
}

/// A schedule that updates at explicitly specified points in time (`SwiftUI.ExplicitTimelineSchedule`).
public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule, @unchecked Sendable
where Entries.Element == Date {
    let dates: Entries

    public init(_ dates: Entries) {
        self.dates = dates
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> Entries { dates }
}

/// An immediate-mode drawing context for 2D graphics (`SwiftUI.GraphicsContext`).
///
/// Every call records display items in the canvas's coordinates. Copies of a context draw into the same canvas,
/// each with its own transform, opacity, blend mode, clips and filters. `Canvas` turns the recorded items into its
/// display list after the renderer returns.
public struct GraphicsContext: @unchecked Sendable {
    /// Where the items drawn through a context and all its copies go.
    final class Recorder {
        let allowsDirectCommands: Bool
        var items: [DisplayListItem] = []
        /// Sealed chunks emitted before the current open `items` or `directCommands` buffer.
        private var chunks: [DrawnPicture.Chunk] = []
        /// Current open direct-command buffer (used only when `allowsDirectCommands` and outside `drawLayer`).
        private(set) var directCommands: [RenderCommand] = []
        /// Total number of direct commands appended during this draw pass.
        var totalDirectCommands = 0
        /// Single-entry cache for the most recently resolved solid color in this context.
        var lastColor: Color?
        var lastColorOpacity: Double = -1
        var lastRenderColor = RenderColor.black
        /// Nesting depth of open wrapper scopes (`begin`/`end`), where `drawnBounds` requires `items`.
        var openLayers = 0
        /// The size of the canvas.
        var size = LayoutSize.zero
        /// What the texts drawn in the context read of its environment, once the first one read it.
        var textEnvironment: TextEnvironment?
        /// What the texts of the canvas worked out in the passes before, when it keeps them.
        var texts: CanvasTexts?

        struct TextEnvironment {
            var surroundings: Text.Surroundings
            var measurer: any PlatformTextMeasurer
            /// The style and the font around, once a text without its own read them: what is read is followed.
            var style: AnyShapeStyle??
            var font: Font??
        }

        init(allowsDirectCommands: Bool = false, expectedCommands: Int = 0) {
            self.allowsDirectCommands = allowsDirectCommands
            if allowsDirectCommands && expectedCommands > 0 {
                directCommands.reserveCapacity(expectedCommands)
            }
        }

        var canAppendDirectCommand: Bool { allowsDirectCommands && openLayers == 0 }

        func appendCommand(_ command: RenderCommand) {
            if !items.isEmpty {
                chunks.append(.items(items))
                items = []
            }
            directCommands.append(command)
            totalDirectCommands += 1
        }

        func flushCommandsBeforeItems() {
            if !directCommands.isEmpty {
                chunks.append(.commands(directCommands))
                directCommands = []
            }
        }

        func finishChunks() -> [DrawnPicture.Chunk] {
            if !directCommands.isEmpty {
                chunks.append(.commands(directCommands))
                directCommands = []
            }
            if !items.isEmpty {
                chunks.append(.items(items))
                items = []
            }
            return chunks
        }
    }

    /// Options of the gradients a shading paints with (`SwiftUI.GraphicsContext.GradientOptions`).
    public struct GradientOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let `repeat` = GradientOptions(rawValue: 1 << 0)
        public static let mirror = GradientOptions(rawValue: 1 << 1)
        public static let linearColor = GradientOptions(rawValue: 1 << 2)
    }

    /// How a path or text is painted (`SwiftUI.GraphicsContext.Shading`).
    public struct Shading: @unchecked Sendable {
        /// A color, which most are, is kept in place; the others, larger or rare, in a box.
        enum Kind {
            case color(Color)
            indirect case style(AnyShapeStyle)
            case foreground
            indirect case linear(Gradient, start: LayoutPoint, end: LayoutPoint)
            indirect case radial(Gradient, center: LayoutPoint, startRadius: Double, endRadius: Double)
            indirect case conic(Gradient, center: LayoutPoint, angle: Angle)
            indirect case palette([Shading])
            indirect case shader(Shader, bounds: LayoutRect)
            indirect case image(ResolvedImage?, Image, origin: LayoutPoint, sourceRect: LayoutRect, scale: Double)
        }

        let kind: Kind
        var options = GradientOptions()
        var isForeground: Bool { if case .foreground = kind { true } else { false } }

        /// What is behind, which paints nothing over it.
        public static var backdrop: Shading { Shading(kind: .color(.clear)) }

        /// Several shadings, for an image with several layers; anything else takes the first one.
        public static func palette(_ array: [Shading]) -> Shading { Shading(kind: .palette(array)) }

        /// Paints with a color made from its components.
        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double,
                                 opacity: Double = 1) -> Shading {
            .color(Color(colorSpace, red: red, green: green, blue: blue, opacity: opacity))
        }

        /// Paints with a gray.
        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) -> Shading {
            .color(Color(colorSpace, red: white, green: white, blue: white, opacity: opacity))
        }

        /// A mesh of colors across what is drawn.
        public static func meshGradient(_ gradient: MeshGradient) -> Shading { .style(gradient) }

        /// The colors that `shader` gives for each place of the context. `bounds` is what it knows as its bounding rectangle.
        public static func shader(_ shader: Shader, bounds: LayoutRect = .zero) -> Shading { Shading(kind: .shader(shader, bounds: bounds)) }

        /// An image over and over, one of them at `origin`.
        public static func tiledImage(_ image: Image, origin: LayoutPoint = .zero,
                                      sourceRect: LayoutRect = LayoutRect(x: 0, y: 0, width: 1, height: 1),
                                      scale: Double = 1) -> Shading {
            Shading(kind: .image(nil, image, origin: origin, sourceRect: sourceRect, scale: scale))
        }

        /// Paints with a solid color.
        public static func color(_ color: Color) -> Shading { Shading(kind: .color(color)) }

        /// Paints with a shape style: a color, or a gradient across what is drawn.
        public static func style<S: ShapeStyle>(_ style: S) -> Shading { Shading(kind: .style(AnyShapeStyle(style))) }

        /// The foreground style of the environment.
        public static var foreground: Shading { Shading(kind: .foreground) }

        /// A linear gradient between two points of the context.
        public static func linearGradient(_ gradient: Gradient, startPoint: LayoutPoint, endPoint: LayoutPoint,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .linear(gradient, start: startPoint, end: endPoint), options: options)
        }

        /// A radial gradient around a point of the context.
        public static func radialGradient(_ gradient: Gradient, center: LayoutPoint, startRadius: Double, endRadius: Double,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .radial(gradient, center: center, startRadius: startRadius, endRadius: endRadius), options: options)
        }

        /// A gradient that turns around a point of the context, from `angle`.
        public static func conicGradient(_ gradient: Gradient, center: LayoutPoint, angle: Angle = Angle(),
                                         options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .conic(gradient, center: center, angle: angle), options: options)
        }
    }

    /// How what is drawn is mixed with what is behind it (`SwiftUI.GraphicsContext.BlendMode`).
    public struct BlendMode: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: Int32
        public init(rawValue: Int32) { self.rawValue = rawValue }

        private static let modes: [RenderBlendMode] = [
            .normal, .multiply, .screen, .overlay, .darken, .lighten, .colorDodge, .colorBurn, .softLight, .hardLight,
            .difference, .exclusion, .hue, .saturation, .color, .luminosity, .clear, .copy, .sourceIn, .sourceOut,
            .sourceAtop, .destinationOver, .destinationIn, .destinationOut, .destinationAtop, .xor, .plusDarker, .plusLighter,
        ]
        var rendered: RenderBlendMode { Self.modes.indices.contains(Int(rawValue)) ? Self.modes[Int(rawValue)] : .normal }

        // The numbers are the ones of Core Graphics.
        public static var normal: BlendMode { BlendMode(rawValue: 0) }
        public static var multiply: BlendMode { BlendMode(rawValue: 1) }
        public static var screen: BlendMode { BlendMode(rawValue: 2) }
        public static var overlay: BlendMode { BlendMode(rawValue: 3) }
        public static var darken: BlendMode { BlendMode(rawValue: 4) }
        public static var lighten: BlendMode { BlendMode(rawValue: 5) }
        public static var colorDodge: BlendMode { BlendMode(rawValue: 6) }
        public static var colorBurn: BlendMode { BlendMode(rawValue: 7) }
        public static var softLight: BlendMode { BlendMode(rawValue: 8) }
        public static var hardLight: BlendMode { BlendMode(rawValue: 9) }
        public static var difference: BlendMode { BlendMode(rawValue: 10) }
        public static var exclusion: BlendMode { BlendMode(rawValue: 11) }
        public static var hue: BlendMode { BlendMode(rawValue: 12) }
        public static var saturation: BlendMode { BlendMode(rawValue: 13) }
        public static var color: BlendMode { BlendMode(rawValue: 14) }
        public static var luminosity: BlendMode { BlendMode(rawValue: 15) }
        public static var clear: BlendMode { BlendMode(rawValue: 16) }
        public static var copy: BlendMode { BlendMode(rawValue: 17) }
        public static var sourceIn: BlendMode { BlendMode(rawValue: 18) }
        public static var sourceOut: BlendMode { BlendMode(rawValue: 19) }
        public static var sourceAtop: BlendMode { BlendMode(rawValue: 20) }
        public static var destinationOver: BlendMode { BlendMode(rawValue: 21) }
        public static var destinationIn: BlendMode { BlendMode(rawValue: 22) }
        public static var destinationOut: BlendMode { BlendMode(rawValue: 23) }
        public static var destinationAtop: BlendMode { BlendMode(rawValue: 24) }
        public static var xor: BlendMode { BlendMode(rawValue: 25) }
        public static var plusDarker: BlendMode { BlendMode(rawValue: 26) }
        public static var plusLighter: BlendMode { BlendMode(rawValue: 27) }
    }

    /// Options for clipping (`SwiftUI.GraphicsContext.ClipOptions`).
    public struct ClipOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Keeps what is outside the path instead of inside.
        public static let inverse = ClipOptions(rawValue: 1 << 0)
    }

    /// Options for filters (`SwiftUI.GraphicsContext.FilterOptions`). `linearColor` does not change the drawing yet.
    public struct FilterOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let linearColor = FilterOptions(rawValue: 1 << 0)
    }

    /// Options for shadows (`SwiftUI.GraphicsContext.ShadowOptions`): over what casts it, without it, or cast by what is
    /// empty.
    public struct ShadowOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let shadowAbove = ShadowOptions(rawValue: 1 << 0)
        public static let shadowOnly = ShadowOptions(rawValue: 1 << 1)
        public static let invertsAlpha = ShadowOptions(rawValue: 1 << 2)
        public static let disablesGroup = ShadowOptions(rawValue: 1 << 3)
    }

    /// Options for blurs (`SwiftUI.GraphicsContext.BlurOptions`).
    public struct BlurOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let opaque = BlurOptions(rawValue: 1 << 0)
        public static let dithersResult = BlurOptions(rawValue: 1 << 1)
    }

    /// A change to the colors, or a shadow or blur, of what is drawn after it (`SwiftUI.GraphicsContext.Filter`).
    public struct Filter: Sendable {
        /// What the filter does in `environment`. `place` goes from the coordinates it is added in to those of the canvas.
        let content: @Sendable (_ environment: EnvironmentValues, _ place: RenderTransform) -> DisplayListContent?

        private init(content: @escaping @Sendable (EnvironmentValues, RenderTransform) -> DisplayListContent?) {
            self.content = content
        }

        private init(effect: DisplayListContent) { content = { _, _ in effect } }

        /// A shadow under what is drawn.
        public static func shadow(color: Color = Color(red: 0, green: 0, blue: 0, opacity: 0.33), radius: Double,
                                  x: Double = 0, y: Double = 0, blendMode: BlendMode = .normal,
                                  options: ShadowOptions = ShadowOptions()) -> Filter {
            Filter { environment, place in
                let color = color.resolved(in: environment)
                // Alone they are the shadow that is under what casts it.
                let options = options.subtracting(.disablesGroup)
                if blendMode == .normal, options.isEmpty {
                    return .beginShadow(radius: radius, x: x, y: y, red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
                }
                var rendered: RenderFilter.ShadowOptions = []
                if options.contains(.shadowAbove) { rendered.insert(.above) }
                if options.contains(.shadowOnly) { rendered.insert(.only) }
                if options.contains(.invertsAlpha) { rendered.insert(.inverted) }
                return .beginFilter(.shadow(
                    RenderShadow(offset: RenderPoint(x: x, y: y), blur: radius * 2,
                                 color: RenderColor(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)),
                    blend: blendMode.rendered, options: rendered), isPlaced: false)
            }
        }

        /// What is as opaque as from `min` to `max` becomes `color`, and the rest is not drawn.
        public static func alphaThreshold(min: Double, max: Double = 1, color: Color = Color.black) -> Filter {
            Filter { environment, _ in
                let color = color.resolved(in: environment)
                return .beginFilter(.alphaThreshold(min: min, max: max, color: RenderColor(
                    red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)), isPlaced: false)
            }
        }

        private static func shader(_ shader: Shader, _ filter: @escaping @Sendable (RenderShader) -> RenderFilter) -> Filter {
            Filter { environment, place in
                var rendered = shader.rendered(in: environment)
                rendered.place = place
                return .beginFilter(filter(rendered), isPlaced: true)
            }
        }

        /// Gives each pixel the color that `shader` says from the one it has.
        public static func colorShader(_ shader: Shader) -> Filter { Self.shader(shader) { .color($0) } }

        /// Takes each pixel from where `shader` says, at most as far as `maxSampleOffset`.
        public static func distortionShader(_ shader: Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue) -> Filter {
            let reach = RenderPoint(x: Double(maxSampleOffset.width), y: Double(maxSampleOffset.height))
            return Self.shader(shader) { .distortion($0, reach: reach) }
        }

        /// Gives each pixel the color that `shader` makes of those that are at most as far as `maxSampleOffset`.
        public static func layerShader(_ shader: Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue) -> Filter {
            let reach = RenderPoint(x: Double(maxSampleOffset.width), y: Double(maxSampleOffset.height))
            return Self.shader(shader) { .layer($0, reach: reach) }
        }

        /// A Gaussian blur.
        public static func blur(radius: Double, options: BlurOptions = BlurOptions()) -> Filter {
            Filter(effect: .beginBlur(radius: radius, isOpaque: options.contains(.opaque)))
        }

        public static func grayscale(_ amount: Double) -> Filter { Filter(effect: .beginColorMatrix(.grayscale(amount))) }
        public static func saturation(_ amount: Double) -> Filter { Filter(effect: .beginColorMatrix(.saturation(amount))) }
        public static func brightness(_ amount: Double) -> Filter { Filter(effect: .beginColorMatrix(.brightness(amount))) }
        public static func contrast(_ amount: Double) -> Filter { Filter(effect: .beginColorMatrix(.contrast(amount))) }
        public static func colorMultiply(_ color: Color) -> Filter { Filter(effect: .beginColorMatrix(.multiply(color))) }
        public static func hueRotation(_ angle: Angle) -> Filter {
            Filter(effect: .beginColorMatrix(.hueRotation(angle.radians)))
        }

        /// Inverts the colors by `amount`, from 0 (none) to 1 (all).
        public static func colorInvert(_ amount: Double = 1) -> Filter {
            let k = 1 - 2 * amount
            return Filter(effect: .beginColorMatrix(_ColorMatrix(rows: [
                [k, 0, 0, 0, amount], [0, k, 0, 0, amount], [0, 0, k, 0, amount], [0, 0, 0, 1, 0],
            ])))
        }

        /// Maps each color through `matrix`.
        public static func colorMatrix(_ matrix: ColorMatrix) -> Filter {
            Filter(effect: .beginColorMatrix(matrix.internalMatrix))
        }

        /// Makes the luminance of each pixel its opacity, in black.
        public static var luminanceToAlpha: Filter {
            Filter(effect: .beginColorMatrix(_ColorMatrix(rows: [
                [0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0.2126, 0.7152, 0.0722, 0, 0],
            ])))
        }
    }

    /// Text measured with the context's environment, ready to draw (`SwiftUI.GraphicsContext.ResolvedText`).
    public struct ResolvedText: @unchecked Sendable {
        let text: Text
        let measurer: any PlatformTextMeasurer
        public var shading: Shading
        /// The gradient around the canvas, for a text without a color of its own.
        var gradient: RenderTextGradient?
        /// Where the canvas keeps what this text works out, from one pass to the next.
        var kept: CanvasTexts.Entry?

        /// The size the text takes with all the room it likes, which a kept text works out once.
        var idealSize: LayoutSize {
            if let known = kept?.idealSize { return known }
            let size = measure(in: LayoutSize(width: Double.infinity, height: Double.infinity))
            kept?.idealSize = size
            return size
        }

        /// The size the text takes inside `size`.
        public func measure(in size: LayoutSize) -> LayoutSize {
            text.sizeThatFits(proposal: ProposedLayoutSize(width: size.width, height: size.height), measurer: measurer)
        }

        /// The distance from the top of the text to its first baseline.
        public func firstBaseline(in size: LayoutSize) -> Double {
            TextBaselines.of(text, size: measure(in: size), measurer: measurer).first
        }

        /// The distance from the top of the text to its last baseline.
        public func lastBaseline(in size: LayoutSize) -> Double {
            TextRuler(text, measurer: measurer, scale: 1).baselines(in: measure(in: size)).last
        }
    }

    /// An image with its size in the context's environment, ready to draw (`SwiftUI.GraphicsContext.ResolvedImage`).
    public struct ResolvedImage: @unchecked Sendable {
        let image: Image
        let pointSize: Double
        public let size: LayoutSize
        public let baseline: Double
        /// The shading of a template image, such as a symbol; `nil` keeps the colors of the image.
        public var shading: Shading?
        /// Where the outline of a symbol goes, as parts of the rectangle it is drawn in.
        let symbolInk: LayoutRect?
    }

    public var opacity: Double = 1.0
    public var blendMode: BlendMode = .normal
    /// Where the views given to the canvas are, by their tags.
    var symbols: [AnyHashable: LayoutEngineBox] = [:]
    /// The rectangle that later drawing is limited to, in the coordinates of the canvas.
    private var clipped: LayoutRect?
    public internal(set) var environment: EnvironmentValues

    /// The affine transform applied to later drawing: x' = a·x + c·y + tx, y' = b·x + d·y + ty.
    public var graphicsTransform: AtomicGraphics.CGAffineTransform = .identity
    let recorder: Recorder
    /// The clips and filters of this context, in the order they were added.
    private var effects: [DisplayListContent] = []

    public init(environment: EnvironmentValues = EnvironmentValues()) {
        self.environment = environment
        recorder = Recorder(allowsDirectCommands: false)
    }

    init(environment: EnvironmentValues = EnvironmentValues(), allowsDirectCommands: Bool, expectedCommands: Int = 0) {
        self.environment = environment
        recorder = Recorder(allowsDirectCommands: allowsDirectCommands, expectedCommands: expectedCommands)
    }

    var canvasSize: LayoutSize {
        get { recorder.size }
        nonmutating set { recorder.size = newValue }
    }

    /// The items drawn through this context and its copies.
    func finish() -> [DisplayListItem] { recorder.items }

    /// The chunks drawn through a Canvas context, preserving exact painter's order.
    func finishChunks() -> [DrawnPicture.Chunk] { recorder.finishChunks() }

    /// The items drawn through this context and its copies, with its origin at `origin`, as those of a view.
    ///
    /// The origin goes to a whole pixel, and what is drawn stays where it is from there.
    func finish(at origin: LayoutPoint, identity: UInt32) -> [DisplayListItem] {
        let origin = environment.onPixels(origin)
        return recorder.items.map { item in
            var item = item
            if !item.isPlacedExactly { item.isPlacedExactly = true }
            item.frame = LayoutPoint(x: item.frame.x + origin.x, y: item.frame.y + origin.y)
            item.identity = identity
            return item
        }
    }

    // MARK: Transform

    /// Applies the AtomicGraphics matrix before the current transform.
    public mutating func concatenate(graphicsTransform matrix: AtomicGraphics.CGAffineTransform) {
        graphicsTransform = matrix.concatenating(graphicsTransform)
    }

    /// Moves the origin of later drawing.
    public mutating func translateBy(x: Double, y: Double) {
        graphicsTransform = graphicsTransform.translatedBy(x: x, y: y)
    }

    /// Scales later drawing.
    public mutating func scaleBy(x: Double, y: Double) {
        graphicsTransform = graphicsTransform.scaledBy(x: x, y: y)
    }

    /// Rotates later drawing about the origin.
    public mutating func rotate(by angle: Angle) {
        graphicsTransform = graphicsTransform.rotated(by: angle.radians)
    }

    var placeInCanvas: RenderTransform {
        let t = graphicsTransform
        return RenderTransform(a: t.a, b: t.b, c: t.c, d: t.d, tx: t.tx, ty: t.ty)
    }

    private func apply(_ point: LayoutPoint) -> LayoutPoint {
        let transformed = AtomicGraphics.CGPoint(x: point.x, y: point.y).applying(graphicsTransform)
        return LayoutPoint(x: transformed.x, y: transformed.y)
    }

    /// How much the transform scales lengths, taken as the larger of its two axes.
    private var lengthScale: Double {
        let t = graphicsTransform
        return Swift.max((t.a * t.a + t.b * t.b).squareRoot(), (t.c * t.c + t.d * t.d).squareRoot())
    }

    private func transformed(_ path: Path) -> Path {
        graphicsTransform == .identity ? path : path.mapped(by: graphicsTransform)
    }

    /// The rectangle that holds `rect` once transformed.
    private func transformed(_ rect: LayoutRect) -> LayoutRect {
        transformed(Path(rect)).boundingRect
    }

    // MARK: Clips, filters and layers

    /// Limits later drawing of this context to `path`, or to what is outside it with `.inverse`.
    public mutating func clip(to path: Path, style: FillStyle = FillStyle(), options: ClipOptions = ClipOptions()) {
        var placed = transformed(path)
        var evenOdd = style.isEOFilled
        if options.contains(.inverse) {
            placed.addRect(LayoutRect(x: -1e6, y: -1e6, width: 2e6, height: 2e6))
            evenOdd = true
        }
        if !options.contains(.inverse) {
            let bounds = placed.boundingRect
            clipped = clipped.map { $0.overlap(with: bounds) } ?? bounds
        }
        effects.append(.beginClip(cornerRadius: 0, isEllipse: false, elements: placed.elements, isEOFilled: evenOdd,
                                  antialiased: style.isAntialiased))
    }

    /// The rectangle later drawing is limited to, in the coordinates of this context.
    public var clipBoundingRect: LayoutRect {
        guard let clipped else { return LayoutRect(x: -1e6, y: -1e6, width: 2e6, height: 2e6) }
        let t = graphicsTransform, det = t.a * t.d - t.b * t.c
        guard abs(det) > 1e-12 else { return .zero }
        return Path(clipped).mapped(by: AtomicGraphics.CGAffineTransform(
            a: t.d / det, b: -t.b / det, c: -t.c / det, d: t.a / det,
            tx: (t.c * t.ty - t.d * t.tx) / det, ty: (t.b * t.tx - t.a * t.ty) / det)).boundingRect
    }

    /// Limits later drawing of this context to where `content` draws, or to the rest with `.inverse`.
    public mutating func clipToLayer(
        opacity: Double = 1, options: ClipOptions = ClipOptions(), content: (inout GraphicsContext) throws -> Void
    ) rethrows {
        var layer = GraphicsContext(environment: environment)
        layer.symbols = symbols
        layer.canvasSize = canvasSize
        layer.graphicsTransform = graphicsTransform
        layer.opacity = opacity
        try content(&layer)
        guard var mask = try? DisplayList(items: layer.finish()).renderDisplayList() else { return }
        if options.contains(.inverse) {
            // What the layer covers is taken out of everything.
            let all = RenderPath.rect(RenderRect(x: -1e4, y: -1e4, width: 2e4, height: 2e4))
            mask = RenderDisplayList(commands: [.fill(all, paint: .color(RenderColor(red: 0, green: 0, blue: 0)))]
                + [.beginBlend(.destinationOut)] + mask.commands + [.endLayer])
        }
        effects.append(.beginMask(mask))
    }

    /// Applies `filter` to later drawing of this context.
    public mutating func addFilter(_ filter: Filter, options: FilterOptions = FilterOptions()) {
        if let effect = filter.content(environment, placeInCanvas) { effects.append(effect) }
    }

    /// Draws what `content` draws as one layer, which takes this context's opacity, blend mode, clips and filters as
    /// a whole.
    public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {
        var layer = self
        layer.effects = []
        layer.opacity = 1
        layer.blendMode = .normal
        let wrappers = self.wrappers(opacityLayer: opacity < 1) + [.beginGroup]
        let first = begin(wrappers)
        defer { end(wrappers, from: first) }
        try content(&layer)
    }

    /// The effects that wrap what this context draws next.
    private func wrappers(opacityLayer: Bool) -> [DisplayListContent] {
        var result: [DisplayListContent] = []
        if blendMode != .normal { result.append(.beginBlend(blendMode.rendered)) }
        result += effects
        if opacityLayer { result.append(.beginOpacity(opacity)) }
        return result
    }

    private func begin(_ wrappers: [DisplayListContent]) -> Int {
        if !wrappers.isEmpty {
            recorder.flushCommandsBeforeItems()
            recorder.openLayers += 1
        }
        for effect in wrappers { recorder.items.append(item(.zero, .zero, payload: 6, effect)) }
        return recorder.items.count
    }

    /// Closes `wrappers`, opened around the items from `first` on.
    private func end(_ wrappers: [DisplayListContent], from first: Int) {
        if wrappers.contains(where: \.needsBounds) {
            // These are drawn apart, in as much room as what is inside takes.
            let bounds = recorder.items[first...].drawnBounds
            for (index, effect) in zip(first - wrappers.count..<first, wrappers) where effect.needsBounds {
                recorder.items[index].frame = bounds.origin
                recorder.items[index].size = bounds.size
            }
        }
        for _ in wrappers { recorder.items.append(item(.zero, .zero, payload: 6, .endEffect)) }
        if !wrappers.isEmpty { recorder.openLayers -= 1 }
    }

    /// Records a single item without allocating a wrapper array on the common un-effected path.
    func record(_ single: DisplayListItem, opacityLayer: Bool = false) {
        if blendMode == .normal && effects.isEmpty && !(opacityLayer && opacity < 1) {
            recorder.flushCommandsBeforeItems()
            recorder.items.append(single)
            return
        }
        record([single], opacityLayer: opacityLayer)
    }

    /// Records `items` inside this context's blend mode, clips and filters; with `opacityLayer`, inside its opacity
    /// too, for what cannot take the opacity in its own colors.
    func record(_ items: [DisplayListItem], opacityLayer: Bool = false) {
        recorder.flushCommandsBeforeItems()
        let wrappers = self.wrappers(opacityLayer: opacityLayer && opacity < 1)
        let first = begin(wrappers)
        recorder.items += items
        end(wrappers, from: first)
    }

    /// `items`, laid out as if this context had no transform, through the one it has.
    func placed(_ items: [DisplayListItem]) -> [DisplayListItem] {
        let t = graphicsTransform
        guard t != .identity else { return items }
        var transform = _ViewTransform()
        (transform.a, transform.b, transform.c, transform.d) = (t.a, t.b, t.c, t.d)
        (transform.tx, transform.ty) = (t.tx, t.ty)
        // The transform is the one of the canvas, whose origin is zero.
        return [item(.zero, .zero, payload: 6, .beginTransform(transform))] + items
            + [item(.zero, .zero, payload: 6, .endEffect)]
    }

    private func item(_ origin: LayoutPoint, _ size: LayoutSize, payload: Int, _ content: DisplayListContent) -> DisplayListItem {
        DisplayListItem(frame: origin, size: size, version: DisplayVersion(value: 1), identity: 0, payload: payload,
                        content: content, isPlacedExactly: true)
    }

    @inline(__always)
    private func resolveDirectColor(_ value: Color) -> RenderColor {
        // A plain sRGB color resolves to its own components, whatever the environment.
        if value.dark == nil, value.role == nil, value.colorSpace == .sRGB {
            return RenderColor(red: value.red, green: value.green, blue: value.blue, alpha: value.opacity * opacity)
        }
        if recorder.lastColor == value && recorder.lastColorOpacity == opacity {
            return recorder.lastRenderColor
        }
        let resolved = value.resolved(in: environment)
        let color = RenderColor(red: resolved.red, green: resolved.green, blue: resolved.blue, alpha: resolved.opacity * opacity)
        recorder.lastColor = value
        recorder.lastColorOpacity = opacity
        recorder.lastRenderColor = color
        return color
    }

    /// Converts `path` directly into a `RenderPath` with `graphicsTransform` applied in a single pass.
    private func directRenderPath(_ path: Path) -> RenderPath {
        let t = graphicsTransform
        let isIdentity = t == .identity
        @inline(__always)
        func pt(_ p: LayoutPoint) -> RenderPoint {
            if isIdentity { return RenderPoint(x: p.x, y: p.y) }
            return RenderPoint(x: t.a * p.x + t.c * p.y + t.tx, y: t.b * p.x + t.d * p.y + t.ty)
        }
        if let (a, b) = path.inlineLine {
            return .line(from: pt(a), to: pt(b))
        }
        if let rect = path.inlineEllipse, t.b == 0 && t.c == 0 {
            if isIdentity {
                return .ellipse(in: RenderRect(x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height))
            }
            let x0 = t.a * rect.origin.x + t.tx, y0 = t.d * rect.origin.y + t.ty
            let x1 = t.a * (rect.origin.x + rect.size.width) + t.tx, y1 = t.d * (rect.origin.y + rect.size.height) + t.ty
            return .ellipse(in: RenderRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0)))
        }
        let segments = path.elements
        var out: [RenderPath.Element] = []
        out.reserveCapacity(segments.count)
        for seg in segments {
            switch seg {
            case let .move(to: p): out.append(.move(pt(p)))
            case let .line(to: p): out.append(.line(pt(p)))
            case let .quadCurve(to: p, control: c): out.append(.quad(control: pt(c), end: pt(p)))
            case let .curve(to: p, control1: c1, control2: c2): out.append(.cubic(control1: pt(c1), control2: pt(c2), end: pt(p)))
            case .closeSubpath: out.append(.close)
            }
        }
        return RenderPath(elements: out)
    }

    private static func directStroke(_ style: StrokeStyle, scale: Double) -> RenderStroke {
        let cap: RenderStroke.LineCap = style.lineCap == .round ? .round : style.lineCap == .square ? .square : .butt
        let join: RenderStroke.LineJoin = style.lineJoin == .round ? .round : style.lineJoin == .bevel ? .bevel : .miter
        return RenderStroke(
            width: style.lineWidth * scale,
            lineCap: cap,
            lineJoin: join,
            miterLimit: style.miterLimit,
            dash: style.dash.isEmpty ? [] : style.dash.map { $0 * scale },
            dashPhase: style.dashPhase * scale
        )
    }

    // MARK: Paths

    /// Fills a path.
    public mutating func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        guard !path.isEmpty else { return }
        if recorder.canAppendDirectCommand, blendMode == .normal, effects.isEmpty,
           !style.isEOFilled, style.isAntialiased, case let .color(value) = shading.kind {
            let color = resolveDirectColor(value)
            recorder.appendCommand(.fill(directRenderPath(path), paint: .color(color), rule: .nonZero))
            return
        }
        if fillDrawing(path, with: shading, style: style) { return }
        let isIdentity = graphicsTransform == .identity
        let placed = isIdentity ? path : path.mapped(by: graphicsTransform)
        let bounds = placed.boundingRect
        let color: (Double, Double, Double, Double)
        let gradient: DisplayListContent?
        if case let .color(value) = shading.kind {
            let resolved = value.resolved(in: environment)
            color = (resolved.red, resolved.green, resolved.blue, resolved.opacity * opacity)
            gradient = nil
        } else {
            (color, gradient) = paint(shading, in: bounds, of: isIdentity ? bounds : path.boundingRect)
        }
        if style.isEOFilled || !style.isAntialiased {
            // Only a clip knows the even-odd rule and drawing without antialiasing.
            var fill = item(bounds.origin, bounds.size, payload: 5,
                            .fillRect(colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3))
            if let gradient { fill.foregroundGradient = gradient }
            let clip = item(.zero, .zero, payload: 6, .beginClip(
                cornerRadius: 0, isEllipse: false, elements: placed.elements, isEOFilled: style.isEOFilled,
                antialiased: style.isAntialiased))
            record([clip, fill, item(.zero, .zero, payload: 6, .endEffect)])
            return
        }
        var filled = item(bounds.origin, bounds.size, payload: 5, .path(
            description: "Canvas path", colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
            isStroke: false, lineWidth: 1, elements: placed.elements))
        if let gradient { filled.foregroundGradient = gradient }
        record(filled)
    }

    /// Strokes a path with a stroke style.
    public mutating func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        guard !path.isEmpty else { return }
        if recorder.canAppendDirectCommand, blendMode == .normal, effects.isEmpty,
           case let .color(value) = shading.kind {
            let color = resolveDirectColor(value)
            let renderStroke = Self.directStroke(style, scale: lengthScale)
            recorder.appendCommand(.stroke(directRenderPath(path), paint: .color(color), style: renderStroke))
            return
        }
        let isIdentity = graphicsTransform == .identity
        let placed = isIdentity ? path : path.mapped(by: graphicsTransform)
        let bounds = placed.boundingRect
        let color: (Double, Double, Double, Double)
        let gradient: DisplayListContent?
        if case let .color(value) = shading.kind {
            let resolved = value.resolved(in: environment)
            color = (resolved.red, resolved.green, resolved.blue, resolved.opacity * opacity)
            gradient = nil
        } else {
            (color, gradient) = paint(shading, in: bounds, of: isIdentity ? bounds : path.boundingRect)
        }
        let scale = lengthScale
        let scaledLineWidth = style.lineWidth * scale
        var stroked = item(bounds.origin, bounds.size, payload: 5, .path(
            description: "Canvas path", colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
            isStroke: true, lineWidth: scaledLineWidth, elements: placed.elements))
        if let gradient { stroked.foregroundGradient = gradient }
        if style.lineCap != .butt || style.lineJoin != .miter || style.miterLimit != 10 || !style.dash.isEmpty || style.dashPhase != 0 {
            var scaled = style
            scaled.lineWidth = scaledLineWidth
            if !style.dash.isEmpty { scaled.dash = style.dash.map { $0 * scale } }
            scaled.dashPhase *= scale
            stroked.strokeStyle = scaled
        }
        record(stroked)
    }

    /// Strokes a path with a line width.
    public mutating func stroke(_ path: Path, with shading: Shading, lineWidth: Double = 1) {
        stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth))
    }

    public mutating func fill(_ path: Path, with style: AnyShapeStyle, fillStyle: FillStyle = FillStyle()) {
        fill(path, with: .style(style), style: fillStyle)
    }

    public mutating func stroke(_ path: Path, with style: AnyShapeStyle, style strokeStyle: StrokeStyle = StrokeStyle()) {
        stroke(path, with: .style(style), style: strokeStyle)
    }

    public mutating func stroke(_ path: Path, with style: AnyShapeStyle, lineWidth: Double = 1) {
        stroke(path, with: .style(style), lineWidth: lineWidth)
    }

    /// The color of `shading`, with this context's opacity, and its gradient, in unit coordinates of `bounds`.
    ///
    /// `shape` is what is painted before the transform.
    private func paint(_ given: Shading, in bounds: LayoutRect, of shape: LayoutRect? = nil,
                       blending: Gradient.ColorSpace = .device) -> ((Double, Double, Double, Double), DisplayListContent?) {
        func unit(_ p: LayoutPoint) -> (Double, Double) {
            let q = apply(p)
            return (bounds.width > 0 ? (q.x - bounds.origin.x) / bounds.width : 0,
                    bounds.height > 0 ? (q.y - bounds.origin.y) / bounds.height : 0)
        }
        var shading = given
        while case let .palette(all) = shading.kind { shading = all.first ?? .backdrop }
        func faded(_ gradient: Gradient) -> [Gradient.Stop] {
            Gradient.resolved(gradient.stops, in: environment, colorSpace: shading.options.contains(.linearColor) ? .linear : blending).map {
                Gradient.Stop(color: $0.color.opacity(opacity), location: $0.location)
            }
        }
        /// What the function paints, by the places of this context.
        func placed(_ shader: RenderShader, over box: LayoutRect) -> DisplayListContent {
            var shader = shader
            shader.place = placeInCanvas
            (shader.place.tx, shader.place.ty) = (shader.place.tx - bounds.origin.x, shader.place.ty - bounds.origin.y)
            shader.box = RenderRect(x: box.origin.x, y: box.origin.y, width: box.width, height: box.height)
            shader.opacity *= opacity
            return .shaderPaint(shader, isPlaced: true)
        }
        // What is not used of the environment is not read: another value there would draw the canvas again.
        var color = Color(red: 0, green: 0, blue: 0)
        var gradient: DisplayListContent?
        switch shading.kind {
        case .palette, .image:
            color = .clear
        case let .color(value):
            color = value.resolved(in: environment)
        case let .style(style):
            let style = style.resolved(in: environment)
            if let value = style.color { color = value }
            if case let .shaderPaint(shader, _)? = style.gradient {
                gradient = placed(shader, over: shape ?? bounds)
            } else {
                gradient = style.gradient(over: bounds.size)?.mappingStops { faded(Gradient(stops: $0)) }
            }
        case let .shader(shader, box):
            gradient = placed(shader.rendered(in: environment), over: box)
        case .foreground:
            let style = environment.foregroundStyle
            if let value = style.color { color = value }
            gradient = style.gradient(over: bounds.size)?.faded(by: opacity)
        case let .linear(value, start, end):
            let (sx, sy) = unit(start), (ex, ey) = unit(end)
            var stops = faded(value)
            if !shading.options.isDisjoint(with: [.repeat, .mirror]) {
                // The line goes on over what is drawn, with the colors again and again.
                let corners = [(0.0, 0.0), (1, 0), (0, 1), (1, 1)]
                let (dx, dy) = ((ex - sx) * bounds.width, (ey - sy) * bounds.height)
                let length = dx * dx + dy * dy
                if length > 1e-6 {
                    let along = corners.map { (x, y) -> Double in
                        ((x - sx) * bounds.width * dx + (y - sy) * bounds.height * dy) / length
                    }
                    let first = max(-200, along.min()!.rounded(.down)), last = min(200, max(along.max()!.rounded(.up), first + 1))
                    stops = Self.repeated(stops, from: Int(first), to: Int(last), mirrored: shading.options.contains(.mirror))
                    return ((color.red, color.green, color.blue, color.opacity * opacity), .linearGradient(
                        startX: sx + (ex - sx) * first, startY: sy + (ey - sy) * first,
                        endX: sx + (ex - sx) * last, endY: sy + (ey - sy) * last, stopCount: stops.count, stops: stops))
                }
            }
            gradient = .linearGradient(startX: sx, startY: sy, endX: ex, endY: ey, stopCount: stops.count, stops: stops)
        case let .radial(value, center, startRadius, endRadius):
            let (cx, cy) = unit(center)
            var stops = faded(value), first = startRadius * lengthScale, last = endRadius * lengthScale
            let step = last - first
            if !shading.options.isDisjoint(with: [.repeat, .mirror]), step > 0.01 {
                // The circles go on inwards to the center and outwards to the farthest corner.
                let far = [(0.0, 0.0), (1, 0), (0, 1), (1, 1)].map { hypot(($0.0 - cx) * bounds.width, ($0.1 - cy) * bounds.height) }.max()!
                let from = max(-200, Int((-first / step).rounded(.down))), to = min(200, max(1, Int(((far - first) / step).rounded(.up))))
                stops = Self.repeated(stops, from: from, to: to, mirrored: shading.options.contains(.mirror))
                (first, last) = (first + Double(from) * step, first + Double(to) * step)
                if first < 0 {
                    // There is nothing under the center.
                    let center = -first / (last - first)
                    let inside = stops.lastIndex { $0.location <= center } ?? 0, next = min(inside + 1, stops.count - 1)
                    let gap = stops[next].location - stops[inside].location
                    let color = stops[inside].color.blended(with: stops[next].color,
                                                            by: gap > 0 ? (center - stops[inside].location) / gap : 0, in: .device)
                    stops = [Gradient.Stop(color: color, location: center)] + stops[next...]
                    stops = stops.map { Gradient.Stop(color: $0.color, location: max(0, ($0.location - center) / (1 - center))) }
                    first = 0
                }
            }
            gradient = .radialGradient(centerX: cx, centerY: cy, startRadius: first, endRadius: last, stops: stops)
        case let .conic(value, center, angle):
            let (cx, cy) = unit(center)
            gradient = .conicGradient(centerX: cx, centerY: cy, angle: angle.radians + Foundation.atan2(graphicsTransform.b, graphicsTransform.a),
                                      stops: faded(value))
        }
        return ((color.red, color.green, color.blue, color.opacity * opacity), gradient)
    }

    /// `stops` once for each turn from `first` to `last`, every other one backwards with `mirrored`.
    private static func repeated(_ stops: [Gradient.Stop], from first: Int, to last: Int, mirrored: Bool) -> [Gradient.Stop] {
        let count = Double(last - first)
        return (first..<last).flatMap { turn -> [Gradient.Stop] in
            let backwards = mirrored && turn % 2 != 0
            let turned = backwards ? stops.reversed().map { Gradient.Stop(color: $0.color, location: 1 - $0.location) } : stops
            return turned.map { Gradient.Stop(color: $0.color, location: (Double(turn - first) + $0.location) / count) }
        }
    }

    /// Draws the tiles or the mesh of `shading` inside of `path`; `false` when it is not one of them.
    private mutating func fillDrawing(_ path: Path, with shading: Shading, style: FillStyle) -> Bool {
        var layer = self
        switch shading.kind {
        case let .image(resolved, image, origin, source, scale):
            layer.clip(to: path, style: style)
            let resolved = resolved ?? resolve(image)
            let size = LayoutSize(width: resolved.size.width * scale, height: resolved.size.height * scale)
            let step = LayoutSize(width: size.width * source.width, height: size.height * source.height)
            guard step.width > 0, step.height > 0 else { return true }
            let area = path.boundingRect
            let columns = Int(((area.origin.x - origin.x) / step.width).rounded(.down))
                ... Int(((area.origin.x + area.width - origin.x) / step.width).rounded(.down))
            let rows = Int(((area.origin.y - origin.y) / step.height).rounded(.down))
                ... Int(((area.origin.y + area.height - origin.y) / step.height).rounded(.down))
            guard columns.count * rows.count <= 20_000 else { return true }
            let isWhole = source.width == 1 && source.height == 1
            for row in rows {
                for column in columns {
                    let tile = LayoutRect(x: origin.x + Double(column) * step.width, y: origin.y + Double(row) * step.height,
                                          width: step.width, height: step.height)
                    var one = layer
                    if !isWhole { one.clip(to: Path(tile)) }
                    one.draw(resolved, in: LayoutRect(x: tile.origin.x - source.origin.x * size.width,
                                                      y: tile.origin.y - source.origin.y * size.height,
                                                      width: size.width, height: size.height))
                }
            }
            return true
        case let .style(style):
            let style = style.resolved(in: environment)
            if let mesh = style.mesh {
                layer.clip(to: path)
                layer.record(mesh.resolved(in: environment).items(in: transformed(path).boundingRect, identity: 0,
                                                                  scale: environment.displayScale),
                             opacityLayer: true)
                return true
            }
            if let paint = style.imagePaint {
                return fillDrawing(path, with: .tiledImage(paint.image, sourceRect: paint.sourceRect, scale: paint.scale), style: FillStyle())
            }
            return false
        default:
            return false
        }
    }

    // MARK: Symbols

    /// A view given to the canvas, ready to draw (`SwiftUI.GraphicsContext.ResolvedSymbol`).
    public struct ResolvedSymbol: @unchecked Sendable {
        let node: LayoutEngineBox
        /// The size the view takes on its own.
        public let size: LayoutSize
    }

    /// The view of the canvas tagged with `id`.
    public func resolveSymbol<ID: Hashable>(id: ID) -> ResolvedSymbol? {
        symbols[AnyHashable(id)].map { ResolvedSymbol(node: $0, size: $0.size(.unspecified)) }
    }

    /// Draws a view of the canvas so that its `anchor` point sits on `point`.
    public mutating func draw(_ symbol: ResolvedSymbol, at point: LayoutPoint, anchor: UnitPoint = .center) {
        draw(symbol, in: LayoutRect(x: point.x - symbol.size.width * anchor.x, y: point.y - symbol.size.height * anchor.y,
                                    width: symbol.size.width, height: symbol.size.height))
    }

    /// Draws a view of the canvas over all of `rect`, larger or smaller than it is.
    public mutating func draw(_ symbol: ResolvedSymbol, in rect: LayoutRect) {
        let size = symbol.size
        guard rect.size == size || size.width <= 0 || size.height <= 0 else {
            var scaled = self
            scaled.translateBy(x: rect.origin.x, y: rect.origin.y)
            scaled.scaleBy(x: rect.width / size.width, y: rect.height / size.height)
            return scaled.draw(symbol, in: LayoutRect(origin: .zero, size: size))
        }
        record(placed(symbol.node.items(in: rect).filter { $0.isDrawing || $0.isEffect }), opacityLayer: true)
    }

    /// Draws the items of `context` with these options: the context as one image.
    public func draw(_ image: ResolvedImage, options: FillStyle = FillStyle()) {
        var copy = self
        copy.draw(image, in: LayoutRect(origin: .zero, size: image.size), style: options)
    }

    // MARK: Text

    /// Text with this context's font and colors, measured with its environment.
    public func resolve(_ text: Text) -> ResolvedText {
        // A canvas draws the same texts again and again, where only their place changes.
        guard let texts = recorder.texts, let key = CanvasTexts.key(of: text) else { return resolving(text) }
        if let entry = texts.entry(for: text, key: key) { return entry.handedOut }
        return texts.keep(resolving(text), of: text, key: key).handedOut
    }

    private func resolving(_ text: Text) -> ResolvedText {
        // The environment of a context does not change: what a text reads of it is read once for all of them.
        var around = recorder.textEnvironment
            ?? Recorder.TextEnvironment(surroundings: Text.Surroundings(environment), measurer: environment.textMeasurer)
        // A text with a font or a color of its own does not read the ones around, and does not follow them.
        let hasFont = text.modifiers.contains { $0.font != nil }
        let hasColor = text.modifiers.contains { $0.foregroundColor != nil || $0.foregroundStyle != nil }
        var style: AnyShapeStyle?
        if !hasColor {
            if around.style == nil { around.style = .some(environment.foregroundStyle) }
            style = around.style!
        }
        var font: Font?
        if !hasFont {
            if around.font == nil { around.font = .some(environment._textFont) }
            font = around.font!
        }
        recorder.textEnvironment = around
        return ResolvedText(text: text.inheriting(font: font, color: style?.firstColor)
                                .styled(in: environment, surroundings: around.surroundings),
                            measurer: around.measurer, shading: .foreground, gradient: style?.textGradient)
    }

    /// Draws text so that its `anchor` point sits on `point`.
    public mutating func draw(_ text: Text, at point: LayoutPoint, anchor: UnitPoint = .center) {
        draw(resolve(text), at: point, anchor: anchor)
    }

    /// Draws text inside a rectangle, starting at its top leading corner.
    public mutating func draw(_ text: Text, in rect: LayoutRect) {
        draw(resolve(text), in: rect)
    }

    /// Draws resolved text so that its `anchor` point sits on `point`.
    public mutating func draw(_ text: ResolvedText, at point: LayoutPoint, anchor: UnitPoint = .center) {
        let size = text.idealSize
        // Set in the room it asks for, it fits: it need not be measured again.
        record(text, in: LayoutRect(x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y,
                                    width: size.width, height: size.height), fits: true)
    }

    /// Draws resolved text inside a rectangle, starting at its top leading corner.
    public mutating func draw(_ text: ResolvedText, in rect: LayoutRect) {
        let size = text.measure(in: rect.size)
        record(text, in: LayoutRect(x: rect.origin.x, y: rect.origin.y, width: size.width, height: size.height), covering: rect.size)
    }

    /// A gradient goes over a rectangle of size `whole`, when the text is drawn in one.
    private func record(_ resolved: ResolvedText, in rect: LayoutRect, covering whole: LayoutSize? = nil, fits: Bool = false) {
        // Set in its own size with the colors around, a kept text is the same item elsewhere.
        var keeps: CanvasTexts.Entry?
        if fits, whole == nil, case .foreground = resolved.shading.kind { keeps = resolved.kept }
        if let keeps, let kept = keeps.item, keeps.itemOpacity == opacity, kept.size == rect.size {
            let (_, frame) = drawing(in: rect)
            var drawn = kept
            drawn.frame = frame.origin
            if isMovedOnly { record(drawn) } else { record(placed([drawn])) }
            return
        }
        let text = resolved.text
        let font = text.fullFont
        var color = text.resolvedColor ?? Color(red: 0, green: 0, blue: 0)
        var gradient: DisplayListContent?
        // The text is set as it is and goes through the transform whole, unless this only moves it.
        let (context, frame) = drawing(in: rect)
        if case .foreground = resolved.shading.kind {} else {
            let painted = context.paint(resolved.shading, in: frame, blending: .perceptual)
            color = Color(red: painted.0.0, green: painted.0.1, blue: painted.0.2, opacity: painted.0.3 / Swift.max(opacity, 1e-9))
            gradient = painted.1
        }
        var drawn = item(frame.origin, frame.size, payload: 1, .text(
            string: text.displayString, fontName: font.name, fontSize: font.size,
            isBold: font.isBold, isItalic: text.isItalic,
            colorRed: color.red, colorGreen: color.green, colorBlue: color.blue, colorAlpha: color.opacity * opacity))
        drawn.textStyle = text.textStyle
        // Only the gradient around the canvas is drawn: that of a part is its first color.
        for index in drawn.textStyle.runs.indices { drawn.textStyle.runs[index].gradient = nil }
        if case .foreground = resolved.shading.kind { drawn.textStyle.gradient = resolved.gradient }
        let covered = whole.flatMap { $0.width.isFinite && $0.height.isFinite ? $0 : nil } ?? rect.size
        drawn.textStyle.gradient?.bounds = .init(x: 0, y: 0, width: covered.width, height: covered.height)
        // With less room than they take, only the lines that have it are shown.
        if !fits, resolved.measure(in: LayoutSize(width: rect.width, height: .infinity)).height > rect.height + 0.01 {
            drawn.textStyle.maxHeight = rect.height
        }
        drawn.foregroundGradient = gradient
        if let keeps {
            keeps.item = drawn
            keeps.itemOpacity = opacity
        }
        if isMovedOnly { record(drawn) } else { record(placed([drawn])) }
    }

    /// Whether the transform turns, resizes or slants nothing.
    private var isMovedOnly: Bool {
        let t = graphicsTransform
        return t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1
    }

    /// The context to work out the colors of what is drawn in `rect`, and where it is drawn: in place, or where it is
    /// before the transform it goes through whole.
    private func drawing(in rect: LayoutRect) -> (GraphicsContext, LayoutRect) {
        guard !isMovedOnly else { return (self, LayoutRect(origin: apply(rect.origin), size: rect.size)) }
        var context = self
        context.graphicsTransform = .identity
        return (context, rect)
    }

    // MARK: Images

    /// Records an image that is drawn already, in the coordinates of the canvas.
    func record(_ image: _ImageData, in rect: LayoutRect) {
        record([item(rect.origin, rect.size, payload: 2, .encodedImage(image))], opacityLayer: true)
    }

    /// An image with its size in this context's environment.
    public func resolve(_ image: Image) -> ResolvedImage {
        let imageScale = image.givenScale ?? environment.imageScale
        let font = Font.resolve(environment._textFont)
        var pointSize = font.size
        let size: LayoutSize
        let provider = environment.imageProvider, weight = symbolWeight(font, in: environment)
        // Of a symbol only what is drawn counts, without the space around it.
        if case let .system(name) = image.storage,
           let symbol = provider.symbol(named: name, pointSize: pointSize, weight: weight ?? 400, imageScale: imageScale,
                                         scale: environment.displayScale) {
            return ResolvedImage(image: image, pointSize: pointSize, size: symbol.box, baseline: symbol.boxBaseline,
                                 shading: .foreground, symbolInk: symbol.ink(filling: true, isInView: false))
        }
        pointSize *= imageScale.factor
        if case let .loaded(data) = image.storage {
            size = LayoutSize(width: data.width, height: data.height)
        } else {
            size = provider.size(of: image.storage, pointSize: pointSize, weight: weight) ?? LayoutSize(width: 24, height: 24)
        }
        let isTemplate = if case .system = image.storage { true } else { false }
        return ResolvedImage(image: image, pointSize: pointSize, size: size, baseline: size.height,
                             shading: isTemplate ? .foreground : nil, symbolInk: nil)
    }

    /// Draws an image so that it fills `rect`.
    public mutating func draw(_ image: Image, in rect: LayoutRect, style: FillStyle = FillStyle()) {
        draw(resolve(image), in: rect, style: style)
    }

    /// Draws an image at its own size so that its `anchor` point sits on `point`.
    public mutating func draw(_ image: Image, at point: LayoutPoint, anchor: UnitPoint = .center) {
        draw(resolve(image), at: point, anchor: anchor)
    }

    /// Draws a resolved image at its own size so that its `anchor` point sits on `point`.
    public mutating func draw(_ image: ResolvedImage, at point: LayoutPoint, anchor: UnitPoint = .center) {
        draw(image, in: LayoutRect(x: point.x - image.size.width * anchor.x, y: point.y - image.size.height * anchor.y,
                                   width: image.size.width, height: image.size.height))
    }

    /// Draws a resolved image so that it fills `rect`.
    public mutating func draw(_ image: ResolvedImage, in rect: LayoutRect, style: FillStyle = FillStyle()) {
        // Upright, it is drawn at the size it ends up with; otherwise it goes through the transform whole.
        let t = graphicsTransform, isUpright = t.b == 0 && t.c == 0 && t.a > 0 && t.d > 0
        let placed = isUpright ? transformed(rect) : rect
        var context = self
        if !isUpright { context.graphicsTransform = .identity }
        func record(_ items: [DisplayListItem], opacityLayer: Bool) {
            self.record(isUpright ? items : self.placed(items), opacityLayer: opacityLayer)
        }
        let content: DisplayListContent
        var gradient: DisplayListContent?
        if let drawing = image.image.drawing {
            let items = drawing.items(in: placed, environment: environment, identity: 0)
            record(items, opacityLayer: true)
            return
        }
        switch image.image.storage {
        case let .named(name, bundle):
            content = .image(name: name, bundle: bundle, isSystem: false)
        case let .loaded(data):
            content = .encodedImage(data)
        case let .system(name):
            var color = environment.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
            if let shading = image.shading {
                let painted = context.paint(shading, in: placed, blending: .perceptual)
                color = Color(red: painted.0.0, green: painted.0.1, blue: painted.0.2, opacity: painted.0.3)
                gradient = painted.1
            }
            let pointSize = image.size.height > 0 ? image.pointSize * placed.height / image.size.height : image.pointSize
            content = .symbol(name: name, pointSize: pointSize, red: color.red, green: color.green, blue: color.blue,
                              alpha: color.opacity, mode: environment.symbolRenderingMode)
        }
        var drawn = item(placed.origin, placed.size, payload: 2, content)
        drawn.foregroundGradient = gradient
        drawn.imageStyle = image.image.style(in: environment, intrinsic: image.size)
        if let ink = image.symbolInk {
            drawn.imageStyle = environment.symbolStyle(drawn.imageStyle, ink: ink, scale: image.image.givenScale ?? environment.imageScale,
                                                       mode: image.image.givenSymbolMode)
            // A shading is one color for the whole symbol.
            if image.shading?.isForeground != true { drawn.imageStyle?.palette = nil }
        }
        let takesOpacity = if case .symbol = content { true } else { false }
        if takesOpacity { drawn.textStyle.weight = symbolWeight(Font.resolve(environment._textFont), in: environment) }
        record([drawn], opacityLayer: !takesOpacity)
    }
}

private extension EnvironmentValues {
    /// The whole pixel that is nearest to `point`.
    func onPixels(_ point: LayoutPoint) -> LayoutPoint {
        LayoutPoint(x: (point.x / pixelLength).rounded() * pixelLength, y: (point.y / pixelLength).rounded() * pixelLength)
    }
}

private extension DisplayListContent {
    /// Whether the frame of its item has to hold all it is applied to.
    var needsBounds: Bool {
        switch self {
        case .beginBlur, .beginColorMatrix: true
        default: false
        }
    }
}

private extension Collection where Element == DisplayListItem {
    /// What the items may draw on, from the origin of the canvas.
    var drawnBounds: LayoutRect {
        var all: LayoutRect?
        // The transform inside of each effect that is open.
        var open: [ProjectionTransform?] = []
        for item in self {
            switch item.content {
            case .beginTransform(let transform)?:
                let own = transform.matrix(origin: item.frame, size: item.size)
                open.append(open.last.flatMap { $0 }.map { own.concatenating($0) } ?? own)
            case .endEffect?:
                _ = open.popLast()
            case .picture(let picture)?:
                // A canvas may draw outside of its frame.
                guard let area = (try? picture.area()).flatMap({ $0 }), area.width > 0 || area.height > 0 else { continue }
                let frame = LayoutRect(x: item.frame.x + area.x, y: item.frame.y + area.y, width: area.width, height: area.height)
                    .insetBy(dx: -4, dy: -4)
                let place = open.last.flatMap { $0 }.map { frame.bounds(through: $0) } ?? frame
                all = all?.union(place) ?? place
            case let content? where content.opensEffect:
                open.append(open.last ?? nil)
            case let content?:
                var margin = 4.0
                if case let .path(_, _, _, _, _, true, width, _) = content { margin += width * Swift.max(1, item.strokeStyle?.miterLimit ?? 1) }
                if case let .text(_, _, size, _, _, _, _, _, _) = content { margin += size / 2 }
                if case let .glyphs(glyphs) = content { margin += glyphs.lines.text.fontSize / 2 }
                let frame = LayoutRect(origin: item.frame, size: item.size).insetBy(dx: -margin, dy: -margin)
                let place = open.last.flatMap { $0 }.map { frame.bounds(through: $0) } ?? frame
                all = all?.union(place) ?? place
            case nil:
                break
            }
        }
        return all ?? .zero
    }
}

private extension LayoutRect {
    func bounds(through matrix: ProjectionTransform) -> LayoutRect {
        let corners = [LayoutPoint(x: minX, y: minY), LayoutPoint(x: maxX, y: minY), LayoutPoint(x: minX, y: maxY),
                       LayoutPoint(x: maxX, y: maxY)].map(matrix.projected)
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return LayoutRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
}

/// What the texts of a canvas worked out, kept from one pass to the next while what the canvas read of its environment
/// stays. A canvas draws the same names at each frame, moved: they are resolved, measured and made into items once.
final class CanvasTexts {
    final class Entry {
        let text: Text
        let resolved: GraphicsContext.ResolvedText
        var idealSize: LayoutSize?
        /// The item the text is drawn as in its own size, at the opacity it was drawn with.
        var item: DisplayListItem?
        var itemOpacity = 1.0

        init(text: Text, resolved: GraphicsContext.ResolvedText) {
            self.text = text
            self.resolved = resolved
        }

        /// The resolved text to give out, which knows where it is kept.
        var handedOut: GraphicsContext.ResolvedText {
            var resolved = resolved
            resolved.kept = self
            return resolved
        }
    }

    /// The texts of this pass, and the ones of the pass before that were not drawn again yet.
    private var current: [String: [Entry]] = [:]
    private var previous: [String: [Entry]] = [:]

    var isEmpty: Bool { current.isEmpty && previous.isEmpty }

    /// What a text is looked for by; only a plain text that shows nothing worked out where it is drawn is kept.
    static func key(of text: Text) -> String? {
        guard text.live == nil, case let .verbatim(string) = text.storage else { return nil }
        return string
    }

    /// Starts a pass: the texts that the last one did not draw are let go.
    func begin() {
        swap(&current, &previous)
        current.removeAll(keepingCapacity: true)
    }

    func entry(for text: Text, key: String) -> Entry? {
        if let entry = current[key]?.first(where: { $0.text == text }) { return entry }
        guard var entries = previous[key], let index = entries.firstIndex(where: { $0.text == text }) else { return nil }
        let entry = entries.remove(at: index)
        previous[key] = entries.isEmpty ? nil : entries
        current[key, default: []].append(entry)
        return entry
    }

    func keep(_ resolved: GraphicsContext.ResolvedText, of text: Text, key: String) -> Entry {
        let entry = Entry(text: text, resolved: resolved)
        current[key, default: []].append(entry)
        return entry
    }
}

/// The drawing of a canvas, kept while neither its size nor what it reads changes.
private final class CanvasDrawing {
    /// A canvas with its symbols and what it reads around it, told apart from those that take its place.
    final class Version {}

    private struct Drawn: Rule {
        let draw: () -> DrawnPicture
        let observation: BodyObservation
        var value: DrawnPicture { observation.track(draw) }
    }

    /// Changes when a value of the environment that was read does, and not with any other.
    private struct Reading: Rule {
        let environment: Attribute<EnvironmentValues>
        let drawing: CanvasDrawing

        var value: Int {
            drawing.around = environment.value
            if drawing.tracker.hasDifferentUsedValues(drawing.around.propertyList) { drawing.reading += 1 }
            return drawing.reading
        }
    }

    private let owner: Subgraph
    private weak var host: GraphHost?
    private var last: (version: Version, size: LayoutSize, subgraph: Subgraph, drawn: Attribute<DrawnPicture>)?
    /// The environment there is, and what was read of it to draw.
    private var around = EnvironmentValues()
    private let tracker = PropertyListTracker()
    private var reading = 0
    /// Number of direct commands recorded on the previous draw pass, used to pre-size the next buffer.
    var lastCommandCount = 0

    init(owner: Subgraph, host: GraphHost?) {
        self.owner = owner
        self.host = host
    }

    /// What tells that something the canvas read of `environment` is another.
    func makeReading(of environment: Attribute<EnvironmentValues>) -> Attribute<Int> {
        owner.apply { Attribute(Reading(environment: environment, drawing: self)) }
    }

    /// The texts kept from the passes before, and the value of `reading` they were worked out with.
    private var texts: (kept: CanvasTexts, reading: Int)?

    /// The environment to draw in, which notes what is read of it, and the texts worked out in it before.
    ///
    /// What the kept texts read is not read again, so it stays noted while they are kept: they are let go once any of
    /// what was read is another.
    func environment() -> (EnvironmentValues, CanvasTexts) {
        if let texts, texts.reading == reading {
            if texts.kept.isEmpty { tracker.reset() }
        } else {
            tracker.reset()
            texts = (CanvasTexts(), reading)
        }
        return (around.withTracker(tracker), texts!.kept)
    }

    /// `point` on a whole pixel of the screen.
    func onPixels(_ point: LayoutPoint) -> LayoutPoint { around.onPixels(point) }

    func picture(of version: Version, in size: LayoutSize, draw: @escaping () -> DrawnPicture) -> DrawnPicture {
        if let last, last.version === version, last.size == size, last.subgraph.isValid { return last.drawn.value }
        let old = last?.subgraph
        let subgraph = Subgraph(graph: owner.graph)
        if owner != owner.graph.rootSubgraph { owner.addChild(subgraph) }
        let observation = BodyObservation(host: host)
        let drawn = subgraph.apply { Attribute(Drawn(draw: draw, observation: observation)) }
        observation.attach(drawn)
        last = (version, size, subgraph, drawn)
        defer { if let old, old.isValid { old.invalidate() } }
        return drawn.value
    }
}

/// A view that provides an immediate-mode 2D drawing canvas (`SwiftUI.Canvas`).
///
/// The canvas takes all the space it is offered (10×10 when a side is unspecified)
/// and runs its renderer again when its size or something the renderer reads changes. The renderer draws its symbols by
/// their tags.
public struct Canvas<Symbols: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    let draws: @Sendable (inout GraphicsContext, LayoutSize) -> Void
    /// The views the renderer can draw, told apart by their tags.
    public var symbols: Symbols
    /// Whether the canvas covers all of its area, with black where nothing is drawn.
    public var isOpaque: Bool
    /// How the colors are mixed.
    public var colorMode: ColorRenderingMode
    /// Whether the renderer may run apart from the update; it runs with it here.
    public var rendersAsynchronously: Bool

    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, LayoutSize) -> Void,
        @ViewBuilder symbols: () -> Symbols
    ) {
        draws = renderer
        self.symbols = symbols()
        isOpaque = opaque
        self.colorMode = colorMode
        self.rendersAsynchronously = rendersAsynchronously
    }

    public var body: Never {
        fatalError("Canvas.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let drawing = CanvasDrawing(owner: inputs.owner, host: inputs.base.host)
        let reading = drawing.makeReading(of: inputs.base.environment)
        func node(_ symbols: [LayoutEngineBox]) -> LayoutEngineBox {
            let canvas = source.value
            _ = reading.value
            var tagged: [AnyHashable: LayoutEngineBox] = [:]
            for symbol in symbols {
                if let tag = symbol.layoutValues[NodeTag.self], tagged[tag] == nil { tagged[tag] = symbol }
            }
            let identity = displayIdentity(source.id)
            let version = CanvasDrawing.Version()
            return LayoutEngineBox(
                measure: { proposal in
                    LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
                },
                draw: { frame in
                    func draw(in size: LayoutSize, _ values: EnvironmentValues, _ texts: CanvasTexts) -> [DrawnPicture.Chunk] {
                        var context = GraphicsContext(environment: values, allowsDirectCommands: true, expectedCommands: drawing.lastCommandCount)
                        texts.begin()
                        context.recorder.texts = texts
                        context.symbols = tagged
                        context.canvasSize = size
                        if canvas.isOpaque {
                            context.fill(Path(LayoutRect(origin: .zero, size: size)), with: .color(.black))
                        }
                        canvas.draws(&context, size)
                        drawing.lastCommandCount = context.recorder.totalDirectCommands
                        return context.finishChunks()
                    }
                    let size = frame.size
                    let picture = drawing.picture(of: version, in: size) {
                        let (values, texts) = drawing.environment()
                        // How large the pixels are is in all that is drawn.
                        _ = values.displayScale
                        return DrawnPicture(chunks: draw(in: size, values, texts)) { draw(in: $0, values, texts) }
                    }
                    // Its corner goes to a whole pixel, and what is drawn stays where it is from there.
                    return [DisplayListItem(frame: drawing.onPixels(frame.origin), size: size, version: DisplayVersion(value: 1),
                                            identity: identity, payload: 6, content: .picture(picture), isPlacedExactly: true)]
                })
        }
        guard Symbols.self != EmptyView.self else { return makeNodeOutputs(in: inputs.owner) { node([]) } }
        /// The canvas with its symbols, which may be in parts.
        func arranged(_ parts: [LayoutEngineBox]) -> LayoutEngineBox {
            let symbols = parts.flatMap { $0.arrangedBy === drawing ? $0.arrangedChildren ?? [] : [$0] }.filter { !$0.isNothing }
            let canvas = node(symbols)
            (canvas.arrangedBy, canvas.arrangedChildren) = (drawing, symbols)
            return canvas
        }
        var outputs = Symbols._makeView(view: view[\.symbols], inputs: inputs.arranged(.made(arranged)))
        // A single symbol, or none, is not arranged yet.
        let symbols = outputs[LayoutOutputKey.self]
        setNode(makeLayoutOutput(in: inputs.owner) {
            let child = symbols?.value.engine
            if let child, child.arrangedBy === drawing { return child }
            return arranged(child.map { [$0] } ?? [])
        }, in: &outputs, owner: inputs.owner)
        return outputs
    }
}
extension Canvas where Symbols == EmptyView {
    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, LayoutSize) -> Void
    ) {
        self.init(
            opaque: opaque,
            colorMode: colorMode,
            rendersAsynchronously: rendersAsynchronously,
            renderer: renderer,
            symbols: { EmptyView() }
        )
    }
}
