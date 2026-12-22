import AtomicGraph
@_spi(Host) import AtomicRender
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
public struct Image: View, Equatable, Sendable {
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
            let scale = imageScale == .small ? 0.8 : imageScale == .large ? 1.25 : 1
            // A window's toolbar draws its symbols at 16 points, as SwiftUI's does; the ones given a smaller font,
            // such as a menu's arrow, keep it.
            let font = Font.resolve(values.font)
            let fontSize = font.size
            let weight = symbolWeight(font, in: values)
            let pointSize = (values._isInToolbar && fontSize >= 12 ? 16 : fontSize) * scale
            let color = values.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
            // The variants of the environment pick the symbol drawn.
            var storage = img.storage
            if case .system(let name) = storage { storage = .system(values.symbolVariants.applied(to: name)) }
            let intrinsic: LayoutSize
            if let drawing = img.drawing {
                intrinsic = drawing.size
            } else if case .loaded(let image) = storage {
                intrinsic = LayoutSize(width: image.width, height: image.height)
            } else {
                intrinsic = values.imageProvider.size(of: storage, pointSize: pointSize, weight: weight)
                    ?? LayoutSize(width: 24, height: 24)
            }
            let redacted = values.obscuresContent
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
            let style = img.style(in: values, intrinsic: intrinsic)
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
                    if !redacted, style?.tint != nil { item.foregroundGradient = values.foregroundStyle.gradient }
                    if !redacted, case .system = storage {
                        item.textStyle.weight = weight
                        item.foregroundGradient = values.foregroundStyle.gradient
                        // A gradient symbol is drawn with a gradient made from its color.
                        if item.foregroundGradient == nil, values.symbolColorRenderingMode == .gradient {
                            item.foregroundGradient = AnyShapeStyle(color.gradient).gradient
                        }
                    }
                    return [item]
                })
            if case .system = storage, !img.isResizable, let spacing = values.imageProvider.spacing(pointSize: pointSize) {
                node.spacingSource = .made { .text(spacing) }
            }
            if case .system = storage, !img.isResizable {
                let provider = values.imageProvider, measurer = values.textMeasurer
                func baseline(_ dimensions: ViewDimensions) -> Double {
                    provider.symbolBaseline(of: storage, pointSize: pointSize, weight: weight) ?? dimensions.height
                }
                node.alignmentGuides[VerticalAlignment.firstTextBaseline.guide] = baseline
                node.alignmentGuides[VerticalAlignment.lastTextBaseline.guide] = baseline
                node.alignmentGuides[VerticalAlignment._capitalCenter.guide] = { dimensions in
                    guard let height = measurer.capHeight(of: values.font) else { return dimensions.height / 2 }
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
    @_disfavoredOverload
    public init(size: LayoutSize, label: Text? = nil, opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear,
                renderer: @escaping @Sendable (inout GraphicsContext) -> Void) {
        self.init(_loaded: _ImageData(Data(), width: size.width, height: size.height))
        self.label = label
        drawing = Drawing(size: size, isOpaque: opaque, draws: renderer)
    }

    #if canImport(CoreGraphics)
    public init(size: CoreGraphics.CGSize, label: Text? = nil, opaque: Bool = false,
                colorMode: ColorRenderingMode = .nonLinear,
                renderer: @escaping @Sendable (inout GraphicsContext) -> Void) {
        self.init(size: LayoutSize(width: Double(size.width), height: Double(size.height)), label: label, opaque: opaque,
                  colorMode: colorMode, renderer: renderer)
    }

    /// An image made from the pixels of another (`SwiftUI.Image.init(_:scale:orientation:label:)`).
    public init(_ cgImage: CoreGraphics.CGImage, scale: CoreGraphics.CGFloat, orientation: Orientation = .up, label: Text) {
        self.init(decorative: cgImage, scale: scale, orientation: orientation)
        self.label = label
    }

    /// The same without a label (`SwiftUI.Image.init(decorative:scale:orientation:)`).
    public init(decorative cgImage: CoreGraphics.CGImage, scale: CoreGraphics.CGFloat, orientation: Orientation = .up) {
        let bitmap = RenderBitmap(cgImage, orientation: orientation.exif)
        let isTurned = orientation.exif >= 5
        let width = Double(isTurned ? cgImage.height : cgImage.width) / Double(scale)
        let height = Double(isTurned ? cgImage.width : cgImage.height) / Double(scale)
        self.init(_loaded: _ImageData(bitmap, width: width, height: height))
    }
    #endif

    /// How it is drawn when that is more than its pixels stretched over its frame.
    func style(in values: EnvironmentValues, intrinsic: LayoutSize) -> _ImageStyle? {
        var style = _ImageStyle()
        style.interpolation = givenInterpolation
        style.isAntialiased = isAntialiased
        style.variableValue = variableValue
        if case .system = storage { return style == _ImageStyle() ? nil : style }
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
            return item
        }
        return [marker(.beginClip(cornerRadius: 0, isEllipse: false))] + drawn + [marker(.endEffect)]
    }
}

/// How an image item is drawn when that is more than its pixels stretched over its frame.
struct _ImageStyle: Equatable {
    var interpolation: Image.Interpolation?
    var isAntialiased = true
    var slices: RenderImage.Slices?
    /// The color it is a stencil for.
    var tint: Color?
    var variableValue: Double?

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
        image.tint = tint.map { RenderColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: $0.opacity) }
    }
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

extension View {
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
    /// How far below its top the baseline of a symbol is, or `nil` when it is not known.
    func symbolBaseline(of image: Image.Storage, pointSize: Double, weight: Double?) -> Double?
}

extension PlatformImageProvider {
    public func size(of image: Image.Storage, pointSize: Double, weight: Double?) -> LayoutSize? {
        size(of: image, pointSize: pointSize)
    }

    public func spacing(pointSize: Double) -> TextSpacing? { nil }

    public func symbolBaseline(of image: Image.Storage, pointSize: Double, weight: Double?) -> Double? { nil }
}

/// The weight of a symbol next to text in `font`, or `nil` when it is the regular one.
func symbolWeight(_ font: Font.Resolved, in values: EnvironmentValues) -> Double? {
    let weight = values._textWeight ?? (values.textBold == true ? font.emphasizedWeight : font.weight)
    return weight == .regular ? nil : weight.value
}

private struct UnknownImages: PlatformImageProvider {
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize? { nil }
}

extension EnvironmentValues {
    private struct ImageProviderKey: EnvironmentKey {
        static let defaultValue: any PlatformImageProvider = UnknownImages()
    }

    /// Where the sizes of images come from. A host that draws them sets the provider that matches its drawing.
    public var imageProvider: any PlatformImageProvider {
        get { self[ImageProviderKey.self] }
        set { self[ImageProviderKey.self] = newValue }
    }
}
