import Foundation

/// A modifier that layers a secondary view behind a primary view.
@frozen public struct _BackgroundModifier<Background: View>: ViewModifier, Equatable where Background: Equatable {
    public typealias Body = Never

    public var background: Background
    public var alignment: Alignment

    @inlinable public init(background: Background, alignment: Alignment = .center) {
        self.background = background
        self.alignment = alignment
    }

    public static func == (lhs: _BackgroundModifier<Background>, rhs: _BackgroundModifier<Background>) -> Bool {
        lhs.background == rhs.background && lhs.alignment == rhs.alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_BackgroundModifier<Background>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)
        let graph = inputs.owner.graph

        // Evaluate background view
        let bgOutputs = Background._makeView(
            view: modifier[\.background],
            inputs: inputs
        )

        // Combine DisplayLists: background items first, then content items
        var bgDisplayList: [DisplayListItem] = bgOutputs[DisplayListOutputKey.self].map { graph.value(of: $0).items } ?? []
        let contentDisplayList: [DisplayListItem] = contentOutputs[DisplayListOutputKey.self].map { graph.value(of: $0).items } ?? []

        // If background items have size 0, adopt the bounding size of content items or layout engine
        var contentWidth: Double = 0
        var contentHeight: Double = 0
        for item in contentDisplayList {
            contentWidth = max(contentWidth, item.frame.x + item.size.width)
            contentHeight = max(contentHeight, item.frame.y + item.size.height)
        }
        if contentWidth == 0 || contentHeight == 0 {
            if let lAttr = contentOutputs[LayoutOutputKey.self] {
                let comp = graph.value(of: lAttr)
                let sz = comp.engine.size(ProposedLayoutSize.unspecified)
                contentWidth = max(contentWidth, sz.width)
                contentHeight = max(contentHeight, sz.height)
            }
        }
        if contentWidth > 0 || contentHeight > 0 {
            for i in 0..<bgDisplayList.count {
                if bgDisplayList[i].size.width <= 0 {
                    bgDisplayList[i].size.width = contentWidth > 0 ? contentWidth : 800
                }
                if bgDisplayList[i].size.height <= 0 {
                    bgDisplayList[i].size.height = contentHeight > 0 ? contentHeight : 38
                }
            }
        }

        let combinedItems = bgDisplayList + contentDisplayList
        contentOutputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: combinedItems))
        return contentOutputs
    }
}

/// A modifier that layers a secondary view in front of a primary view.
@frozen public struct _OverlayModifier<Overlay: View>: ViewModifier, Equatable where Overlay: Equatable {
    public typealias Body = Never

    public var overlay: Overlay
    public var alignment: Alignment

    @inlinable public init(overlay: Overlay, alignment: Alignment = .center) {
        self.overlay = overlay
        self.alignment = alignment
    }

    public static func == (lhs: _OverlayModifier<Overlay>, rhs: _OverlayModifier<Overlay>) -> Bool {
        lhs.overlay == rhs.overlay && lhs.alignment == rhs.alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_OverlayModifier<Overlay>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)
        let graph = inputs.owner.graph

        // Evaluate overlay view
        let overlayOutputs = Overlay._makeView(
            view: modifier[\.overlay],
            inputs: inputs
        )

        // Combine DisplayLists: content items first, then overlay items on top
        let contentDisplayList: [DisplayListItem] = contentOutputs[DisplayListOutputKey.self].map { graph.value(of: $0).items } ?? []
        let overlayDisplayList: [DisplayListItem] = overlayOutputs[DisplayListOutputKey.self].map { graph.value(of: $0).items } ?? []

        let combinedItems = contentDisplayList + overlayDisplayList
        contentOutputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: combinedItems))
        return contentOutputs
    }
}

/// A modifier that paints a shape style behind a view within a shape.
@frozen public struct _BackgroundShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier {
    public typealias Body = Never

    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle

    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle = FillStyle()) {
        self.style = style
        self.shape = shape
        self.fillStyle = fillStyle
    }
}

/// A modifier that paints a shape style in front of a view within a shape.
@frozen public struct _OverlayShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier {
    public typealias Body = Never

    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle

    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle = FillStyle()) {
        self.style = style
        self.shape = shape
        self.fillStyle = fillStyle
    }
}

/// A modifier that changes the opacity of a view.
@frozen public struct _OpacityEffect: ViewModifier, Equatable, Animatable {
    public typealias Body = Never

    public var opacity: Double

    @inlinable public init(opacity: Double) {
        self.opacity = opacity
    }

    public var animatableData: Double {
        get { opacity }
        set { opacity = newValue }
    }

    public static func == (lhs: _OpacityEffect, rhs: _OpacityEffect) -> Bool {
        lhs.opacity == rhs.opacity
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_OpacityEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)
        let graph = inputs.owner.graph
        let opacityVal = graph.value(of: modifier[\.opacity].value)

        if opacityVal < 1.0, let dlAttr = contentOutputs[DisplayListOutputKey.self] {
            let dl: DisplayList = graph.value(of: dlAttr)
            var updatedItems: [DisplayListItem] = []
            for var item in dl.items {
                if let content = item.content {
                    switch content {
                    case .fillRect(let r, let g, let b, let a):
                        item.content = .fillRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacityVal)
                    case .ellipse(let r, let g, let b, let a):
                        item.content = .ellipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacityVal)
                    case .capsule(let r, let g, let b, let a):
                        item.content = .capsule(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacityVal)
                    case .roundedRect(let cr, let r, let g, let b, let a):
                        item.content = .roundedRect(cornerRadius: cr, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacityVal)
                    case .text(let str, let fn, let fs, let bold, let italic, let r, let g, let b, let a):
                        item.content = .text(string: str, fontName: fn, fontSize: fs, isBold: bold, isItalic: italic, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacityVal)
                    default:
                        break
                    }
                }
                updatedItems.append(item)
            }
            contentOutputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: updatedItems))
        }

        return contentOutputs
    }
}

/// A modifier that clips a view to a shape.
@frozen public struct _ClipEffect<ClipShape: Shape>: ViewModifier, Animatable {
    public typealias Body = Never

    public var shape: ClipShape
    public var style: FillStyle

    @inlinable public init(shape: ClipShape, style: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
    }

    public var animatableData: ClipShape.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }
}

/// A modifier that masks a view using another view.
@frozen public struct _MaskEffect<Mask: View>: ViewModifier {
    public typealias Body = Never

    public var mask: Mask

    @inlinable public init(mask: Mask) {
        self.mask = mask
    }
}

/// A modifier that adds a drop or inner shadow to a view.
@frozen public struct _ShadowEffect: ViewModifier, Equatable {
    public typealias Body = Never

    public var color: Color
    public var radius: CGFloat
    public var offset: CGSize

    @inlinable public init(color: Color, radius: CGFloat, offset: CGSize) {
        self.color = color
        self.radius = radius
        self.offset = offset
    }

    public static func == (lhs: _ShadowEffect, rhs: _ShadowEffect) -> Bool {
        lhs.color == rhs.color && lhs.radius == rhs.radius && lhs.offset.width == rhs.offset.width && lhs.offset.height == rhs.offset.height
    }
}

/// A shadow style representation.
public struct ShadowStyle: Equatable, Sendable {
    public var color: Color
    public var radius: CGFloat
    public var x: CGFloat
    public var y: CGFloat
    public var isInner: Bool

    public init(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0, isInner: Bool = false) {
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
        self.isInner = isInner
    }

    public static func drop(color: Color = Color(red: 0, green: 0, blue: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: false)
    }

    public static func inner(color: Color = Color(red: 0, green: 0, blue: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: true)
    }
}

/// The prominence of a background.
public struct BackgroundProminence: Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let standard = BackgroundProminence(rawValue: 0)
    public static let increased = BackgroundProminence(rawValue: 1)
}

/// A shape style representing the background style.
@frozen public struct BackgroundStyle: ShapeStyle {
    @inlinable public init() {}
}

/// Trait key for z-index ordering.
public struct ZIndexTraitKey: Sendable {
    public static var defaultValue: Double { 0.0 }
}
