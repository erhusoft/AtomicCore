import Foundation
import AtomicGraph
import AtomicRender
import enum AtomicGraphics.CGLineCap
import enum AtomicGraphics.CGLineJoin

/// Options for filling a path (`SwiftUI.FillStyle`).
public struct FillStyle: Equatable, Sendable {
    /// A Boolean value that indicates whether the path uses the even-odd winding rule.
    public var isEOFilled: Bool

    /// A Boolean value that indicates whether to apply antialiasing.
    public var isAntialiased: Bool

    public init(eoFill: Bool = false, antialiased: Bool = true) {
        self.isEOFilled = eoFill
        self.isAntialiased = antialiased
    }
}

/// The style of a stroked line (`SwiftUI.StrokeStyle`).
public struct StrokeStyle: Equatable, Sendable {
    public var lineWidth: Double
    /// How the open ends of the line are drawn.
    public var graphicsLineCap: AtomicGraphics.CGLineCap
    /// How the corners of the line are drawn.
    public var graphicsLineJoin: AtomicGraphics.CGLineJoin
    public var miterLimit: Double
    public var dash: [CGFloat]
    public var dashPhase: Double

    public init(
        lineWidth: Double = 1,
        graphicsLineCap: AtomicGraphics.CGLineCap,
        graphicsLineJoin: AtomicGraphics.CGLineJoin = .miter,
        miterLimit: Double = 10,
        dash: [CGFloat] = [],
        dashPhase: Double = 0
    ) {
        self.lineWidth = lineWidth
        self.graphicsLineCap = graphicsLineCap
        self.graphicsLineJoin = graphicsLineJoin
        self.miterLimit = miterLimit
        self.dash = dash
        self.dashPhase = dashPhase
    }
}

/// A shape that has a capsule profile (`SwiftUI.Capsule`).
public struct Capsule: Shape, Equatable, Sendable {
    /// How the ends are rounded.
    public var style: RoundedCornerStyle

    public init(style: RoundedCornerStyle = .continuous) {
        self.style = style
    }

    public var _hasContinuousCorners: Bool { style == .continuous }

    public var displayListContent: DisplayListContent {
        .capsule(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0)
    }

    public func path(in rect: LayoutRect) -> Path {
        let cornerRadius = min(rect.size.width, rect.size.height) / 2
        return RoundedRectangle(cornerRadius: cornerRadius, style: style).path(in: rect)
    }
}

/// A view that displays a filled shape (`SwiftUI._ShapeView`).
public struct _ShapeView<Content: Shape, Style: ShapeStyle>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle

    public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
    }

    public var body: Never {
        fatalError("_ShapeView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let shapeView = source.value
            let style = resolvedShapeStyle(shapeView.style, environment: environment.value)
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in shapeView.shape.sizeThatFits(proposal) },
                draw: { frame in
                    drawn(with: style, in: frame, identity: identity) { style, frame in
                        let item = shapeItem(shapeView.shape, style: style, frame: frame, identity: identity,
                                             fillStyle: shapeView.fillStyle,
                                             deferPath: inputs.base.host?.defersShapePaths == true,
                                             host: inputs.base.host)
                        if let paint = style.imagePaint {
                            return imagePaintItems(paint, filling: item, path: shapeView.shape.path(in: frame),
                                                   environment: environment.value)
                        }
                        if let mesh = style.mesh {
                            return clippedItems(mesh.resolved(in: environment.value).items(
                                in: frame, identity: identity, scale: environment.value.displayScale), to: item,
                                           path: shapeView.shape.path(in: frame))
                        }
                        return shapeView.fillStyle.isAntialiased ? [item]
                            : aliasedItems(item, path: shapeView.shape.path(in: frame), isEOFilled: item.isEOFilled)
                    }
                })
        }
    }
}

/// A view that displays a stroked shape (`SwiftUI.StrokeShapeView`).
public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Background: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    /// What is behind the line, such as the same shape filled.
    public var background: Background

    public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
        self.isAntialiased = isAntialiased
        self.background = background
    }

    public var body: Never {
        fatalError("StrokeShapeView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        makeShapeOutputs(over: view[\.background], inputs: inputs) { inputs in
            let source = view.value
            let environment = inputs.base.environment
            return makeNodeOutputs(in: inputs.owner) {
                let shapeView = source.value
                let style = resolvedShapeStyle(shapeView.style, environment: environment.value)
                let identity = displayIdentity(source.id)
                return LayoutEngineBox(
                    measure: { proposal in shapeView.shape.sizeThatFits(proposal) },
                    draw: { frame in
                        drawn(with: style, in: frame, reach: shapeView.strokeStyle.lineWidth, identity: identity) { style, frame in
                            var item = outline(shapeItem(shapeView.shape, style: style, frame: frame, identity: identity,
                                                         deferPath: inputs.base.host?.defersShapePaths == true,
                                                         host: inputs.base.host),
                                               lineWidth: shapeView.strokeStyle.lineWidth)
                            item.strokeStyle = shapeView.strokeStyle
                            return shapeView.isAntialiased ? [item]
                                : aliasedItems(item, path: shapeView.shape.path(in: frame).strokedPath(shapeView.strokeStyle))
                        }
                    })
            }
        }
    }
}

/// A view that displays a shape stroked inside its border (`SwiftUI.StrokeBorderShapeView`).
public struct StrokeBorderShapeView<Content: InsettableShape, Style: ShapeStyle, Background: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    /// What is behind the line, such as the same shape filled.
    public var background: Background

    public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
        self.isAntialiased = isAntialiased
        self.background = background
    }

    public var body: Never {
        fatalError("StrokeBorderShapeView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        makeShapeOutputs(over: view[\.background], inputs: inputs) { inputs in
            let source = view.value
            let environment = inputs.base.environment
            return makeNodeOutputs(in: inputs.owner) {
                let shapeView = source.value
                let style = resolvedShapeStyle(shapeView.style, environment: environment.value)
                let identity = displayIdentity(source.id)
                return LayoutEngineBox(
                    measure: { proposal in shapeView.shape.sizeThatFits(proposal) },
                    draw: { frame in
                        drawn(with: style, in: frame, identity: identity) { style, frame in
                            // The whole line stays inside the shape's region.
                            let width = shapeView.strokeStyle.lineWidth
                            let inner = LayoutRect(
                                x: frame.origin.x + width / 2,
                                y: frame.origin.y + width / 2,
                                width: max(0, frame.width - width),
                                height: max(0, frame.height - width))
                            let shape = (shapeView.shape as? any _RoundedByRadius)?._inset(by: width / 2) as? Content
                                ?? shapeView.shape
                            var item = outline(shapeItem(shape, style: style, frame: inner, in: frame, identity: identity,
                                                         deferPath: inputs.base.host?.defersShapePaths == true,
                                                         host: inputs.base.host),
                                               lineWidth: width)
                            item.strokeStyle = shapeView.strokeStyle
                            return shapeView.isAntialiased ? [item]
                                : aliasedItems(item, path: shape.path(in: inner).strokedPath(shapeView.strokeStyle))
                        }
                    })
            }
        }
    }
}

/// A shape that represents a trimmed portion of another shape (`SwiftUI._TrimmedShape`).
public struct _TrimmedShape<S: Shape>: Shape {
    public var shape: S
    public var startFraction: Double
    public var endFraction: Double

    public init(shape: S, startFraction: Double, endFraction: Double) {
        self.shape = shape
        self.startFraction = startFraction
        self.endFraction = endFraction
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect).trimmedPath(from: startFraction, to: endFraction)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        shape.sizeThatFits(proposal)
    }

    public var animatableData: AnimatablePair<S.AnimatableData, AnimatablePair<Double, Double>> {
        get { AnimatablePair(first: shape.animatableData, second: AnimatablePair(first: startFraction, second: endFraction)) }
        set {
            shape.animatableData = newValue.first
            (startFraction, endFraction) = (newValue.second.first, newValue.second.second)
        }
    }
}

extension Shape {
    /// Fills this shape with a color or shape style.
    public func fill<S: ShapeStyle>(_ style: S, style fillStyle: FillStyle = FillStyle()) -> _ShapeView<Self, S> {
        _ShapeView(shape: self, style: style, fillStyle: fillStyle)
    }

    /// Strokes the outline of this shape with a color and stroke style.
    public func stroke<S: ShapeStyle>(_ style: S, style strokeStyle: StrokeStyle, antialiased: Bool = true)
        -> StrokeShapeView<Self, S, EmptyView> {
        StrokeShapeView(shape: self, style: style, strokeStyle: strokeStyle, isAntialiased: antialiased, background: EmptyView())
    }

    /// Strokes the outline of this shape with a color and line width.
    public func stroke<S: ShapeStyle>(_ style: S, lineWidth: Double = 1, antialiased: Bool = true)
        -> StrokeShapeView<Self, S, EmptyView> {
        stroke(style, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }

    /// Trims this shape to a fraction of its total path.
    public func trim(from startFraction: Double = 0, to endFraction: Double = 1) -> _TrimmedShape<Self> {
        _TrimmedShape(shape: self, startFraction: startFraction, endFraction: endFraction)
    }
}

/// A shape drawn over another view, with the region of the shape.
private func makeShapeOutputs<Background: View>(
    over background: _GraphValue<Background>, inputs: _ViewInputs, shape: @escaping (_ViewInputs) -> _ViewOutputs
) -> _ViewOutputs {
    guard Background.self != EmptyView.self else { return shape(inputs) }
    return _BackgroundModifier<Background>._makeView(modifier: background[\._asBackground], inputs: inputs) { shape($1) }
}

nonisolated private extension View {
    var _asBackground: _BackgroundModifier<Self> { _BackgroundModifier(background: self) }
}

/// The item of a filled shape or of an outline without smooth edges: its color through the pixels of `path`.
private func aliasedItems(_ item: DisplayListItem, path: Path, isEOFilled: Bool = false) -> [DisplayListItem] {
    guard let (r, g, b, a) = item.content?.plainColor else { return [item] }
    let bounds = path.boundingRect.insetBy(dx: -1, dy: -1)
    let fill = DisplayListItem(frame: bounds.origin, size: bounds.size, version: item.version, identity: item.identity,
                               payload: item.payload, content: .fillRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a))
    func marker(_ content: DisplayListContent) -> DisplayListItem {
        DisplayListItem(frame: .zero, size: .zero, version: DisplayVersion(value: 1), identity: item.identity,
                        payload: 6, content: content)
    }
    return [marker(.beginClip(cornerRadius: 0, isEllipse: false, elements: path.elements, isEOFilled: isEOFilled,
                              antialiased: false)), fill, marker(.endEffect)]
}

private extension DisplayListContent {
    /// The color of a shape painted in one.
    var plainColor: (Double, Double, Double, Double)? {
        switch self {
        case let .fillRect(r, g, b, a), let .strokeRect(r, g, b, a, _), let .roundedRect(_, r, g, b, a),
             let .ellipse(r, g, b, a), let .capsule(r, g, b, a), let .strokeRoundedRect(_, r, g, b, a, _),
             let .strokeEllipse(r, g, b, a, _), let .path(_, r, g, b, a, _, _, _): (r, g, b, a)
        default: nil
        }
    }
}

/// Turns the item of a filled shape into its outline.
private func outline(_ item: DisplayListItem, lineWidth: Double) -> DisplayListItem {
    var item = item
    switch item.content {
    case .fillRect(let r, let g, let b, let a):
        item.content = .strokeRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .roundedRect(let radius, let r, let g, let b, let a):
        item.content = .strokeRoundedRect(
            cornerRadius: radius, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .capsule(let r, let g, let b, let a):
        item.content = .strokeRoundedRect(
            cornerRadius: min(item.size.width, item.size.height) / 2,
            colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .ellipse(let r, let g, let b, let a):
        item.content = .strokeEllipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a, lineWidth: lineWidth)
    case .path(let description, let r, let g, let b, let a, _, _, let elements):
        item.content = .path(
            description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
            isStroke: true, lineWidth: lineWidth, elements: elements)
    default:
        break
    }
    return item
}

private func resolvedShapeStyle(_ style: some ShapeStyle, environment: EnvironmentValues) -> AnyShapeStyle {
    var style = AnyShapeStyle(style)
    // Over an increased background the hierarchical styles are white.
    if environment.backgroundProminence == .increased { style = style.inheriting(AnyShapeStyle(Color.white)) }
    style = style.resolved(in: environment)
    // What is not a plain color is drawn over the shape.
    if style.imagePaint != nil || style.mesh != nil { style.color = .clear }
    return style
}

/// The tiles of an image paint, clipped to the path of a filled shape's item.
///
/// Each tile is the image at `scale` times its size; an image of unknown size is drawn once over the whole shape.
/// The source rectangle is not cropped.
func imagePaintItems(_ paint: ImagePaint, filling item: DisplayListItem, path: Path,
                     environment: EnvironmentValues) -> [DisplayListItem] {
    let bounds = path.boundingRect
    guard bounds.width > 0, bounds.height > 0 else { return [] }
    let elements = path.elements
    let content: DisplayListContent
    let natural: LayoutSize?
    switch paint.image.storage {
    case let .named(name, bundle):
        content = .image(name: name, bundle: bundle, isSystem: false)
        natural = environment.imageProvider.size(of: paint.image.storage, pointSize: 17)
    case let .loaded(image):
        content = .encodedImage(image)
        natural = LayoutSize(width: image.width, height: image.height)
    case let .system(name):
        let color = environment.foregroundStyle.color ?? .black
        content = .symbol(name: name, pointSize: 17, red: color.red, green: color.green, blue: color.blue,
                          alpha: color.opacity, mode: environment.symbolRenderingMode)
        natural = environment.imageProvider.size(of: paint.image.storage, pointSize: 17)
    }
    var tile = bounds.size
    if let natural, natural.width > 0, natural.height > 0 {
        tile = LayoutSize(width: natural.width * paint.scale, height: natural.height * paint.scale)
    }
    func marker(_ content: DisplayListContent) -> DisplayListItem {
        DisplayListItem(frame: .zero, size: .zero, version: DisplayVersion(value: 1), identity: item.identity,
                        payload: 6, content: content)
    }
    var items = [marker(.beginClip(cornerRadius: 0, isEllipse: false, elements: elements, isEOFilled: item.isEOFilled))]
    var y = bounds.origin.y
    while y < bounds.maxY, items.count < 10_000 {
        var x = bounds.origin.x
        while x < bounds.maxX, items.count < 10_000 {
            items.append(DisplayListItem(frame: LayoutPoint(x: x, y: y), size: tile, version: DisplayVersion(value: 1),
                                         identity: item.identity, payload: 2, content: content))
            x += tile.width
        }
        y += tile.height
    }
    items.append(marker(.endEffect))
    return items
}

/// `items` seen only inside of the path of a filled shape's item.
private func clippedItems(_ items: [DisplayListItem], to item: DisplayListItem, path: Path) -> [DisplayListItem] {
    func marker(_ content: DisplayListContent) -> DisplayListItem {
        DisplayListItem(frame: .zero, size: .zero, version: DisplayVersion(value: 1), identity: item.identity,
                        payload: 6, content: content)
    }
    return [marker(.beginClip(cornerRadius: 0, isEllipse: false, elements: path.elements, isEOFilled: item.isEOFilled))]
        + items + [marker(.endEffect)]
}

/// The display item of a filled shape; a color style replaces the shape's default colors.
func shapeItem<S: Shape>(
    _ shape: S,
    style: AnyShapeStyle,
    frame: LayoutRect,
    in view: LayoutRect? = nil,
    identity: UInt32,
    fillStyle: FillStyle = FillStyle(),
    deferPath: Bool = false,
    host: GraphHost? = nil
) -> DisplayListItem {
    let view = view ?? frame
    var frame = frame
    if shape is Circle {
        let side = min(frame.width, frame.height)
        frame = LayoutRect(x: frame.origin.x + (frame.width - side) / 2,
                           y: frame.origin.y + (frame.height - side) / 2, width: side, height: side)
    }
    var content = shape.displayListContent
    var animatableShape: AnimatableShapeSource?
    var deferredPath: DeferredShapePath?
    if case let .path(description, r, g, b, a, isStroke, width, elements) = content {
        if elements.isEmpty {
            animatableShape = TypedShapeSource.make(shape, layoutFrame: frame)
            if deferPath {
                let layoutFrame = frame
                deferredPath = DeferredShapePath(layoutFrame: layoutFrame) { rect in
                    shape.path(in: LayoutRect(origin: .zero, size: rect.size))
                        .offsetBy(dx: rect.origin.x, dy: rect.origin.y)
                }
                host?.hasDeferredPaths = true
            } else {
                let placed = shape.path(in: LayoutRect(origin: .zero, size: frame.size))
                    .offsetBy(dx: frame.origin.x, dy: frame.origin.y)
                frame = placed.boundingRect
                content = .path(description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
                                isStroke: isStroke, lineWidth: width, elements: placed.elements)
            }
        } else {
            let placed = Path(elements).offsetBy(dx: frame.origin.x, dy: frame.origin.y)
            frame = placed.boundingRect
            content = .path(description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
                            isStroke: isStroke, lineWidth: width, elements: placed.elements)
        }
    }
    if let color = style.color {
        let (r, g, b, a) = (color.red, color.green, color.blue, color.opacity)
        switch content {
        case .ellipse:
            content = .ellipse(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case .capsule:
            content = .capsule(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case .roundedRect(let cr, _, _, _, _):
            content = .roundedRect(cornerRadius: cr, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case .fillRect:
            content = .fillRect(colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a)
        case let .path(description, _, _, _, _, isStroke, width, elements):
            content = .path(description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
                            isStroke: isStroke, lineWidth: width, elements: elements)
        default:
            break
        }
    }
    var item = DisplayListItem(
        frame: frame.origin,
        size: frame.size,
        version: DisplayVersion(value: 1),
        identity: identity,
        payload: 4,
        content: content
    )
    item.foregroundGradient = style.gradient(over: frame.size)
    item.isEOFilled = fillStyle.isEOFilled
    if shape._hasContinuousCorners { item.hasContinuousCorners = true }
    item.animatableShape = animatableShape
    item.deferredPath = deferredPath
    if frame != view {
        item.insetsInView = EdgeInsets(top: frame.minY - view.minY, leading: frame.minX - view.minX,
                                       bottom: view.maxY - frame.maxY, trailing: view.maxX - frame.maxX)
    }
    return item
}
