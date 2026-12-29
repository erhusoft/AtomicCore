import Foundation
import AtomicRender

/// What a canvas drew, kept as one piece.
///
/// A canvas may draw thousands of things, and none of them is a view: the views around the canvas only have to know of the
/// whole. It is made once each time the canvas draws and shared by all the lists it is in.
public final class DrawnPicture: Equatable, @unchecked Sendable {
    /// A contiguous run of pre-built render commands or legacy display-list items, kept in exact painter's order.
    enum Chunk: @unchecked Sendable {
        case commands([RenderCommand])
        case items([DisplayListItem])
    }

    /// What was drawn, in order, from the corner of the canvas.
    let chunks: [Chunk]
    /// Materializes `chunks` as `DisplayListItem`s on demand (used by diagnostics and tests; the render path uses
    /// `commands(at:)` directly without allocating `DisplayListItem`s for direct commands).
    var items: [DisplayListItem] {
        var result: [DisplayListItem] = []
        for chunk in chunks {
            switch chunk {
            case .items(let list):
                result.append(contentsOf: list)
            case .commands(let cmds):
                result.reserveCapacity(result.count + cmds.count)
                for cmd in cmds {
                    if let item = Self.displayListItem(for: cmd) { result.append(item) }
                }
            }
        }
        return result
    }

    private static func displayListItem(for command: RenderCommand) -> DisplayListItem? {
        switch command {
        case let .fill(path, .color(c), _):
            let bounds = pathBounds(path.elements) ?? RenderRect(x: 0, y: 0, width: 0, height: 0)
            let segments = pathSegments(path.elements)
            return DisplayListItem(
                frame: LayoutPoint(x: bounds.x, y: bounds.y),
                size: LayoutSize(width: bounds.width, height: bounds.height),
                version: DisplayVersion(value: 1), identity: 0, payload: 5,
                content: .path(description: "Canvas path", colorRed: c.red, colorGreen: c.green, colorBlue: c.blue, colorAlpha: c.alpha,
                               isStroke: false, lineWidth: 1, elements: segments),
                isPlacedExactly: true
            )
        case let .stroke(path, .color(c), style):
            let bounds = pathBounds(path.elements) ?? RenderRect(x: 0, y: 0, width: 0, height: 0)
            let segments = pathSegments(path.elements)
            var item = DisplayListItem(
                frame: LayoutPoint(x: bounds.x, y: bounds.y),
                size: LayoutSize(width: bounds.width, height: bounds.height),
                version: DisplayVersion(value: 1), identity: 0, payload: 5,
                content: .path(description: "Canvas path", colorRed: c.red, colorGreen: c.green, colorBlue: c.blue, colorAlpha: c.alpha,
                               isStroke: true, lineWidth: style.width, elements: segments),
                isPlacedExactly: true
            )
            if style.lineCap != .butt || style.lineJoin != .miter || style.miterLimit != 10 || !style.dash.isEmpty || style.dashPhase != 0 {
                item.strokeStyle = StrokeStyle(
                    lineWidth: CGFloat(style.width),
                    lineCap: style.lineCap == .round ? .round : style.lineCap == .square ? .square : .butt,
                    lineJoin: style.lineJoin == .round ? .round : style.lineJoin == .bevel ? .bevel : .miter,
                    miterLimit: CGFloat(style.miterLimit),
                    dash: style.dash.map { CGFloat($0) },
                    dashPhase: CGFloat(style.dashPhase)
                )
            }
            return item
        default:
            return nil
        }
    }

    private static func pathSegments(_ elements: [RenderPath.Element]) -> [Path.Segment] {
        var out: [Path.Segment] = []
        out.reserveCapacity(elements.count)
        for element in elements {
            switch element {
            case let .move(p): out.append(.move(to: LayoutPoint(x: p.x, y: p.y)))
            case let .line(p): out.append(.line(to: LayoutPoint(x: p.x, y: p.y)))
            case let .quad(c, p): out.append(.quadCurve(to: LayoutPoint(x: p.x, y: p.y), control: LayoutPoint(x: c.x, y: c.y)))
            case let .cubic(c1, c2, p): out.append(.curve(to: LayoutPoint(x: p.x, y: p.y),
                                                          control1: LayoutPoint(x: c1.x, y: c1.y),
                                                          control2: LayoutPoint(x: c2.x, y: c2.y)))
            case .close: out.append(.closeSubpath)
            }
        }
        return out
    }
    /// Draws the canvas in another size, as it is on its way from one to another.
    private let redraw: ((LayoutSize) -> [Chunk])?

    private let lock = NSLock()
    /// What the renderer draws, for the place it was last drawn at.
    private var rendered: (origin: LayoutPoint, commands: [RenderCommand])?
    /// Where it draws, once somebody asks.
    private var knownArea: RenderRect??

    init(items: [DisplayListItem], redraw: ((LayoutSize) -> [DisplayListItem])? = nil) {
        self.chunks = items.isEmpty ? [] : [.items(items)]
        self.redraw = redraw.map { fn in { size in
            let made = fn(size)
            return made.isEmpty ? [] : [.items(made)]
        } }
    }

    init(chunks: [Chunk], redraw: ((LayoutSize) -> [Chunk])? = nil) {
        self.chunks = chunks
        self.redraw = redraw
    }

    /// What the canvas draws in `size`, which is not its own.
    func drawn(in size: LayoutSize) -> DrawnPicture {
        guard let redraw else { return self }
        return DrawnPicture(chunks: redraw(size), redraw: redraw)
    }

    /// What the renderer draws with the corner of the canvas at `origin`, together: between what opens and closes a group.
    func commands(at origin: LayoutPoint) throws -> [RenderCommand] {
        lock.lock()
        defer { lock.unlock() }
        if let rendered, rendered.origin == origin { return rendered.commands }
        let commands = try buildCommands(at: origin)
        rendered = (origin, commands)
        return commands
    }

    /// Appends the commands of this picture at `origin` directly into `out`, avoiding an intermediate copy for
    /// single-chunk direct-command canvases.
    func appendCommands(at origin: LayoutPoint, into out: inout [RenderCommand]) throws {
        lock.lock()
        if let rendered, rendered.origin == origin {
            let cached = rendered.commands
            lock.unlock()
            out.reserveCapacity(out.count + cached.count)
            out.append(contentsOf: cached)
            return
        }
        lock.unlock()
        if chunks.count == 1, case let .commands(cmds) = chunks[0] {
            guard !cmds.isEmpty else { return }
            let needsTranslate = origin.x != 0 || origin.y != 0
            out.reserveCapacity(out.count + cmds.count + (needsTranslate ? 5 : 2))
            out.append(.save)
            if needsTranslate {
                out.append(.save)
                out.append(.transform(RenderTransform(a: 1, b: 0, c: 0, d: 1, tx: origin.x, ty: origin.y)))
                out.append(contentsOf: cmds)
                out.append(.restore)
            } else {
                out.append(contentsOf: cmds)
            }
            out.append(.restore)
            return
        }
        let built = try commands(at: origin)
        out.reserveCapacity(out.count + built.count)
        out.append(contentsOf: built)
    }

    private func buildCommands(at origin: LayoutPoint) throws -> [RenderCommand] {
        guard !chunks.isEmpty else { return [] }
        if chunks.count == 1, case let .items(items) = chunks[0] {
            return try RenderListBuilder.commands(of: items, from: origin)
        }
        var estimated = 6
        for chunk in chunks {
            switch chunk {
            case .commands(let cmds): estimated += cmds.count + 4
            case .items(let items): estimated += items.count + 4
            }
        }
        let needsTranslate = origin.x != 0 || origin.y != 0
        var out: [RenderCommand] = []
        out.reserveCapacity(estimated)
        out.append(.save)
        for chunk in chunks {
            switch chunk {
            case .commands(let cmds):
                guard !cmds.isEmpty else { continue }
                if needsTranslate {
                    out.append(.save)
                    out.append(.transform(RenderTransform(a: 1, b: 0, c: 0, d: 1, tx: origin.x, ty: origin.y)))
                    out.append(contentsOf: cmds)
                    out.append(.restore)
                } else {
                    out.append(contentsOf: cmds)
                }
            case .items(let items):
                guard !items.isEmpty else { continue }
                out.append(contentsOf: try RenderListBuilder.commands(of: items, from: origin))
            }
        }
        out.append(.restore)
        return out
    }

    /// The area that is drawn on, from the corner of the canvas. It is empty when nothing is drawn, and `nil` when it is
    /// not known.
    func area() throws -> RenderRect? {
        lock.lock()
        defer { lock.unlock() }
        if let knownArea { return knownArea }
        let area = try computeArea()
        knownArea = .some(area)
        return area
    }

    private static func union(_ a: RenderRect, _ b: RenderRect) -> RenderRect {
        let left = min(a.x, b.x), top = min(a.y, b.y)
        return RenderRect(x: left, y: top, width: max(a.x + a.width, b.x + b.width) - left,
                          height: max(a.y + a.height, b.y + b.height) - top)
    }

    private func computeArea() throws -> RenderRect? {
        guard !chunks.isEmpty else { return RenderRect(x: 0, y: 0, width: 0, height: 0) }
        var total: RenderRect?
        for chunk in chunks {
            switch chunk {
            case .commands(let cmds):
                for cmd in cmds {
                    guard let rect = Self.bounds(of: cmd) else { continue }
                    total = total.map { Self.union($0, rect) } ?? rect
                }
            case .items(let items):
                guard let rect = try RenderListBuilder.area(of: items) else { return nil }
                if rect.width > 0 || rect.height > 0 {
                    total = total.map { Self.union($0, rect) } ?? rect
                }
            }
        }
        return total ?? RenderRect(x: 0, y: 0, width: 0, height: 0)
    }

    private static func bounds(of command: RenderCommand) -> RenderRect? {
        switch command {
        case let .fill(path, _, _):
            return pathBounds(path)
        case let .stroke(path, _, style):
            guard let rect = pathBounds(path) else { return nil }
            let pad = max(1, style.width * max(1, style.miterLimit) * 0.5)
            return RenderRect(x: rect.x - pad, y: rect.y - pad, width: rect.width + pad * 2, height: rect.height + pad * 2)
        default:
            return nil
        }
    }

    private static func pathBounds(_ path: RenderPath) -> RenderRect? {
        if let primitive = path.primitive {
            switch primitive {
            case .ellipse(let r): return r
            case let .line(a, b):
                let minX = min(a.x, b.x), minY = min(a.y, b.y)
                return RenderRect(x: minX, y: minY, width: max(a.x, b.x) - minX, height: max(a.y, b.y) - minY)
            }
        }
        return pathBounds(path.elements)
    }

    private static func pathBounds(_ elements: [RenderPath.Element]) -> RenderRect? {
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity
        func include(_ p: RenderPoint) {
            if p.x < minX { minX = p.x }
            if p.y < minY { minY = p.y }
            if p.x > maxX { maxX = p.x }
            if p.y > maxY { maxY = p.y }
        }
        for element in elements {
            switch element {
            case let .move(p), let .line(p):
                include(p)
            case let .quad(c, p):
                include(c); include(p)
            case let .cubic(c1, c2, p):
                include(c1); include(c2); include(p)
            case .close:
                break
            }
        }
        guard minX.isFinite, minY.isFinite else { return nil }
        return RenderRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }

    /// Two canvases may draw the same, but each time one draws it is another picture.
    public static func == (lhs: DrawnPicture, rhs: DrawnPicture) -> Bool { lhs === rhs }
}
