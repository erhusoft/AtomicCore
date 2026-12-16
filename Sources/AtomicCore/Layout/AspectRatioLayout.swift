import AtomicGraph

/// Constants that define how a view's content fills its parent (`SwiftUI.ContentMode`).
public enum ContentMode: Hashable, CaseIterable, Sendable {
    /// Resizes the content so that it is all visible within the view's bounds.
    case fit
    /// Resizes the content so that it completely covers the view's bounds.
    case fill
}

/// A layout modifier that constrains the view's dimensions to an aspect ratio (`SwiftUI._AspectRatioLayout`).
public struct _AspectRatioLayout: ViewModifier, Equatable, Sendable {
    public var aspectRatio: Double?
    public var contentMode: ContentMode

    public init(aspectRatio: Double? = nil, contentMode: ContentMode) {
        self.aspectRatio = aspectRatio
        self.contentMode = contentMode
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_AspectRatioLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let layout = value.value
            return LayoutEngineBox(
                priority: child.priority,
                measure: { child.size(layout.proposal(for: $0, child: child)) },
                draw: { frame in
                    let offered = ProposedLayoutSize(width: frame.width, height: frame.height)
                    let size = child.size(layout.proposal(for: offered, child: child))
                    let origin = LayoutPoint(
                        x: frame.origin.x + (frame.width - size.width) / 2,
                        y: frame.origin.y + (frame.height - size.height) / 2)
                    return child.items(in: LayoutRect(origin: origin, size: size))
                })
        }
        return outputs
    }

    /// The space to offer the child: the one offered, reshaped to the ratio. Without a ratio the child's ideal size
    /// gives it.
    private func proposal(for offered: ProposedLayoutSize, child: LayoutEngineBox) -> ProposedLayoutSize {
        let ideal = child.size(ProposedLayoutSize.unspecified)
        let ratio = aspectRatio ?? (ideal.height > 0 ? ideal.width / ideal.height : 0)
        guard ratio > 0, ratio.isFinite else { return offered }
        let width = offered.width.flatMap { $0.isFinite ? $0 : nil }
        let height = offered.height.flatMap { $0.isFinite ? $0 : nil }
        let shapedWidth: Double
        switch (width, height) {
        case let (width?, height?):
            let fitsByWidth = width / ratio <= height
            shapedWidth = fitsByWidth == (contentMode == .fit) ? width : height * ratio
        case let (width?, nil):
            shapedWidth = width
        case let (nil, height?):
            shapedWidth = height * ratio
        case (nil, nil):
            shapedWidth = contentMode == .fit
                ? min(ideal.width, ideal.height * ratio)
                : max(ideal.width, ideal.height * ratio)
        }
        return ProposedLayoutSize(width: shapedWidth, height: shapedWidth / ratio)
    }
}

/// A shape style that fills a shape with an image pattern (`SwiftUI.ImagePaint`).
public struct ImagePaint: ShapeStyle, Equatable, Sendable {
    public var image: Image
    public var sourceRect: LayoutRect
    public var scale: Double

    public init(
        image: Image,
        sourceRect: LayoutRect = LayoutRect(origin: .zero, size: LayoutSize(width: 1, height: 1)),
        scale: Double = 1.0
    ) {
        self.image = image
        self.sourceRect = sourceRect
        self.scale = scale
    }
}

extension View {
    /// Constrains this view's dimensions to the specified aspect ratio.
    public func aspectRatio(_ ratio: Double? = nil, contentMode: ContentMode) -> ModifiedContent<Self, _AspectRatioLayout> {
        modifier(_AspectRatioLayout(aspectRatio: ratio, contentMode: contentMode))
    }

    /// Constrains this view's dimensions to the aspect ratio of the given size.
    public func aspectRatio(_ size: LayoutSize, contentMode: ContentMode) -> ModifiedContent<Self, _AspectRatioLayout> {
        let ratio = size.height > 0 ? (size.width / size.height) : 1.0
        return modifier(_AspectRatioLayout(aspectRatio: ratio, contentMode: contentMode))
    }

    /// Scales this view to fit its parent.
    public func scaledToFit() -> ModifiedContent<Self, _AspectRatioLayout> {
        aspectRatio(contentMode: .fit)
    }

    /// Scales this view to fill its parent.
    public func scaledToFill() -> ModifiedContent<Self, _AspectRatioLayout> {
        aspectRatio(contentMode: .fill)
    }
}
