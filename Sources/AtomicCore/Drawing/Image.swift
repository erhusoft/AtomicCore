import AtomicGraph
@_spi(Host) import AtomicRender
import AtomicGraphicsCompatibility
import Foundation

/// An image that was read while the app ran, as it arrived, with the size it takes.
public final class _ImageData: Equatable, Sendable {
    public let data: Data
    /// The pixels, when they were already decoded; the data is empty then.
    @_spi(Host) public let bitmap: RenderBitmap?
    public let width: Double
    public let height: Double
    /// Whether only the shape of the image counts, as that of a template does.
    @_spi(Host) public let isTemplate: Bool

    public init(_ data: Data, width: Double, height: Double) {
        self.data = data
        self.bitmap = nil
        self.width = width
        self.height = height
        self.isTemplate = false
    }

    @_spi(Host) public init(_ bitmap: RenderBitmap, width: Double, height: Double, isTemplate: Bool = false) {
        self.data = Data()
        self.bitmap = bitmap
        self.width = width
        self.height = height
        self.isTemplate = isTemplate
    }

    /// Comparing the bytes on every render would cost too much; each load is its own image.
    public static func == (lhs: _ImageData, rhs: _ImageData) -> Bool {
        lhs === rhs
    }
}

/// A view that displays an image (`SwiftUI.Image`).
public struct Image: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    /// What an image set among letters takes from around them.
    struct Surroundings: Equatable, Sendable {
        var scale = 1.0
        var isDark = false
    }
    var surroundings = Surroundings()

    public enum Storage: Equatable, Sendable {
        case named(String, bundle: String?)
        case system(String)
        case loaded(_ImageData)
    }

    /// How an image draws the pixels it does not have (`SwiftUI.Image.Interpolation`).
    public enum Interpolation: Sendable {
        case none
        case low
        case medium
        case high
    }

    /// Whether an image draws its own colors or is a stencil for the foreground style
    /// (`SwiftUI.Image.TemplateRenderingMode`).
    public enum TemplateRenderingMode: Sendable {
        case template
        case original
    }

    /// How the stored pixels of an image are turned from how they are seen (`SwiftUI.Image.Orientation`).
    public enum Orientation: UInt8, CaseIterable, Hashable, Sendable {
        case up
        case upMirrored
        case down
        case downMirrored
        case left
        case leftMirrored
        case right
        case rightMirrored

        /// The number EXIF gives it.
        @_spi(Host) public var exif: Int {
            switch self {
            case .up: 1
            case .upMirrored: 2
            case .down: 3
            case .downMirrored: 4
            case .leftMirrored: 5
            case .right: 6
            case .rightMirrored: 7
            case .left: 8
            }
        }
    }

    /// How bright an image may be next to the rest (`SwiftUI.Image.DynamicRange`). Every image is drawn as standard.
    public struct DynamicRange: Hashable, Sendable {
        private let rank: UInt8
        public static let standard = DynamicRange(rank: 0)
        public static let constrainedHigh = DynamicRange(rank: 1)
        public static let high = DynamicRange(rank: 2)
    }

    /// Draws an image in a context of its own.
    final class Drawing: Equatable, Sendable {
        let size: LayoutSize
        let isOpaque: Bool
        let draws: @Sendable (inout GraphicsContext) -> Void

        init(size: LayoutSize, isOpaque: Bool, draws: @escaping @Sendable (inout GraphicsContext) -> Void) {
            self.size = size
            self.isOpaque = isOpaque
            self.draws = draws
        }

        static func == (lhs: Drawing, rhs: Drawing) -> Bool { lhs === rhs }
    }

    public enum Scale: Equatable, Sendable {
        case small
        case medium
        case large
    }

    public enum ResizingMode: Equatable, Sendable {
        case stretch
        case tile
    }

    public var storage: Storage
    public var label: Text?
    public var isResizable: Bool
    public var capInsets: EdgeInsets
    public var resizingMode: ResizingMode
    var givenScale: Scale?
    var givenInterpolation: Interpolation?
    var givenRenderingMode: TemplateRenderingMode?
    var givenSymbolMode: SymbolRenderingMode?
    var isAntialiased = true
    /// How much of a variable symbol is on, from 0 to 1.
    var variableValue: Double?
    var drawing: Drawing?
    /// How large a symbol is for the text it goes with; the one of its surroundings unless it has its own.
    public var scale: Scale {
        get { givenScale ?? .medium }
        set { givenScale = newValue }
    }

    public init(_ name: String, bundle: String? = nil) {
        self.storage = .named(name, bundle: bundle)
        self.label = Text(name)
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
    }

    public init(systemName: String) {
        self.storage = .system(systemName)
        self.label = Text(systemName)
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
    }

    /// An image made from bytes, such as one that was downloaded.
    public init(_loaded image: _ImageData) {
        self.storage = .loaded(image)
        self.label = nil
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
    }

    public init(decorative name: String, bundle: String? = nil) {
        self.storage = .named(name, bundle: bundle)
        self.label = nil
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
    }

    public var body: Never {
        fatalError("Image is a primitive View")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Image>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let img = source.value
            let values = environment.value
            let identity = displayIdentity(source.id)
            let imageScale = img.givenScale ?? values.imageScale
            let font = Font.resolve(values._textFont)
            // In a control of a toolbar all are alike, a little heavier in the large ones.
            let weight = values._toolbarSymbolSize == nil ? symbolWeight(font, in: values) : values.controlSize == .large ? 500 : nil
            var pointSize = values._toolbarSymbolSize ?? font.size
            let color = values.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
            // The variants of the environment pick the symbol drawn.
            var storage = img.storage
            if case .system(let name) = storage { storage = .system(values.symbolVariants.applied(to: name)) }
            var symbol: SymbolMetrics?
            if case .system(let name) = storage {
                symbol = values.imageProvider.symbol(named: name, pointSize: pointSize, weight: weight ?? 400, imageScale: imageScale,
                                                     scale: values.displayScale)
                // Without the symbol's own drawing for the scale, the usual one is made smaller or larger.
                if symbol == nil { pointSize *= imageScale.factor }
            }
            let intrinsic: LayoutSize
            if let drawing = img.drawing {
                intrinsic = drawing.size
            } else if let symbol {
                // One that changes its size has no space around: its outline fills the frame.
                intrinsic = img.isResizable ? symbol.box : symbol.size
            } else if case .loaded(let image) = storage {
                intrinsic = LayoutSize(width: image.width, height: image.height)
            } else {
                intrinsic = values.imageProvider.size(of: storage, pointSize: pointSize, weight: weight)
                    ?? LayoutSize(width: 24, height: 24)
            }
            let redacted = values.obscuresContent
            // A symbol is read as the platform calls it, unless it was given a label.
            let label = if case .system(let name) = img.storage, img.label?.rawString == name { String?.none }
                else { img.label?.rawString ?? "" }
            let content: DisplayListContent
            switch storage {
            case .named(let name, let bundle):
                content = .image(name: name, bundle: bundle, isSystem: false)
            case .loaded(let image):
                content = .encodedImage(image)
            case .system(let name):
                content = .symbol(
                    name: name, pointSize: pointSize,
                    red: color.red, green: color.green, blue: color.blue, alpha: color.opacity,
                    mode: img.givenSymbolMode ?? values.symbolRenderingMode)
            }
            var style = img.style(in: values, intrinsic: intrinsic)
            if let symbol {
                style = values.symbolStyle(style, ink: symbol.ink(filling: img.isResizable, isInView: true), scale: imageScale, mode: img.givenSymbolMode)
            }
            let node = LayoutEngineBox(
                measure: { proposal in img.sizeThatFits(proposal: proposal, intrinsicSize: intrinsic) },
                draw: { frame in
                    let size = img.sizeThatFits(
                        proposal: ProposedLayoutSize(width: frame.width, height: frame.height),
                        intrinsicSize: intrinsic)
                    if let drawing = img.drawing, !redacted {
                        return drawing.items(in: LayoutRect(origin: frame.origin, size: size), environment: values,
                                             identity: identity)
                    }
                    var item = DisplayListItem(
                        frame: frame.origin,
                        size: size,
                        version: DisplayVersion(value: 1),
                        identity: identity,
                        payload: 2,
                        content: redacted ? .redactionPlaceholder(size: size, color: color) : content)
                    if !redacted { item.imageStyle = style }
                    item.accessibilityLabel = redacted ? "" : label
                    if !redacted, style?.tint != nil { item.foregroundGradient = values.foregroundStyle.gradient }
                    if !redacted, case .system = storage {
                        item.textStyle.weight = weight
                        item.foregroundGradient = values.foregroundStyle.gradient
                        // A gradient symbol is drawn with a gradient made from its color.
                        if item.foregroundGradient == nil, values.symbolColorRenderingMode == .gradient {
                            item.foregroundGradient = AnyShapeStyle(color.gradient).gradient
                        }
                    }
                    let foreground = values.foregroundStyle
                    guard !foreground.shadows.isEmpty, !redacted, style?.tint != nil || content.isSymbol else { return [item] }
                    return shadowed([item], opacity: item.foregroundGradient == nil ? color.opacity : 1, isOpaque: foreground.isOpaque, by: foreground.shadows,
                                    in: LayoutRect(origin: frame.origin, size: size), identity: identity) { size in
                        var stencil = item.stencil
                        (stencil.frame, stencil.size) = (.zero, size)
                        return [stencil]
                    }
                })
            if case .system = storage, !img.isResizable, let spacing = values.imageProvider.spacing(pointSize: pointSize) {
                node.spacingSource = .made { .text(spacing) }
            }
            if case .system = storage, !img.isResizable {
                let measurer = values.textMeasurer
                func baseline(_ dimensions: ViewDimensions) -> CGFloat { symbol?.baseline ?? dimensions.height }
                node.alignmentGuides[VerticalAlignment.firstTextBaseline.guide] = baseline
                node.alignmentGuides[VerticalAlignment.lastTextBaseline.guide] = baseline
                node.alignmentGuides[VerticalAlignment._capitalCenter.guide] = { dimensions in
                    guard let height = measurer.capHeight(of: values._textFont) else { return dimensions.height / 2 }
                    return baseline(dimensions) - height.rounded() / 2
                }
            }
            return node
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Image>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }

    /// Calculates the size of this image given a proposed size and intrinsic image metrics.
    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        intrinsicSize: LayoutSize = LayoutSize(width: 24, height: 24)
    ) -> LayoutSize {
        if isResizable {
            return LayoutSize(
                width: proposal.width ?? intrinsicSize.width,
                height: proposal.height ?? intrinsicSize.height
            )
        }
        return intrinsicSize
    }

    public func resizable(
        capInsets: EdgeInsets = EdgeInsets(),
        resizingMode: ResizingMode = .stretch
    ) -> Image {
        var copy = self
        copy.isResizable = true
        copy.capInsets = capInsets
        copy.resizingMode = resizingMode
        return copy
    }

    public func imageScale(_ scale: Scale) -> Image {
        var copy = self
        copy.scale = scale
        return copy
    }
}

extension Image {
    /// Sets how the pixels the image does not have are made up (`SwiftUI.Image.interpolation(_:)`).
    public func interpolation(_ interpolation: Interpolation) -> Image {
        var copy = self
        copy.givenInterpolation = interpolation
        return copy
    }

    /// Sets whether the edges of the image are smoothed (`SwiftUI.Image.antialiased(_:)`).
    public func antialiased(_ isAntialiased: Bool) -> Image {
        var copy = self
        copy.isAntialiased = isAntialiased
        return copy
    }

    /// Sets whether the image draws its colors or takes the foreground style (`SwiftUI.Image.renderingMode(_:)`).
    public func renderingMode(_ renderingMode: TemplateRenderingMode?) -> Image {
        var copy = self
        copy.givenRenderingMode = renderingMode
        return copy
    }

    /// Sets how the layers of a symbol are colored (`SwiftUI.Image.symbolRenderingMode(_:)`).
    public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> Image {
        var copy = self
        // The innermost mode wins.
        copy.givenSymbolMode = givenSymbolMode ?? mode
        return copy
    }

    /// Sets how bright the image may be (`SwiftUI.Image.allowedDynamicRange(_:)`). Images are drawn as standard ones.
    public func allowedDynamicRange(_ range: DynamicRange?) -> Image { self }

    /// A system symbol with only a part of its layers on (`SwiftUI.Image.init(systemName:variableValue:)`).
    public init(systemName: String, variableValue: Double?) {
        self.init(systemName: systemName)
        self.variableValue = variableValue
    }

    /// An image with a label for assistive technologies (`SwiftUI.Image.init(_:bundle:label:)`).
    public init(_ name: String, bundle: Bundle? = nil, label: Text) {
        self.init(name, bundle: bundle?.bundleIdentifier ?? bundle?.bundlePath)
        self.label = label
    }

    /// An image of a bundle (`SwiftUI.Image.init(_:bundle:)`).
    @_disfavoredOverload
    public init(_ name: String, bundle: Bundle?) {
        self.init(name, bundle: bundle?.bundleIdentifier ?? bundle?.bundlePath)
    }

    /// An image that says nothing to assistive technologies (`SwiftUI.Image.init(decorative:bundle:)`).
    @_disfavoredOverload
    public init(decorative name: String, bundle: Bundle?) {
        self.init(decorative: name, bundle: bundle?.bundleIdentifier ?? bundle?.bundlePath)
    }

    public init(_ name: String, variableValue: Double?, bundle: Bundle? = nil) {
        self.init(name, bundle: bundle)
        self.variableValue = variableValue
    }

    public init(_ name: String, variableValue: Double?, bundle: Bundle? = nil, label: Text) {
        self.init(name, bundle: bundle, label: label)
        self.variableValue = variableValue
    }

    public init(decorative name: String, variableValue: Double?, bundle: Bundle? = nil) {
        self.init(decorative: name, bundle: bundle)
        self.variableValue = variableValue
    }

    /// An image that `renderer` draws in a context of that size
    /// (`SwiftUI.Image.init(size:label:opaque:colorMode:renderer:)`).
    public init(size: LayoutSize, label: Text? = nil, opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear,
                renderer: @escaping @Sendable (inout GraphicsContext) -> Void) {
        self.init(_loaded: _ImageData(Data(), width: size.width, height: size.height))
        self.label = label
        drawing = Drawing(size: size, isOpaque: opaque, draws: renderer)
    }

    /// An image made from the pixels of another (`SwiftUI.Image.init(_:scale:orientation:label:)`).
    public init(_ cgImage: CGImage, scale: CGFloat, orientation: Orientation = .up, label: Text) {
        self.init(decorative: cgImage, scale: scale, orientation: orientation)
        self.label = label
    }

    /// The same without a label (`SwiftUI.Image.init(decorative:scale:orientation:)`).
    public init(decorative cgImage: CGImage, scale: CGFloat, orientation: Orientation = .up) {
        let bitmap = RenderBitmap(cgImage, orientation: orientation.exif)
        let isTurned = orientation.exif >= 5
        let width = Double(isTurned ? cgImage.height : cgImage.width) / Double(scale)
        let height = Double(isTurned ? cgImage.width : cgImage.height) / Double(scale)
        self.init(_loaded: _ImageData(bitmap, width: width, height: height))
    }

    /// How it is drawn when that is more than its pixels stretched over its frame.
    func style(in values: EnvironmentValues, intrinsic: LayoutSize) -> _ImageStyle? {
        var style = _ImageStyle()
        style.interpolation = givenInterpolation
        style.isAntialiased = isAntialiased
        style.variableValue = variableValue
        if case .system = storage { return style == _ImageStyle() ? nil : style }
        // A named image may have its own drawing for dark views.
        if case .named = storage { style.isDark = values.colorScheme == .dark }
        if isResizable, resizingMode == .tile || capInsets != EdgeInsets() {
            style.slices = RenderImage.Slices(top: capInsets.top, left: capInsets.leading, bottom: capInsets.bottom,
                                              right: capInsets.trailing, width: intrinsic.width, height: intrinsic.height,
                                              tiles: resizingMode == .tile)
        }
        let isTemplate = if case .loaded(let image) = storage { image.isTemplate } else { false }
        if (givenRenderingMode ?? (isTemplate ? .template : .original)) == .template {
            style.tint = values.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
        }
        return style == _ImageStyle() ? nil : style
    }
}

extension Image.Drawing {
    /// What it draws, stretched over `frame`.
    func items(in frame: LayoutRect, environment: EnvironmentValues, identity: UInt32) -> [DisplayListItem] {
        var context = GraphicsContext(environment: environment)
        if size.width > 0, size.height > 0, frame.size != size {
            context.scaleBy(x: frame.width / size.width, y: frame.height / size.height)
        }
        if isOpaque { context.fill(Path(LayoutRect(origin: .zero, size: size)), with: .color(.black)) }
        draws(&context)
        func marker(_ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1), identity: identity,
                            payload: 6, content: content)
        }
        let drawn = context.finish().map { item in
            var item = item
            item.frame = LayoutPoint(x: item.frame.x + frame.origin.x, y: item.frame.y + frame.origin.y)
            item.identity = identity
            // The image goes where its frame does, on whole pixels.
            item.isPlacedExactly = false
            return item
        }
        return [marker(.beginClip(cornerRadius: 0, isEllipse: false))] + drawn + [marker(.endEffect)]
    }
}

/// How an image item is drawn when that is more than its pixels stretched over its frame.
struct _ImageStyle: Equatable {
    /// Where the outline of a symbol goes, as parts of the frame.
    var symbolInk: LayoutRect?
    /// Whether a symbol is the one for dark views.
    var isDark = false
    /// The colors of the layers of a symbol drawn in more than one.
    var palette: [Color]?
    var interpolation: Image.Interpolation?
    var isAntialiased = true
    var slices: RenderImage.Slices?
    /// The color it is a stencil for.
    var tint: Color?
    var variableValue: Double?
    var symbolScale = RenderSymbolScale.medium

    func apply(to image: inout RenderImage) {
        switch interpolation {
        case .none?: image.interpolation = .nearest
        case .low?: image.interpolation = .low
        case .medium?: image.interpolation = .medium
        case .high?, nil: image.interpolation = .high
        }
        image.isAntialiased = isAntialiased
        image.slices = slices
        image.symbolVariableValue = variableValue
        image.symbolScale = symbolScale
        image.symbolInk = symbolInk.map { RenderRect(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) }
        image.isDark = isDark
        if let palette, case let .systemSymbol(name, pointSize, tint, _) = image.source {
            image.source = .systemSymbol(name, pointSize: pointSize, tint: tint, mode: .palette(palette.map {
                RenderColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: $0.opacity)
            }))
        }
        image.tint = tint.map { RenderColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: $0.opacity) }
    }
}

extension EnvironmentValues {
    /// How a symbol with its outline in `ink` is drawn, when that is more than in one color.
    func symbolStyle(_ base: _ImageStyle?, ink: LayoutRect, scale: Image.Scale, mode: SymbolRenderingMode?) -> _ImageStyle {
        var style = base ?? _ImageStyle()
        style.symbolInk = ink
        style.symbolScale = scale.drawn
        style.isDark = colorScheme == .dark
        // Several styles color the layers, unless the symbol is told to be drawn in another way.
        let mode = mode ?? symbolRenderingMode
        let foreground = foregroundStyle
        if mode == .palette || mode == nil && !foreground.variants.isEmpty {
            // One style is for all the layers.
            style.palette = (0..<(foreground.variants.isEmpty ? 1 : 3)).compactMap { foreground.level($0).resolved(in: self).color }
        }
        return style
    }
}

extension Image.Scale {
    /// How much larger a symbol is about, when its drawing for the scale is not known.
    var factor: Double { self == .small ? 0.79 : self == .large ? 1.28 : 1 }

    @_spi(Host) public var drawn: RenderSymbolScale { self == .small ? .small : self == .large ? .large : .medium }
}

private struct ImageScaleKey: EnvironmentKey {
    static let defaultValue = Image.Scale.medium
}

extension EnvironmentValues {
    /// How large the symbols within are for their font (`SwiftUI.EnvironmentValues.imageScale`).
    public var imageScale: Image.Scale {
        get { self[ImageScaleKey.self] }
        set { self[ImageScaleKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Sets how large the symbols in this view are for their font (`SwiftUI.View.imageScale(_:)`).
    nonisolated public func imageScale(_ scale: Image.Scale) -> some View { environment(\.imageScale, scale) }
}

/// What the platform knows about the images it draws.
public protocol PlatformImageProvider: Sendable {
    /// The natural size of the image, or `nil` when it is not known. `pointSize` applies to symbols.
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize?
    /// The same with the weight of a symbol, from 100 to 900, when it is not the regular one.
    func size(of image: Image.Storage, pointSize: Double, weight: Double?) -> LayoutSize?
    /// The space a symbol of that size wants around it in a stack that sets none, or `nil` for the standard one.
    func spacing(pointSize: Double) -> TextSpacing?
    /// How a symbol of that weight, from 100 to 900, is on a screen of `scale` pixels per point, or `nil` when it is not known.
    func symbol(named name: String, pointSize: Double, weight: Double, imageScale: Image.Scale, scale: Double) -> SymbolMetrics?
}

/// The sizes of a symbol, and where in it something is drawn.
public struct SymbolMetrics: Sendable {
    /// The size of the symbol, with the space it keeps around.
    public var size: LayoutSize
    /// How far below its top its baseline is.
    public var baseline: Double
    /// Where the outline is in it.
    public var ink: LayoutRect
    /// The room the outline takes by itself, and how far below its top the baseline is.
    public var box: LayoutSize
    public var boxBaseline: Double

    public init(size: LayoutSize, baseline: Double, ink: LayoutRect, box: LayoutSize, boxBaseline: Double) {
        self.size = size
        self.baseline = baseline
        self.ink = ink
        self.box = box
        self.boxBaseline = boxBaseline
    }

    /// Where the outline is in a symbol drawn with the space around it, or in one that fills its frame, as parts of it.
    ///
    /// The outline ends somewhere in the last of the whole pixels it takes: what is left of them is under it in texts and
    /// canvases, and over it in image views [O].
    func ink(filling: Bool, isInView: Bool) -> LayoutRect {
        let whole = filling ? box : size
        var origin = filling ? LayoutPoint.zero : ink.origin
        if isInView { origin.y += box.height - ink.height }
        return LayoutRect(x: origin.x / whole.width, y: origin.y / whole.height, width: ink.width / whole.width, height: ink.height / whole.height)
    }
}

extension PlatformImageProvider {
    public func size(of image: Image.Storage, pointSize: Double, weight: Double?) -> LayoutSize? {
        size(of: image, pointSize: pointSize)
    }

    public func spacing(pointSize: Double) -> TextSpacing? { nil }

    public func symbol(named name: String, pointSize: Double, weight: Double, imageScale: Image.Scale, scale: Double) -> SymbolMetrics? { nil }
}

/// The weight of a symbol next to text in `font`, or `nil` when it is the regular one.
func symbolWeight(_ font: Font.Resolved, in values: EnvironmentValues) -> Double? {
    var modifier = Text.Modifier()
    (modifier.bold, modifier.weight, modifier.isBoldInside) = (values.textBold, values._textWeight.map { $0 }, values._isBoldInside)
    let weight = [modifier].weight(of: font)
    return weight == .regular ? nil : weight.value
}

private struct UnknownImages: PlatformImageProvider {
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize? { nil }
}

extension EnvironmentValues {
    private struct ImageProviderKey: EnvironmentKey {
        static let defaultValue: any PlatformImageProvider = UnknownImages()
        static func _valuesEqual(_ lhs: any PlatformImageProvider, _ rhs: any PlatformImageProvider) -> Bool { isSameTool(lhs, rhs) }
    }

    /// Where the sizes of images come from. A host that draws them sets the provider that matches its drawing.
    public var imageProvider: any PlatformImageProvider {
        get { self[ImageProviderKey.self] }
        set { self[ImageProviderKey.self] = newValue }
    }
}
