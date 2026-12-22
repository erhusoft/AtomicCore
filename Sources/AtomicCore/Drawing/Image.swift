import AtomicGraph
import Foundation

/// An image that was read while the app ran, as it arrived, with the size it takes.
public final class _ImageData: Equatable, Sendable {
    public let data: Data
    public let width: Double
    public let height: Double

    public init(_ data: Data, width: Double, height: Double) {
        self.data = data
        self.width = width
        self.height = height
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
    public var scale: Scale

    public init(_ name: String, bundle: String? = nil) {
        self.storage = .named(name, bundle: bundle)
        self.label = Text(name)
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
        self.scale = .medium
    }

    public init(systemName: String) {
        self.storage = .system(systemName)
        self.label = Text(systemName)
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
        self.scale = .medium
    }

    /// An image made from bytes, such as one that was downloaded.
    public init(_loaded image: _ImageData) {
        self.storage = .loaded(image)
        self.label = nil
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
        self.scale = .medium
    }

    public init(decorative name: String, bundle: String? = nil) {
        self.storage = .named(name, bundle: bundle)
        self.label = nil
        self.isResizable = false
        self.capInsets = EdgeInsets()
        self.resizingMode = .stretch
        self.scale = .medium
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
            let scale = img.scale == .small ? 0.8 : img.scale == .large ? 1.25 : 1
            // A window's toolbar draws its symbols at 16 points, as SwiftUI's does; the ones given a smaller font,
            // such as a menu's arrow, keep it.
            let fontSize = Font.resolve(values.font).size
            let pointSize = (values._isInToolbar && fontSize >= 12 ? 16 : fontSize) * scale
            let color = values.foregroundStyle.color ?? Color(red: 0, green: 0, blue: 0)
            // The variants of the environment pick the symbol drawn.
            var storage = img.storage
            if case .system(let name) = storage { storage = .system(values.symbolVariants.applied(to: name)) }
            let intrinsic: LayoutSize
            if case .loaded(let image) = storage {
                intrinsic = LayoutSize(width: image.width, height: image.height)
            } else {
                intrinsic = values.imageProvider.size(of: storage, pointSize: pointSize)
                    ?? LayoutSize(width: 24, height: 24)
            }
            let redacted = values.redactionReasons.obscuresContent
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
                    mode: values.symbolRenderingMode)
            }
            return LayoutEngineBox(
                measure: { proposal in img.sizeThatFits(proposal: proposal, intrinsicSize: intrinsic) },
                draw: { frame in
                    let size = img.sizeThatFits(
                        proposal: ProposedLayoutSize(width: frame.width, height: frame.height),
                        intrinsicSize: intrinsic)
                    var item = DisplayListItem(
                        frame: frame.origin,
                        size: size,
                        version: DisplayVersion(value: 1),
                        identity: identity,
                        payload: 2,
                        content: redacted ? .redactionPlaceholder(size: size, color: color) : content)
                    if !redacted, case .system = storage {
                        item.foregroundGradient = values.foregroundStyle.gradient
                        // A gradient symbol is drawn with a gradient made from its color.
                        if item.foregroundGradient == nil, values.symbolColorRenderingMode == .gradient {
                            item.foregroundGradient = AnyShapeStyle(color.gradient).gradient
                        }
                    }
                    return [item]
                })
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

/// What the platform knows about the images it draws.
public protocol PlatformImageProvider: Sendable {
    /// The natural size of the image, or `nil` when it is not known. `pointSize` applies to symbols.
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize?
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
