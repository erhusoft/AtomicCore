import AtomicRender

/// What `draw` draws in `frame` with `style`, along with the shadows of the style. `reach` is how far it goes past the frame.
func drawn(with style: AnyShapeStyle, in frame: LayoutRect, reach: Double = 0, identity: UInt32,
           draw: @escaping (AnyShapeStyle, LayoutRect) -> [DisplayListItem]) -> [DisplayListItem] {
    guard !style.shadows.isEmpty else { return draw(style, frame) }
    // Tiles and meshes have the colors they bring.
    let color = style.imagePaint == nil && style.mesh == nil ? style.color : nil
    return shadowed(draw(style, frame), opacity: color?.opacity ?? 1, isOpaque: style.isOpaque, by: style.shadows, in: frame,
                    reach: reach, identity: identity) {
        draw(AnyShapeStyle(Color(red: 0, green: 0, blue: 0)), LayoutRect(origin: .zero, size: $0))
    }
}

/// `items` with the shadows of a style: the inner ones on them and the others under. They are cast by what `stencil` draws in
/// black, from its corner, whatever the colors of the items are.
///
/// Items in a single color that is not opaque, of `opacity`, are faded together with the shadows under them, which do not show
/// through.
func shadowed(_ items: [DisplayListItem], opacity: Double = 1, isOpaque: Bool, by shadows: [ShadowStyle], in frame: LayoutRect,
              reach: Double = 0, identity: UInt32, stencil: @escaping (LayoutSize) -> [DisplayListItem]) -> [DisplayListItem] {
    guard !shadows.isEmpty, opacity > 0 else { return items }
    func item(_ content: DisplayListContent, in frame: LayoutRect) -> DisplayListItem {
        var item = DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1), identity: identity,
                                   payload: 6, content: content)
        item.allowsHitTesting = false
        return item
    }
    func wrapped(_ items: [DisplayListItem], in content: DisplayListContent, over frame: LayoutRect) -> [DisplayListItem] {
        [item(content, in: frame)] + items + [item(.endEffect, in: frame)]
    }
    let drops = shadows.filter { !$0.isInner }, inner = shadows.filter(\.isInner)
    let around = frame.insetBy(dx: -reach - 2, dy: -reach - 2)
    lazy var caster = item(.picture(DrawnPicture(items: stencil(frame.size), redraw: stencil)), in: frame)
    func cast(_ shadow: ShadowStyle, _ options: RenderFilter.ShadowOptions) -> [DisplayListItem] {
        let color = shadow.color
        return wrapped([caster], in: .beginFilter(.shadow(
            RenderShadow(offset: RenderPoint(x: shadow.x, y: shadow.y), blur: shadow.radius * 2,
                         color: RenderColor(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)),
            options: options), isPlaced: false), over: frame)
    }
    /// `items` with the inner shadows, which what is empty casts, mixed by `mode` with what is there.
    func shaded(_ items: [DisplayListItem], by shadows: [ShadowStyle], _ mode: RenderBlendMode) -> [DisplayListItem] {
        let shades = shadows.flatMap { wrapped(cast($0, [.only, .inverted]), in: .beginBlend(mode), over: around) }
        return wrapped(wrapped(items + shades, in: .beginGroup, over: around), in: .beginClip(cornerRadius: 0, isEllipse: false), over: around)
    }
    var result = opacity < 1 && !drops.isEmpty ? items.repainted(by: 1 / opacity) : items
    if isOpaque, !inner.isEmpty { result = shaded(result, by: inner, .sourceAtop) }
    if drops.count == 1, result.count == 1 {
        let shadow = drops[0], color = shadow.color
        result = wrapped(result, in: .beginShadow(radius: shadow.radius, x: shadow.x, y: shadow.y, red: color.red, green: color.green,
                                                  blue: color.blue, alpha: color.opacity), over: frame)
    } else {
        // The first one is above the others.
        result = drops.reversed().flatMap { cast($0, .only) } + result
    }
    if !drops.isEmpty, opacity < 1 { result = wrapped(result, in: .beginOpacity(opacity), over: frame) }
    // They are as strong as what is drawn under them, and go over it.
    if !isOpaque { result += inner.flatMap { shaded(items, by: [$0], .sourceIn) } }
    return result
}

extension AnyShapeStyle {
    /// Whether nothing shows through what is drawn with it, as far as it is known.
    var isOpaque: Bool {
        if imagePaint != nil || mesh != nil { return true }
        if case .shaderPaint? = gradient { return false }
        if let stops = gradient?.gradientStops { return stops.allSatisfy { $0.color.opacity >= 1 } }
        return (color?.opacity ?? 1) >= 1
    }
}

extension DisplayListItem {
    /// The item in opaque black, to know where it draws.
    var stencil: DisplayListItem {
        var item = self
        item.foregroundGradient = nil
        item.textStyle.gradient = nil
        for index in item.textStyle.runs.indices {
            item.textStyle.runs[index].gradient = nil
            if item.textStyle.runs[index].color != nil { item.textStyle.runs[index].color = .black }
        }
        item.imageStyle?.palette = nil
        switch content {
        case let .text(string, name, size, isBold, isItalic, _, _, _, _):
            item.content = .text(string: string, fontName: name, fontSize: size, isBold: isBold, isItalic: isItalic,
                                 colorRed: 0, colorGreen: 0, colorBlue: 0, colorAlpha: 1)
        case let .symbol(name, size, _, _, _, _, _):
            item.content = .symbol(name: name, pointSize: size, red: 0, green: 0, blue: 0, alpha: 1, mode: .monochrome)
        default: break
        }
        return item
    }
}
