import Foundation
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

extension DisplayList {
    /// Converts an already evaluated/presented list. Events and lifecycle callbacks remain owned by Core.
    /// Call this again for each presented frame; Core's identity/version equality is not a render cache key.
    @_spi(Host) public func renderDisplayList() throws -> RenderDisplayList {
        var commands: [RenderCommand] = []
        var endings: [RenderCommand] = []
        for item in items {
            guard let content = item.content else { continue }
            let rect = RenderRect(x: item.frame.x, y: item.frame.y, width: item.size.width, height: item.size.height)
            func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> RenderColor {
                .init(red: r, green: g, blue: b, alpha: a)
            }
            func fill(_ path: RenderPath, _ r: Double, _ g: Double, _ b: Double, _ a: Double) {
                commands.append(.fill(path, paint: .color(color(r, g, b, a))))
            }
            func stroke(_ path: RenderPath, _ r: Double, _ g: Double, _ b: Double, _ a: Double, _ width: Double) {
                commands.append(.stroke(path, paint: .color(color(r, g, b, a)), style: .init(width: width)))
            }
            func stops(_ values: [Gradient.Stop]) -> [RenderGradientStop] {
                values.map { .init(color: color($0.color.red, $0.color.green, $0.color.blue, $0.color.opacity), location: $0.location) }
            }
            switch content {
            case let .fillRect(r, g, b, a): fill(.rect(rect), r, g, b, a)
            case let .strokeRect(r, g, b, a, width): stroke(.rect(rect), r, g, b, a, width)
            case let .roundedRect(radius, r, g, b, a): fill(.roundedRect(rect, radius: radius), r, g, b, a)
            case let .strokeRoundedRect(radius, r, g, b, a, width): stroke(.roundedRect(rect, radius: radius), r, g, b, a, width)
            case let .ellipse(r, g, b, a): fill(.ellipse(in: rect), r, g, b, a)
            case let .strokeEllipse(r, g, b, a, width): stroke(.ellipse(in: rect), r, g, b, a, width)
            case let .capsule(r, g, b, a): fill(.roundedRect(rect, radius: min(rect.width, rect.height) / 2), r, g, b, a)
            case let .path(_, r, g, b, a, isStroke, width, elements):
                let path = Path(elements)
                let bounds = path.boundingRect
                let geometry = path.renderPath(offsetX: rect.x - bounds.origin.x, offsetY: rect.y - bounds.origin.y)
                if isStroke { stroke(geometry, r, g, b, a, width) } else { fill(geometry, r, g, b, a) }
            case let .text(string, name, size, bold, italic, r, g, b, a):
                commands.append(.text(renderText(string, name, size, bold, italic, color(r, g, b, a), item.textStyle),
                                      in: rect))
            case let .image(name, bundle, system):
                guard rect.width > 0, rect.height > 0 else { continue }
                let source: RenderImage.Source = system
                    ? .systemSymbol(name, pointSize: rect.height, tint: nil)
                    : .named(name, bundlePath: bundle.flatMap { Bundle(identifier: $0)?.bundlePath ?? Bundle(path: $0)?.bundlePath })
                commands.append(.image(.init(source: source), in: rect))
            case let .encodedImage(image):
                guard rect.width > 0, rect.height > 0 else { continue }
                commands.append(.image(.init(source: .encoded(image.data)), in: rect))
            case let .symbol(name, size, r, g, b, a, mode):
                guard rect.width > 0, rect.height > 0 else { continue }
                let tint = color(r, g, b, a)
                let rendered: RenderSymbolMode = switch mode {
                case .hierarchical?: .hierarchical
                case .multicolor?: .multicolor
                case .palette?: .palette([tint])
                default: .monochrome
                }
                commands.append(.image(.init(source: .systemSymbol(name, pointSize: size, tint: tint, mode: rendered)),
                                       in: rect))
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
            case let .beginClip(radius, ellipse, elements, evenOdd, antialiased):
                commands.append(.save); endings.append(.restore)
                let path = elements.map { Path($0).renderPath(offsetX: rect.x, offsetY: rect.y) }
                    ?? (ellipse ? RenderPath.ellipse(in: rect) : .roundedRect(rect, radius: radius))
                let rule: RenderFillRule = evenOdd ? .evenOdd : .nonZero
                commands.append(antialiased ? .clip(path, rule: rule) : .clipAliased(path, rule: rule))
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
                let matrix = transform.affine(origin: item.frame, size: item.size)
                commands.append(.save); endings.append(.restore)
                commands.append(.transform(.init(a: matrix.a, b: matrix.b, c: matrix.c, d: matrix.d,
                                                 tx: matrix.tx, ty: matrix.ty)))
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
            case .hitRegion, .lifecycle, .overlay: break
            }
        }
        guard endings.isEmpty else { throw DisplayListConversionError.unbalancedEffects }
        return RenderDisplayList(commands: commands)
    }
}

extension Text {
    /// The text as the renderer draws it, without its color, for measuring it the same way.
    @_spi(Host) public var renderText: RenderText {
        let font = measuredStyle
        return AtomicCore.renderText(displayString, font.fontName, font.size, font.isBold, font.isItalic, .black, textStyle)
    }
}

/// The text the renderer draws for a text item set with `style`.
func renderText(_ string: String, _ name: String, _ size: Double, _ bold: Bool, _ italic: Bool,
                        _ color: RenderColor, _ style: _TextStyle) -> RenderText {
    var text = RenderText(string, fontName: name, fontSize: size, isBold: bold, isItalic: italic, color: color,
                          alignment: style.alignment == .center ? .center : style.alignment == .trailing ? .trailing : .leading)
    text.weight = style.weight
    text.design = switch style.design {
    case .default: .default
    case .serif: .serif
    case .rounded: .rounded
    case .monospaced: .monospaced
    }
    text.isUnderlined = style.isUnderlined
    text.isStrikethrough = style.isStrikethrough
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
    return text
}
