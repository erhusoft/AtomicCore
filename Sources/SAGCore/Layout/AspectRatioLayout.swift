import SwiftAttributeGraph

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
