import AtomicGraph
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif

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

/// A schedule that updates now and then at the start of each minute (`SwiftUI.EveryMinuteTimelineSchedule`).
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable {
    public init() {}

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> [Date] {
        let calendar = Calendar.current
        guard let minute = calendar.dateInterval(of: .minute, for: startDate) else { return [startDate] }
        return [startDate] + (1...4).compactMap { calendar.date(byAdding: .minute, value: $0, to: minute.start) }
    }
}

/// A schedule that updates at explicitly specified points in time (`SwiftUI.ExplicitTimelineSchedule`).
public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule, Sendable where Entries.Element == Date, Entries: Sendable {
    public let entries: Entries

    public init(_ entries: Entries) {
        self.entries = entries
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> [Date] {
        entries.filter { $0 >= startDate }
    }
}

/// An immediate-mode drawing context for 2D graphics (`SwiftUI.GraphicsContext`).
///
/// Every call records display items in the canvas's coordinates. Copies of a context draw into the same canvas,
/// each with its own transform, opacity, blend mode, clips and filters. `Canvas` turns the recorded items into its
/// display list after the renderer returns.
public struct GraphicsContext: @unchecked Sendable {
    /// Where the items drawn through a context and all its copies go.
    final class Recorder {
        var items: [DisplayListItem] = []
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
        enum Kind {
            case color(Color)
            case style(AnyShapeStyle)
            case foreground
            case linear(Gradient, start: LayoutPoint, end: LayoutPoint)
            case radial(Gradient, center: LayoutPoint, startRadius: Double, endRadius: Double)
            case conic(Gradient, center: LayoutPoint, angle: Angle)
        }

        let kind: Kind

        /// Paints with a solid color.
        public static func color(_ color: Color) -> Shading { Shading(kind: .color(color)) }

        /// Paints with a shape style: a color, or a gradient across what is drawn.
        public static func style<S: ShapeStyle>(_ style: S) -> Shading { Shading(kind: .style(AnyShapeStyle(style))) }

        /// The foreground style of the environment.
        public static var foreground: Shading { Shading(kind: .foreground) }

        /// A linear gradient between two points of the context. The options are not applied yet.
        public static func linearGradient(_ gradient: Gradient, startPoint: LayoutPoint, endPoint: LayoutPoint,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .linear(gradient, start: startPoint, end: endPoint))
        }

        /// A radial gradient around a point of the context. The options are not applied yet.
        public static func radialGradient(_ gradient: Gradient, center: LayoutPoint, startRadius: Double, endRadius: Double,
                                          options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .radial(gradient, center: center, startRadius: startRadius, endRadius: endRadius))
        }

        /// A gradient that turns around a point of the context, from `angle`. The options are not applied yet.
        public static func conicGradient(_ gradient: Gradient, center: LayoutPoint, angle: Angle = Angle(),
                                         options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .conic(gradient, center: center, angle: angle))
        }
    }

    /// Options for clipping (`SwiftUI.GraphicsContext.ClipOptions`).
    public struct ClipOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Keeps what is outside the path instead of inside.
        public static let inverse = ClipOptions(rawValue: 1 << 0)
    }

    /// Options for filters (`SwiftUI.GraphicsContext.FilterOptions`). None changes the drawing yet.
    public struct FilterOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let linearColor = FilterOptions(rawValue: 1 << 0)
    }

    /// Options for shadows (`SwiftUI.GraphicsContext.ShadowOptions`). None changes the drawing yet.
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
        let effect: DisplayListContent

        /// A shadow under what is drawn.
        public static func shadow(color: Color = Color(red: 0, green: 0, blue: 0, opacity: 0.33), radius: Double,
                                  x: Double = 0, y: Double = 0, blendMode: BlendMode = .normal,
                                  options: ShadowOptions = ShadowOptions()) -> Filter {
            Filter(effect: .beginShadow(radius: radius, x: x, y: y, red: color.red, green: color.green,
                                        blue: color.blue, alpha: color.opacity))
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

        /// The size the text takes inside `size`.
        public func measure(in size: LayoutSize) -> LayoutSize {
            text.sizeThatFits(proposal: ProposedLayoutSize(width: size.width, height: size.height), measurer: measurer)
        }

        /// The distance from the top of the text to its first baseline.
        public func firstBaseline(in size: LayoutSize) -> Double {
            TextBaselines.first(fontSize: Font.resolve(text.resolvedFont).size, height: measure(in: size).height)
        }

        /// The distance from the top of the text to its last baseline.
        public func lastBaseline(in size: LayoutSize) -> Double {
            TextBaselines.last(fontSize: Font.resolve(text.resolvedFont).size, height: measure(in: size).height)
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
    }

    public var opacity: Double = 1.0
    public var blendMode: BlendMode = .normal
    public var environment: EnvironmentValues

    /// The affine transform applied to later drawing: x' = a·x + c·y + tx, y' = b·x + d·y + ty.
    private var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0
    private let recorder: Recorder
    /// The clips and filters of this context, in the order they were added.
    private var effects: [DisplayListContent] = []

    public init(environment: EnvironmentValues = EnvironmentValues()) {
        self.environment = environment
        recorder = Recorder()
    }

    /// The items drawn through this context and its copies.
    func finish() -> [DisplayListItem] { recorder.items }

    // MARK: Transform

    /// The transform from the coordinates of later drawing to the canvas.
    public var transform: CGAffineTransform {
        get { CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty) }
        set { (a, b, c, d, tx, ty) = (newValue.a, newValue.b, newValue.c, newValue.d, newValue.tx, newValue.ty) }
    }

    /// Applies `matrix` to later drawing, before the current transform.
    public mutating func concatenate(_ matrix: CGAffineTransform) {
        let (m, n) = (matrix, transform)
        transform = CGAffineTransform(
            a: m.a * n.a + m.b * n.c, b: m.a * n.b + m.b * n.d,
            c: m.c * n.a + m.d * n.c, d: m.c * n.b + m.d * n.d,
            tx: m.tx * n.a + m.ty * n.c + n.tx, ty: m.tx * n.b + m.ty * n.d + n.ty)
    }

    /// Moves the origin of later drawing.
    public mutating func translateBy(x: Double, y: Double) {
        tx += a * x + c * y
        ty += b * x + d * y
    }

    /// Scales later drawing.
    public mutating func scaleBy(x: Double, y: Double) {
        a *= x; b *= x
        c *= y; d *= y
    }

    /// Rotates later drawing about the origin.
    public mutating func rotate(by angle: Angle) {
        let cosine = Foundation.cos(angle.radians), sine = Foundation.sin(angle.radians)
        (a, b, c, d) = (a * cosine + c * sine, b * cosine + d * sine, c * cosine - a * sine, d * cosine - b * sine)
    }

    private func apply(_ p: LayoutPoint) -> LayoutPoint {
        LayoutPoint(x: a * p.x + c * p.y + tx, y: b * p.x + d * p.y + ty)
    }

    /// How much the transform scales lengths, taken as the larger of its two axes.
    private var lengthScale: Double {
        Swift.max((a * a + b * b).squareRoot(), (c * c + d * d).squareRoot())
    }

    private func transformed(_ path: Path) -> Path {
        Path(path.elements.map { element in
            switch element {
            case let .move(to: p): .move(to: apply(p))
            case let .line(to: p): .line(to: apply(p))
            case let .quadCurve(to: p, control: c1): .quadCurve(to: apply(p), control: apply(c1))
            case let .curve(to: p, control1: c1, control2: c2):
                .curve(to: apply(p), control1: apply(c1), control2: apply(c2))
            case .closeSubpath: .closeSubpath
            }
        })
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
        effects.append(.beginClip(cornerRadius: 0, isEllipse: false, elements: placed.elements, isEOFilled: evenOdd,
                                  antialiased: style.isAntialiased))
    }

    /// Applies `filter` to later drawing of this context.
    public mutating func addFilter(_ filter: Filter, options: FilterOptions = FilterOptions()) {
        effects.append(filter.effect)
    }

    /// Draws what `content` draws as one layer, which takes this context's opacity, blend mode, clips and filters as
    /// a whole.
    public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {
        var layer = self
        layer.effects = []
        layer.opacity = 1
        layer.blendMode = .normal
        let wrappers = self.wrappers(opacityLayer: opacity < 1)
        begin(wrappers)
        defer { end(wrappers) }
        try content(&layer)
    }

    /// The effects that wrap what this context draws next.
    private func wrappers(opacityLayer: Bool) -> [DisplayListContent] {
        var result: [DisplayListContent] = []
        if blendMode != .normal { result.append(.beginBlend(blendMode)) }
        result += effects
        if opacityLayer { result.append(.beginOpacity(opacity)) }
        return result
    }

    private func begin(_ wrappers: [DisplayListContent]) {
        for effect in wrappers { recorder.items.append(item(.zero, .zero, payload: 6, effect)) }
    }

    private func end(_ wrappers: [DisplayListContent]) {
        for _ in wrappers { recorder.items.append(item(.zero, .zero, payload: 6, .endEffect)) }
    }

    /// Records `items` inside this context's blend mode, clips and filters; with `opacityLayer`, inside its opacity
    /// too, for what cannot take the opacity in its own colors.
    private func record(_ items: [DisplayListItem], opacityLayer: Bool = false) {
        let wrappers = self.wrappers(opacityLayer: opacityLayer && opacity < 1)
        begin(wrappers)
        recorder.items += items
        end(wrappers)
    }

    private func item(_ origin: LayoutPoint, _ size: LayoutSize, payload: Int, _ content: DisplayListContent) -> DisplayListItem {
        DisplayListItem(frame: origin, size: size, version: DisplayVersion(value: 1), identity: 0, payload: payload,
                        content: content)
    }

    // MARK: Paths

    /// Fills a path.
    public mutating func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        guard !path.elements.isEmpty else { return }
        let placed = transformed(path)
        let bounds = placed.boundingRect
        let (color, gradient) = paint(shading, in: bounds)
        if style.isEOFilled || !style.isAntialiased {
            // Only a clip knows the even-odd rule and drawing without antialiasing.
            var fill = item(bounds.origin, bounds.size, payload: 5,
                            .fillRect(colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3))
            fill.foregroundGradient = gradient
            let clip = item(.zero, .zero, payload: 6, .beginClip(
                cornerRadius: 0, isEllipse: false, elements: placed.elements, isEOFilled: style.isEOFilled,
                antialiased: style.isAntialiased))
            record([clip, fill, item(.zero, .zero, payload: 6, .endEffect)])
            return
        }
        var filled = item(bounds.origin, bounds.size, payload: 5, .path(
            description: "Canvas path", colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
            isStroke: false, lineWidth: 1, elements: placed.elements))
        filled.foregroundGradient = gradient
        record([filled])
    }

    /// Strokes a path with a stroke style.
    public mutating func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        guard !path.elements.isEmpty else { return }
        let placed = transformed(path)
        let bounds = placed.boundingRect
        let (color, gradient) = paint(shading, in: bounds)
        var scaled = style
        scaled.lineWidth *= lengthScale
        scaled.dash = style.dash.map { $0 * lengthScale }
        scaled.dashPhase *= lengthScale
        var stroked = item(bounds.origin, bounds.size, payload: 5, .path(
            description: "Canvas path", colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
            isStroke: true, lineWidth: scaled.lineWidth, elements: placed.elements))
        stroked.foregroundGradient = gradient
        stroked.strokeStyle = scaled
        record([stroked])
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
    private func paint(_ shading: Shading, in bounds: LayoutRect) -> ((Double, Double, Double, Double), DisplayListContent?) {
        func unit(_ p: LayoutPoint) -> (Double, Double) {
            let q = apply(p)
            return (bounds.width > 0 ? (q.x - bounds.origin.x) / bounds.width : 0,
                    bounds.height > 0 ? (q.y - bounds.origin.y) / bounds.height : 0)
        }
        func faded(_ gradient: Gradient) -> [Gradient.Stop] {
            gradient.stops.map { Gradient.Stop(color: Color(red: $0.color.red, green: $0.color.green, blue: $0.color.blue, opacity: $0.color.opacity * opacity), location: $0.location) }
        }
        var color = environment.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
        var gradient: DisplayListContent?
        switch shading.kind {
        case let .color(value):
            color = value
        case let .style(style):
            if let value = style.color { color = value }
            gradient = style.gradient
        case .foreground:
            gradient = environment.foregroundStyle.gradient
        case let .linear(value, start, end):
            let (sx, sy) = unit(start), (ex, ey) = unit(end)
            let stops = faded(value)
            gradient = .linearGradient(startX: sx, startY: sy, endX: ex, endY: ey, stopCount: stops.count, stops: stops)
        case let .radial(value, center, startRadius, endRadius):
            let (cx, cy) = unit(center)
            gradient = .radialGradient(centerX: cx, centerY: cy, startRadius: startRadius * lengthScale,
                                       endRadius: endRadius * lengthScale, stops: faded(value))
        case let .conic(value, center, angle):
            let (cx, cy) = unit(center)
            gradient = .conicGradient(centerX: cx, centerY: cy, angle: angle.radians + Foundation.atan2(b, a),
                                      stops: faded(value))
        }
        return ((color.red, color.green, color.blue, color.opacity * opacity), gradient)
    }

    // MARK: Text

    /// Text with this context's font and colors, measured with its environment.
    public func resolve(_ text: Text) -> ResolvedText {
        ResolvedText(text: text.inheriting(font: environment.font, color: environment.foregroundStyle.color),
                     measurer: environment.textMeasurer, shading: .foreground)
    }

    /// Draws text so that its `anchor` point sits on `point`.
    @_disfavoredOverload
    public mutating func draw(_ text: Text, at point: LayoutPoint, anchor: UnitPoint = .center) {
        draw(resolve(text), at: point, anchor: anchor)
    }

    /// Draws text so that its `anchor` point sits on a `CGPoint`.
    public mutating func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(text, at: LayoutPoint(x: Double(point.x), y: Double(point.y)), anchor: anchor)
    }

    /// Draws text inside a rectangle, starting at its top leading corner.
    @_disfavoredOverload
    public mutating func draw(_ text: Text, in rect: LayoutRect) {
        draw(resolve(text), in: rect)
    }

    /// Draws text inside a `CGRect`, starting at its top leading corner.
    public mutating func draw(_ text: Text, in rect: CGRect) {
        draw(text, in: LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                                  width: Double(rect.size.width), height: Double(rect.size.height)))
    }

    /// Draws resolved text so that its `anchor` point sits on `point`.
    public mutating func draw(_ text: ResolvedText, at point: LayoutPoint, anchor: UnitPoint = .center) {
        let size = text.measure(in: LayoutSize(width: .infinity, height: .infinity))
        let at = apply(point)
        record(text, in: LayoutRect(x: at.x - size.width * anchor.x, y: at.y - size.height * anchor.y,
                                     width: size.width, height: size.height))
    }

    /// Draws resolved text inside a rectangle, starting at its top leading corner.
    public mutating func draw(_ text: ResolvedText, in rect: LayoutRect) {
        let origin = apply(rect.origin)
        let size = text.measure(in: LayoutSize(width: rect.width, height: .infinity))
        record(text, in: LayoutRect(x: origin.x, y: origin.y, width: size.width, height: size.height))
    }

    private mutating func record(_ resolved: ResolvedText, in rect: LayoutRect) {
        let text = resolved.text
        let font = Font.resolve(text.resolvedFont)
        var color = text.resolvedColor ?? Color(red: 0, green: 0, blue: 0)
        var gradient: DisplayListContent?
        if case .foreground = resolved.shading.kind {} else {
            let painted = paint(resolved.shading, in: rect)
            color = Color(red: painted.0.0, green: painted.0.1, blue: painted.0.2, opacity: painted.0.3 / Swift.max(opacity, 1e-9))
            gradient = painted.1
        }
        var drawn = item(rect.origin, rect.size, payload: 1, .text(
            string: text.rawString, fontName: font.name, fontSize: font.size * lengthScale,
            isBold: text.isBold || font.isBold, isItalic: text.isItalic,
            colorRed: color.red, colorGreen: color.green, colorBlue: color.blue, colorAlpha: color.opacity * opacity))
        drawn.foregroundGradient = gradient
        record([drawn])
    }

    // MARK: Images

    /// An image with its size in this context's environment.
    public func resolve(_ image: Image) -> ResolvedImage {
        let scale = image.scale == .small ? 0.8 : image.scale == .large ? 1.25 : 1
        let pointSize = Font.resolve(environment.font).size * scale
        let size: LayoutSize
        if case let .loaded(data) = image.storage {
            size = LayoutSize(width: data.width, height: data.height)
        } else {
            size = environment.imageProvider.size(of: image.storage, pointSize: pointSize) ?? LayoutSize(width: 24, height: 24)
        }
        let isTemplate = if case .system = image.storage { true } else { false }
        return ResolvedImage(image: image, pointSize: pointSize, size: size, baseline: size.height,
                             shading: isTemplate ? .foreground : nil)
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

    /// Draws a resolved image so that it fills `rect`. A turned context draws it upright in the rectangle that
    /// holds the turned one.
    public mutating func draw(_ image: ResolvedImage, in rect: LayoutRect, style: FillStyle = FillStyle()) {
        let placed = transformed(rect)
        let content: DisplayListContent
        var gradient: DisplayListContent?
        switch image.image.storage {
        case let .named(name, bundle):
            content = .image(name: name, bundle: bundle, isSystem: false)
        case let .loaded(data):
            content = .encodedImage(data)
        case let .system(name):
            var color = environment.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
            if let shading = image.shading {
                let painted = paint(shading, in: placed)
                color = Color(red: painted.0.0, green: painted.0.1, blue: painted.0.2, opacity: painted.0.3)
                gradient = painted.1
            }
            content = .symbol(name: name, pointSize: placed.height, red: color.red, green: color.green, blue: color.blue,
                              alpha: color.opacity, mode: environment.symbolRenderingMode)
        }
        var drawn = item(placed.origin, placed.size, payload: 2, content)
        drawn.foregroundGradient = gradient
        let takesOpacity = if case .symbol = content { true } else { false }
        record([drawn], opacityLayer: !takesOpacity)
    }
}

/// A view that provides an immediate-mode 2D drawing canvas (`SwiftUI.Canvas`).
///
/// The canvas takes all the space it is offered (10×10 when a side is unspecified)
/// and runs its renderer each time it is drawn. Symbols are not drawn yet.
public struct Canvas<Symbols: View>: View {
    public typealias Body = Never

    private let renderer: @Sendable (inout GraphicsContext, LayoutSize) -> Void
    private let symbols: Symbols

    @_disfavoredOverload
    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, LayoutSize) -> Void,
        @ViewBuilder symbols: () -> Symbols
    ) {
        self.renderer = renderer
        self.symbols = symbols()
    }

    public var body: Never {
        fatalError("Canvas.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let canvas = source.value
            let values = environment.value
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in
                    LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
                },
                draw: { frame in
                    var context = GraphicsContext(environment: values)
                    canvas.renderer(&context, frame.size)
                    return context.finish().map { item in
                        var item = item
                        item.frame = LayoutPoint(x: item.frame.x + frame.origin.x, y: item.frame.y + frame.origin.y)
                        item.identity = identity
                        return item
                    }
                })
        }
    }
}
extension Canvas {
    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, CGSize) -> Void,
        @ViewBuilder symbols: () -> Symbols
    ) {
        self.init(
            opaque: opaque,
            colorMode: colorMode,
            rendersAsynchronously: rendersAsynchronously,
            renderer: { (context: inout GraphicsContext, size: LayoutSize) in
                renderer(&context, CGSize(width: size.width, height: size.height))
            },
            symbols: symbols
        )
    }
}
extension Canvas where Symbols == EmptyView {
    @_disfavoredOverload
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

    public init(
        opaque: Bool = false,
        colorMode: ColorRenderingMode = .nonLinear,
        rendersAsynchronously: Bool = false,
        renderer: @escaping @Sendable (inout GraphicsContext, CGSize) -> Void
    ) {
        self.init(
            opaque: opaque,
            colorMode: colorMode,
            rendersAsynchronously: rendersAsynchronously,
            renderer: { (context: inout GraphicsContext, size: LayoutSize) in
                renderer(&context, CGSize(width: size.width, height: size.height))
            },
            symbols: { EmptyView() }
        )
    }
}
