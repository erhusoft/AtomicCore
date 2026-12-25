import Foundation
import AtomicGraph
import AtomicRender

private extension Alignment {
    /// Where a layer of `size` goes over or behind `frame`. A drawing without a size of its own takes that of the frame,
    /// so it is not moved.
    func place(_ size: LayoutSize, in frame: LayoutRect) -> LayoutRect {
        LayoutRect(x: frame.origin.x + (size.width > 0 ? (frame.width - size.width) * horizontal.factor : 0),
                   y: frame.origin.y + (size.height > 0 ? (frame.height - size.height) * vertical.factor : 0),
                   width: size.width, height: size.height)
    }
}

/// A modifier that layers a secondary view behind a primary view.
@frozen public struct _BackgroundModifier<Background: View>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never

    public var background: Background
    public var alignment: Alignment

    @inlinable public init(background: Background, alignment: Alignment = .center) {
        self.background = background
        self.alignment = alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_BackgroundModifier<Background>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)

        let alignment = modifier[\.alignment].value
        // The alignment is for all the views of the background together
        let bgOutputs = inputs.layered(modifier[\.background])
        contentOutputs[PreferenceOutputKey.self] = combinePreferences([bgOutputs, contentOutputs], in: inputs.owner)

        // Draw the background first, in the region of the content
        let background = bgOutputs[LayoutOutputKey.self]
        wrapNode(&contentOutputs, inputs: inputs) { content, index in
            let back = childEngine(background), alignment = alignment.value
            return content.redrawing { frame in
                let contentItems = content.items(in: frame)
                let bgFrame = Background.self == Color.self
                    ? (SafeArea.region?.reaching(from: frame, edges: .all) ?? frame)
                    : frame
                let measured = back.size(proposing: bgFrame.size)
                var backItems = back.items(in: alignment.place(measured, in: bgFrame)).copied(index)

                // If background items have size 0, adopt the bounding size of content items or of the frame
                var width = frame.width
                var height = frame.height
                for item in contentItems {
                    width = max(width, item.frame.x - frame.origin.x + item.size.width)
                    height = max(height, item.frame.y - frame.origin.y + item.size.height)
                }
                for i in backItems.indices {
                    if backItems[i].size.width <= 0 { backItems[i].size.width = width > 0 ? width : 800 }
                    if backItems[i].size.height <= 0 { backItems[i].size.height = height > 0 ? height : 38 }
                }
                return backItems + contentItems
            }
        }

        return contentOutputs
    }
}

/// A modifier that layers a secondary view in front of a primary view.
@frozen public struct _OverlayModifier<Overlay: View>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never

    public var overlay: Overlay
    public var alignment: Alignment

    @inlinable public init(overlay: Overlay, alignment: Alignment = .center) {
        self.overlay = overlay
        self.alignment = alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_OverlayModifier<Overlay>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)

        let alignment = modifier[\.alignment].value
        // The alignment is for all the views of the overlay together
        let overlayOutputs = inputs.layered(modifier[\.overlay])
        contentOutputs[PreferenceOutputKey.self] = combinePreferences([contentOutputs, overlayOutputs], in: inputs.owner)

        // Content first, then the overlay on top of it
        let overlay = overlayOutputs[LayoutOutputKey.self]
        wrapNode(&contentOutputs, inputs: inputs) { content, index in
            let front = childEngine(overlay), alignment = alignment.value
            return content.redrawing { frame in
                let measured = front.size(proposing: frame.size)
                return content.items(in: frame) + front.items(in: alignment.place(measured, in: frame)).copied(index)
            }
        }

        return contentOutputs
    }
}

/// A modifier that paints a shape style behind a view within a shape.
@frozen public struct _BackgroundShapeModifier<Style: ShapeStyle, Bounds: Shape>: _RemoveGlobalActorIsolation, ViewModifier {
    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle

    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle = FillStyle()) {
        self.style = style
        self.shape = shape
        self.fillStyle = fillStyle
    }

    public func body(content: Content) -> some View {
        content.modifier(_BackgroundMaterialModifier(style: style)).background(shape.fill(style, style: fillStyle))
    }
}

/// A modifier that paints a shape style in front of a view within a shape.
@frozen public struct _OverlayShapeModifier<Style: ShapeStyle, Bounds: Shape>: _RemoveGlobalActorIsolation, ViewModifier {
    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle

    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle = FillStyle()) {
        self.style = style
        self.shape = shape
        self.fillStyle = fillStyle
    }

    public func body(content: Content) -> some View {
        content.overlay(shape.fill(style, style: fillStyle))
    }
}

/// A modifier that changes the opacity of a view.
@frozen public struct _OpacityEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Animatable {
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
}

/// A modifier that clips a view to a shape.
@frozen public struct _ClipEffect<ClipShape: Shape>: _RemoveGlobalActorIsolation, ViewModifier, Animatable {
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
@frozen public struct _MaskEffect<Mask: View>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never

    public var mask: Mask
    public var alignment: Alignment

    @inlinable public init(mask: Mask, alignment: Alignment = .center) {
        self.mask = mask
        self.alignment = alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        // What has no color of its own in a mask is opaque, and not the color of the text around.
        let parent = inputs.base.environment
        var maskInputs = inputs.arranged(nil)
        maskInputs.base = GraphInputs(
            time: inputs.base.time,
            environment: inputs.owner.apply {
                Attribute(ChildEnvironment(parent: parent) { $0._foregroundStyle = AnyShapeStyle(Color.black) })
            },
            transaction: inputs.base.transaction, host: inputs.base.host)
        let mask = Mask._makeView(view: modifier[\.mask], inputs: maskInputs)[LayoutOutputKey.self]
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let stencil = childEngine(mask)
            let alignment = value.value.alignment
            // The views of the mask hear of their life too.
            var notes: [DisplayListItem] = []
            let masked = child.surrounded(identity: displayIdentity(value.id)) { frame in
                let size = stencil.size(proposing: frame.size)
                let items = stencil.items(in: LayoutRect(size: size))
                notes = items.filter(\.isLifecycleMarker)
                let drawing = DisplayList(items: items)
                let bounds = LayoutRect(
                    x: frame.origin.x + alignment.horizontal.factor * (frame.width - size.width),
                    y: frame.origin.y + alignment.vertical.factor * (frame.height - size.height),
                    width: size.width, height: size.height)
                let commands = (try? drawing.renderDisplayList()) ?? RenderDisplayList()
                return (.beginMask(commands), bounds)
            }
            return masked.redrawing { frame in
                let items = masked.items(in: frame)
                return notes + items
            }
        }
        return outputs
    }
}

/// A modifier that adds a drop or inner shadow to a view.
@frozen public struct _ShadowEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable {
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

private struct BackgroundProminenceKey: EnvironmentKey {
    static let defaultValue = BackgroundProminence.standard
}

extension EnvironmentValues {
    /// How prominent the background behind the views is (`SwiftUI.EnvironmentValues.backgroundProminence`). Under
    /// an increased one, the hierarchical styles are drawn in white.
    public var backgroundProminence: BackgroundProminence {
        get { self[BackgroundProminenceKey.self] }
        set { self[BackgroundProminenceKey.self] = newValue }
    }
}

/// A shape style representing the background style.
@frozen public struct BackgroundStyle: ShapeStyle {
    @inlinable public init() {}
}

/// Trait key for z-index ordering.
public struct ZIndexTraitKey: Sendable {
    public static var defaultValue: Double { 0.0 }
}

/// How faint a disabled control that is drawn with shapes is.
let disabledOpacity = 0.5

/// How much of black or white the text of a disabled control of the Mac has.
let disabledInk = 0.25

extension EnvironmentValues {
    /// Gives what is in a disabled control the ink that AppKit gives it. What has its own color keeps it.
    @_spi(Host) public mutating func _dimControlLabel() {
        guard !isEnabled else { return }
        foregroundStyle = AnyShapeStyle(Color(white: colorScheme == .dark ? 1 : 0, opacity: disabledInk))
    }

    /// Gives the text of a disabled field its ink: a color of its own shows by half.
    @_spi(Host) public mutating func _dimFieldText() {
        guard !isEnabled else { return }
        if let own = explicitForegroundStyle?.color {
            foregroundStyle = AnyShapeStyle(own.opacity(0.5) as Color)
        } else {
            _dimControlLabel()
        }
    }

    /// Whether a color was given around the control to what is in it.
    @_spi(Host) public var _hasForegroundStyle: Bool { explicitForegroundStyle != nil }
}

nonisolated extension View {
    /// The label of a control, which is fainter when the control is disabled.
    @_spi(Host) nonisolated public func _controlLabel() -> some View {
        transformEnvironment(\.self) { $0._dimControlLabel() }
    }
}

extension [DisplayListItem] {
    /// These items with their colors made fainter.
    func faded(by opacity: Double) -> [DisplayListItem] {
        opacity < 1.0 ? repainted(by: opacity) : self
    }

    /// These items with the opacity of their colors multiplied by `opacity`.
    func repainted(by opacity: Double) -> [DisplayListItem] {
        var faded: [DisplayListItem] = []
        faded.reserveCapacity(count)
        for var item in self {
            switch item.content {
            case .fillRect(let r, let g, let b, let a)?:
                item.content = .fillRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity)
            case .ellipse(let r, let g, let b, let a)?:
                item.content = .ellipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity)
            case .capsule(let r, let g, let b, let a)?:
                item.content = .capsule(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity)
            case .roundedRect(let cr, let r, let g, let b, let a)?:
                item.content = .roundedRect(cornerRadius: cr, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity)
            case .strokeRect(let r, let g, let b, let a, let width)?:
                item.content = .strokeRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity, lineWidth: width)
            case .strokeRoundedRect(let cr, let r, let g, let b, let a, let width)?:
                item.content = .strokeRoundedRect(cornerRadius: cr, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity, lineWidth: width)
            case .strokeEllipse(let r, let g, let b, let a, let width)?:
                item.content = .strokeEllipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity, lineWidth: width)
            case .path(let name, let r, let g, let b, let a, let isStroke, let width, let elements)?:
                item.content = .path(description: name, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity,
                                     isStroke: isStroke, lineWidth: width, elements: elements)
            case .text(let str, let fn, let fs, let bold, let italic, let r, let g, let b, let a)?:
                item.content = .text(string: str, fontName: fn, fontSize: fs, isBold: bold, isItalic: italic, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a * opacity)
            case .glyphs(var glyphs)?:
                glyphs.opacity *= opacity
                item.content = .glyphs(glyphs)
            case .symbol(let name, let size, let r, let g, let b, let a, let mode)? where mode != .multicolor:
                item.content = .symbol(name: name, pointSize: size, red: r, green: g, blue: b, alpha: a * opacity, mode: mode)
                if let palette = item.imageStyle?.palette { item.imageStyle?.palette = palette.map { $0.opacity(opacity) } }
            case .symbol?, .image?, .encodedImage?, .picture?, .linearGradient?, .radialGradient?, .conicGradient?, .shaderPaint?:
                // What brings its own colors goes fainter as a whole.
                func marker(_ content: DisplayListContent) -> DisplayListItem {
                    var marker = DisplayListItem(frame: item.frame, size: item.size, version: item.version, identity: item.identity,
                                                 payload: 6, content: content)
                    marker.allowsHitTesting = false
                    return marker
                }
                faded += [marker(.beginOpacity(opacity)), item, marker(.endEffect)]
                continue
            default:
                break
            }
            faded.append(item)
        }
        return faded
    }
}
