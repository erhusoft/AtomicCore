import SwiftAttributeGraph

/// A view that displays an image (`SwiftUI.Image`).
public struct Image: View, Equatable, Sendable {
    public enum Storage: Equatable, Sendable {
        case named(String, bundle: String?)
        case system(String)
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
        var outputs = _ViewOutputs()
        let graph = inputs.owner.graph

        let engine = LayoutEngineBox { proposal in
            let img = graph.value(of: view.value)
            return img.sizeThatFits(proposal: proposal)
        }
        outputs[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: engine, generation: 1))

        let img = graph.value(of: view.value)
        let item = DisplayListItem(
            frame: LayoutPoint(x: 0, y: 0),
            size: engine.size(ProposedLayoutSize.unspecified),
            version: DisplayVersion(value: 1),
            identity: UInt32(truncatingIfNeeded: view.value.id.rawValue),
            payload: 2,
            content: {
                switch img.storage {
                case .named(let name, let bundle):
                    return .image(name: name, bundle: bundle, isSystem: false)
                case .system(let name):
                    return .image(name: name, bundle: nil, isSystem: true)
                }
            }()
        )
        outputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: [item]))
        return outputs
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
