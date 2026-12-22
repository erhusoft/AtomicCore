import Foundation
import enum AtomicGraphics.CGLineCap
import enum AtomicGraphics.CGLineJoin
import AtomicRender

// Shared conversion only. Native executors are selected by the platform host, not by Core.
public enum DisplayListConversionError: Error, Equatable {
    case unbalancedEffects
    case incompleteGradient
}

extension Path {
    /// Converts all path elements, including quadratic and cubic control points, without flattening curves.
    public func renderPath(offsetX: Double = 0, offsetY: Double = 0) -> RenderPath {
        func point(_ p: LayoutPoint) -> RenderPoint { .init(x: p.x + offsetX, y: p.y + offsetY) }
        return RenderPath(elements: elements.map {
            switch $0 {
            case let .move(to: p): .move(point(p))
            case let .line(to: p): .line(point(p))
            case let .quadCurve(to: p, control: c): .quad(control: point(c), end: point(p))
            case let .curve(to: p, control1: c1, control2: c2): .cubic(control1: point(c1), control2: point(c2), end: point(p))
            case .closeSubpath: .close
            }
        })
    }
}

private func renderCap(_ cap: AtomicGraphics.CGLineCap) -> RenderStroke.LineCap {
    switch cap {
    case .round: .round
    case .square: .square
    case .butt: .butt
    }
}

private func renderJoin(_ join: AtomicGraphics.CGLineJoin) -> RenderStroke.LineJoin {
    switch join {
    case .round: .round
    case .bevel: .bevel
    case .miter: .miter
    }
}

extension DisplayList {
    /// Converts an already evaluated/presented list. Events and lifecycle callbacks remain owned by Core.
    /// Call this again for each presented frame; Core's identity/version equality is not a render cache key.
    ///
    /// With a `pixelScale`, the pixels per point of the target, each edge of what an item draws goes to the nearest
    /// pixel, as SwiftUI places views on whole pixels: edges stay sharp and views that touch share a pixel boundary.
    @_spi(Host) public func renderDisplayList(pixelScale: Double? = nil) throws -> RenderDisplayList {
        var commands: [RenderCommand] = []
        var endings: [RenderCommand] = []
        var visible = VisibleArea()
        for item in items {
            guard let content = item.content else { continue }
            if visible.isSkipping {
                visible.skip(content)
                continue
            }
            let rect = RenderRect(x: item.frame.x, y: item.frame.y, width: item.size.width, height: item.size.height)
                .snapped(to: pixelScale)
            guard visible.takes(content, in: rect) else { continue }
            func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> RenderColor {
                .init(red: r, green: g, blue: b, alpha: a)
            }
            func stops(_ values: [Gradient.Stop]) -> [RenderGradientStop] {
                values.map { .init(color: color($0.color.red, $0.color.green, $0.color.blue, $0.color.opacity), location: $0.location) }
            }
            let foreground: RenderPaint? = switch item.foregroundGradient {
            case let .linearGradient(sx, sy, ex, ey, _, values)? where !values.isEmpty:
                .linearGradient(stops: stops(values), start: .init(x: rect.x + sx * rect.width, y: rect.y + sy * rect.height),
                                end: .init(x: rect.x + ex * rect.width, y: rect.y + ey * rect.height))
            case let .radialGradient(cx, cy, start, end, values)? where !values.isEmpty:
                .radialGradient(stops: stops(values), center: .init(x: rect.x + cx * rect.width, y: rect.y + cy * rect.height),
                                startRadius: start, endRadius: end)
            case let .conicGradient(cx, cy, angle, values)? where !values.isEmpty:
                .conicGradient(stops: stops(values), center: .init(x: rect.x + cx * rect.width, y: rect.y + cy * rect.height),
                               angle: angle)
            default: nil
            }
            func fill(_ path: RenderPath, _ r: Double, _ g: Double, _ b: Double, _ a: Double) {
                commands.append(.fill(path, paint: foreground ?? .color(color(r, g, b, a)),
                                      rule: item.isEOFilled ? .evenOdd : .nonZero))
            }
            func stroke(_ path: RenderPath, _ r: Double, _ g: Double, _ b: Double, _ a: Double, _ width: Double) {
                let style = item.strokeStyle.map { style in
                    RenderStroke(width: width, lineCap: renderCap(style.graphicsLineCap), lineJoin: renderJoin(style.graphicsLineJoin),
                                 miterLimit: style.miterLimit, dash: style.dash, dashPhase: style.dashPhase)
                } ?? RenderStroke(width: width)
                commands.append(.stroke(path, paint: foreground ?? .color(color(r, g, b, a)), style: style))
            }
            let local = RenderRect(x: 0, y: 0, width: rect.width, height: rect.height)
            func drawForeground(_ paint: RenderPaint, through stencil: RenderCommand) {
                commands.append(.beginMask(RenderDisplayList(commands: [stencil]), bounds: rect))
                commands.append(.fill(.rect(rect), paint: paint))
                commands.append(.endMask)
            }
            func drawImage(_ given: RenderImage) {
                var image = given
                item.imageStyle?.apply(to: &image)
                // A stencil for a gradient lets it through where the image has something.
                if image.tint != nil, let foreground {
                    image.tint = .white
                    drawForeground(foreground, through: .image(image, in: local))
                } else {
                    commands.append(.image(image, in: rect))
                }
            }
            func rounded(_ radius: Double) -> RenderPath {
                item.hasContinuousCorners ? .continuousRoundedRect(rect, radius: radius) : .roundedRect(rect, radius: radius)
            }
            switch content {
            case let .fillRect(r, g, b, a): fill(.rect(rect), r, g, b, a)
            case let .strokeRect(r, g, b, a, width): stroke(.rect(rect), r, g, b, a, width)
            case let .roundedRect(radius, r, g, b, a): fill(rounded(radius), r, g, b, a)
            case let .strokeRoundedRect(radius, r, g, b, a, width): stroke(rounded(radius), r, g, b, a, width)
            case let .ellipse(r, g, b, a): fill(.ellipse(in: rect), r, g, b, a)
            case let .strokeEllipse(r, g, b, a, width): stroke(.ellipse(in: rect), r, g, b, a, width)
            case let .capsule(r, g, b, a): fill(rounded(min(rect.width, rect.height) / 2), r, g, b, a)
            case let .path(_, r, g, b, a, isStroke, width, elements):
                let path = Path(elements)
                let bounds = path.boundingRect
                let geometry = path.renderPath(offsetX: rect.x - bounds.origin.x, offsetY: rect.y - bounds.origin.y)
                if isStroke { stroke(geometry, r, g, b, a, width) } else { fill(geometry, r, g, b, a) }
            case let .text(string, name, size, bold, italic, r, g, b, a):
                let text = renderText(string, name, size, bold, italic,
                                      foreground == nil ? color(r, g, b, a) : .white, item.textStyle)
                if let foreground { drawForeground(foreground, through: .text(text, in: local)) }
                else { commands.append(.text(text, in: rect)) }
            case let .image(name, bundle, system):
                guard rect.width > 0, rect.height > 0 else { continue }
                let source: RenderImage.Source = system
                    ? .systemSymbol(name, pointSize: rect.height, tint: nil)
                    : .named(name, bundlePath: bundle.flatMap { Bundle(identifier: $0)?.bundlePath ?? Bundle(path: $0)?.bundlePath })
                drawImage(RenderImage(source: source))
            case let .control(control):
                guard rect.width > 0, rect.height > 0 else { continue }
                commands.append(.control(control, in: rect))
            case let .encodedImage(image):
                guard rect.width > 0, rect.height > 0 else { continue }
                drawImage(RenderImage(source: image.bitmap.map { .bitmap($0) } ?? .encoded(image.data)))
            case let .symbol(name, size, r, g, b, a, mode):
                guard rect.width > 0, rect.height > 0 else { continue }
                let tint = color(r, g, b, a)
                let rendered: RenderSymbolMode = switch mode {
                case .hierarchical?: .hierarchical
                case .multicolor?: .multicolor
                case .palette?: .palette([tint])
                default: .monochrome
                }
                if let foreground {
                    var stencil = RenderImage(source: .systemSymbol(name, pointSize: size, tint: .white),
                                              symbolWeight: item.textStyle.weight)
                    item.imageStyle?.apply(to: &stencil)
                    drawForeground(foreground, through: .image(stencil, in: local))
                } else {
                    var image = RenderImage(source: .systemSymbol(name, pointSize: size, tint: tint, mode: rendered),
                                            symbolWeight: item.textStyle.weight)
                    item.imageStyle?.apply(to: &image)
                    commands.append(.image(image, in: rect))
                }
            case let .linearGradient(sx, sy, ex, ey, count, values):
                guard count == values.count else { throw DisplayListConversionError.incompleteGradient }
                if !values.isEmpty {
                    commands.append(.fill(.rect(rect), paint: .linearGradient(stops: stops(values),
                        start: .init(x: rect.x + sx * rect.width, y: rect.y + sy * rect.height),
                        end: .init(x: rect.x + ex * rect.width, y: rect.y + ey * rect.height))))
                }
            case let .radialGradient(cx, cy, start, end, values):
                if !values.isEmpty {
                    commands.append(.fill(.rect(rect), paint: .radialGradient(stops: stops(values),
                        center: .init(x: rect.x + cx * rect.width, y: rect.y + cy * rect.height), startRadius: start, endRadius: end)))
                }
            case let .conicGradient(cx, cy, angle, values):
                if !values.isEmpty {
                    commands.append(.fill(.rect(rect), paint: .conicGradient(stops: stops(values),
                        center: .init(x: rect.x + cx * rect.width, y: rect.y + cy * rect.height), angle: angle)))
                }
            case let .beginClip(radius, ellipse, elements, evenOdd, antialiased):
                commands.append(.save); endings.append(.restore)
                let path = elements.map { Path($0).renderPath(offsetX: rect.x, offsetY: rect.y) }
                    ?? (ellipse ? RenderPath.ellipse(in: rect) : rounded(radius))
                let rule: RenderFillRule = evenOdd ? .evenOdd : .nonZero
                commands.append(antialiased ? .clip(path, rule: rule) : .clipAliased(path, rule: rule))
            case let .beginMask(stencil):
                commands.append(.beginMask(stencil, bounds: rect)); endings.append(.endMask)
            case let .beginBlend(mode):
                commands.append(.beginBlend(mode))
                endings.append(.endLayer)
            case let .beginShadow(radius, x, y, r, g, b, a):
                commands.append(.beginLayer(shadow: .init(offset: .init(x: x, y: y), blur: radius * 2, color: color(r, g, b, a))))
                endings.append(.endLayer)
            case let .beginBlur(radius, _):
                commands.append(.beginBlur(radius: radius, bounds: rect)); endings.append(.endBlur)
            case let .beginColorMatrix(matrix):
                let rows = matrix.rows
                commands.append(.beginColorMatrix(
                    RenderColorMatrix(r: rows[0], g: rows[1], b: rows[2], a: rows[3]), bounds: rect))
                endings.append(.endColorMatrix)
            case let .beginOpacity(alpha):
                commands.append(.beginLayer(opacity: alpha)); endings.append(.endLayer)
            case let .beginTransform(transform):
                if let matrix = transform.projective, !matrix.isAffine {
                    let affine = RenderTransform(a: matrix.m11, b: matrix.m12, c: matrix.m21, d: matrix.m22,
                                                 tx: matrix.m31, ty: matrix.m32)
                    commands.append(.beginProjection(.init(affine: affine, xPerspective: matrix.m13,
                                                           yPerspective: matrix.m23, depth: matrix.m33), bounds: rect))
                    endings.append(.endProjection)
                } else {
                    let matrix = transform.matrix(origin: item.frame, size: item.size)
                    commands.append(.save); endings.append(.restore)
                    commands.append(.transform(.init(a: matrix.m11, b: matrix.m12, c: matrix.m21, d: matrix.m22,
                                                     tx: matrix.m31, ty: matrix.m32)))
                }
            case let .beginScale(scale):
                commands.append(.save); endings.append(.restore)
                let scale = max(scale, 0.001)
                commands.append(.transform(.init(a: scale, d: scale,
                    tx: (rect.x + rect.width / 2) * (1 - scale), ty: (rect.y + rect.height / 2) * (1 - scale))))
            case .beginAnimation, .beginTransition:
                // The Core animator has already resolved their visual effect for this frame.
                commands.append(.save); endings.append(.restore)
            case .endEffect:
                guard let end = endings.popLast() else { throw DisplayListConversionError.unbalancedEffects }
                commands.append(end)
            case let .layer(alpha, radius):
                commands.append(.opacity(alpha))
                if let radius { commands.append(.clip(.roundedRect(rect, radius: radius))) }
            case .hitRegion, .lifecycle, .overlay, .platformView: break
            }
        }
        guard endings.isEmpty, !visible.isSkipping else { throw DisplayListConversionError.unbalancedEffects }
        return RenderDisplayList(commands: commands)
    }
}

/// What the clips in force let through, to leave out what cannot be seen, such as most of the rows of a long scroll view.
private struct VisibleArea {
    /// The area at each effect that is open, or `nil` where what is drawn may end up anywhere.
    private var areas: [RenderRect?] = [nil]
    /// How many effects are open since a clip that lets nothing through.
    private var skipped = 0

    /// What is drawn may go somewhat past its frame, as the strokes and some letters do.
    private static let reach = 64.0

    var isSkipping: Bool { skipped > 0 }

    /// Goes past an item inside a clip that lets nothing through.
    mutating func skip(_ content: DisplayListContent) {
        if case .endEffect = content { skipped -= 1 } else if content.opensEffect { skipped += 1 }
    }

    /// Whether `content` has to be drawn in `rect`.
    mutating func takes(_ content: DisplayListContent, in rect: RenderRect) -> Bool {
        let area = areas[areas.count - 1]
        func isOutside(_ reach: Double) -> Bool {
            guard let area else { return false }
            return rect.x + rect.width < area.x - reach || rect.x > area.x + area.width + reach
                || rect.y + rect.height < area.y - reach || rect.y > area.y + area.height + reach
        }
        switch content {
        case .fillRect, .roundedRect, .ellipse, .capsule, .text, .image, .symbol, .control, .encodedImage,
             .linearGradient, .radialGradient, .conicGradient:
            return !isOutside(Self.reach)
        case .strokeRect(_, _, _, _, let width), .strokeRoundedRect(_, _, _, _, _, let width),
             .strokeEllipse(_, _, _, _, let width):
            return !isOutside(Self.reach + width * 10)
        case .beginClip(_, _, nil, _, _):
            if isOutside(1) {
                skipped = 1
                return false
            }
            areas.append(area.map(rect.intersection) ?? rect)
        case .beginClip, .beginOpacity, .beginBlend, .beginAnimation, .beginTransition:
            areas.append(area)
        case .endEffect:
            if areas.count > 1 { areas.removeLast() }
        default:
            // A shadow, a blur or a transform draws elsewhere than in the frames of what is inside.
            if content.opensEffect { areas.append(nil) }
        }
        return true
    }
}

extension DisplayListContent {
    /// Whether an `endEffect` closes it.
    var opensEffect: Bool {
        switch self {
        case .beginClip, .beginMask, .beginBlend, .beginShadow, .beginBlur, .beginColorMatrix, .beginOpacity, .beginScale,
             .beginTransform, .beginAnimation, .beginTransition: true
        default: false
        }
    }
}

private extension RenderRect {
    func intersection(_ other: RenderRect) -> RenderRect {
        let left = max(x, other.x), top = max(y, other.y)
        return RenderRect(x: left, y: top, width: max(0, min(x + width, other.x + other.width) - left),
                          height: max(0, min(y + height, other.y + other.height) - top))
    }
}

extension Text {
    /// The text as the renderer draws it, without its color, for measuring it the same way.
    @_spi(Host) public var renderText: RenderText {
        let font = measuredStyle
        return AtomicCore.renderText(displayString, font.fontName, font.size, font.isBold, font.isItalic, .black, textStyle)
    }
}

extension Font.Design {
    var rendered: RenderText.Design {
        switch self {
        case .default: .default
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
    }
}

extension Font.TextStyle {
    var rendered: RenderText.Style {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .body: .body
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        }
    }
}

/// The text the renderer draws for a text item set with `style`.
func renderText(_ string: String, _ name: String, _ size: Double, _ bold: Bool, _ italic: Bool,
                        _ color: RenderColor, _ style: _TextStyle) -> RenderText {
    var text = RenderText(string, fontName: name, fontSize: size, isBold: bold, isItalic: italic, color: color,
                          alignment: style.alignment == .center ? .center : style.alignment == .trailing ? .trailing : .leading)
    text.weight = style.weight
    text.design = style.design.rendered
    text.style = style.fontStyle?.rendered
    text.leading = switch style.fontLeading {
    case .standard: .standard
    case .tight: .tight
    case .loose: .loose
    }
    text.lowercaseSmallCaps = style.lowercaseSmallCaps
    text.uppercaseSmallCaps = style.uppercaseSmallCaps
    text.isUnderlined = style.isUnderlined
    text.isStrikethrough = style.isStrikethrough
    text.underlineStyle = style.underlineStyle?.rendered
    text.strikethroughStyle = style.strikethroughStyle?.rendered
    text.width = style.width
    if style.isSecondaryScale {
        text.lineFontSize = size
        text.fontSize = Text.secondarySize(of: size)
    }
    text.kerning = style.kerning + style.tracking
    text.lineSpacing = style.lineSpacing
    text.lineLimit = style.lineLimit
    text.truncation = switch style.truncation {
    case .head: .head
    case .middle: .middle
    case .tail: .tail
    }
    text.monospacedDigit = style.monospacedDigit
    text.minimumScaleFactor = style.minimumScaleFactor
    text.allowsTightening = style.allowsTightening
    text.runs = style.runs
    return text
}

extension RenderRect {
    /// The rectangle with each edge on the nearest pixel, `scale` pixels to a point; itself without a scale.
    func snapped(to scale: Double?) -> RenderRect {
        guard let scale, scale > 0, x.isFinite, y.isFinite, width.isFinite, height.isFinite else { return self }
        func pixel(_ value: Double) -> Double { (value * scale).rounded() / scale }
        let minX = pixel(x), minY = pixel(y)
        return RenderRect(x: minX, y: minY, width: pixel(x + width) - minX, height: pixel(y + height) - minY)
    }
}
