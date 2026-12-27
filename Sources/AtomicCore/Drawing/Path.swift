import AtomicRender
import AtomicGraph
import AtomicGraphics

/// A 2D geometric path (`SwiftUI.Path` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Path: Equatable, Sendable {
    /// An element in a 2D path.
    /// One stretch of the path, in the geometry of the display list.
    public enum Segment: Equatable, Sendable {
        case move(to: LayoutPoint)
        case line(to: LayoutPoint)
        case quadCurve(to: LayoutPoint, control: LayoutPoint)
        case curve(to: LayoutPoint, control1: LayoutPoint, control2: LayoutPoint)
        case closeSubpath
    }

    private enum Storage: Equatable, Sendable {
        case empty
        case moved(LayoutPoint)
        case line(LayoutPoint, LayoutPoint)
        case ellipse(LayoutRect)
        case general([Segment])
    }

    private var storage: Storage

    var inlineEllipse: LayoutRect? {
        if case let .ellipse(r) = storage { return r }
        return nil
    }

    var inlineLine: (LayoutPoint, LayoutPoint)? {
        if case let .line(a, b) = storage { return (a, b) }
        return nil
    }

    public var elements: [Segment] {
        get {
            switch storage {
            case .empty: return []
            case .moved(let p): return [.move(to: p)]
            case let .line(a, b): return [.move(to: a), .line(to: b)]
            case .ellipse(let rect): return Self.ellipseSegments(in: rect)
            case .general(let list): return list
            }
        }
        set {
            storage = newValue.isEmpty ? .empty : .general(newValue)
        }
    }

    public static func == (lhs: Path, rhs: Path) -> Bool {
        switch (lhs.storage, rhs.storage) {
        case (.empty, .empty): return true
        case let (.moved(a), .moved(b)): return a == b
        case let (.line(a1, b1), .line(a2, b2)): return a1 == a2 && b1 == b2
        case let (.ellipse(a), .ellipse(b)): return a == b
        case let (.general(a), .general(b)): return a == b
        default: return lhs.elements == rhs.elements
        }
    }

    public init() {
        self.storage = .empty
    }

    public init(_ elements: [Segment]) {
        self.storage = elements.isEmpty ? .empty : .general(elements)
    }

    public init(_ rect: LayoutRect) {
        self.storage = .general([
            .move(to: rect.origin),
            .line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y)),
            .line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height)),
            .line(to: LayoutPoint(x: rect.origin.x, y: rect.origin.y + rect.size.height)),
            .closeSubpath
        ])
    }

    public init(ellipseIn rect: LayoutRect) {
        self.storage = .ellipse(rect)
    }

    private static func ellipseSegments(in rect: LayoutRect) -> [Segment] {
        let center = LayoutPoint(x: rect.origin.x + rect.size.width / 2, y: rect.origin.y + rect.size.height / 2)
        let rx = rect.size.width / 2
        let ry = rect.size.height / 2
        // Approximate circle / ellipse with 4 cubic bezier segments
        let c = 0.5522847498307935
        return [
            .move(to: LayoutPoint(x: center.x + rx, y: center.y)),
            .curve(
                to: LayoutPoint(x: center.x, y: center.y + ry),
                control1: LayoutPoint(x: center.x + rx, y: center.y + c * ry),
                control2: LayoutPoint(x: center.x + c * rx, y: center.y + ry)
            ),
            .curve(
                to: LayoutPoint(x: center.x - rx, y: center.y),
                control1: LayoutPoint(x: center.x - c * rx, y: center.y + ry),
                control2: LayoutPoint(x: center.x - rx, y: center.y + c * ry)
            ),
            .curve(
                to: LayoutPoint(x: center.x, y: center.y - ry),
                control1: LayoutPoint(x: center.x - rx, y: center.y - c * ry),
                control2: LayoutPoint(x: center.x - c * rx, y: center.y - ry)
            ),
            .curve(
                to: LayoutPoint(x: center.x + rx, y: center.y),
                control1: LayoutPoint(x: center.x + c * rx, y: center.y - ry),
                control2: LayoutPoint(x: center.x + rx, y: center.y - c * ry)
            ),
            .closeSubpath
        ]
    }

    private mutating func materializeAndAppend(_ segment: Segment) {
        var list = elements
        list.append(segment)
        storage = .general(list)
    }

    public mutating func move(to point: LayoutPoint) {
        if case .empty = storage {
            storage = .moved(point)
        } else {
            materializeAndAppend(.move(to: point))
        }
    }

    public mutating func addLine(to point: LayoutPoint) {
        if case let .moved(start) = storage {
            storage = .line(start, point)
        } else {
            materializeAndAppend(.line(to: point))
        }
    }

    /// Adds a cubic Bézier curve to `point` (`SwiftUI.Path.addCurve(to:control1:control2:)`).
    public mutating func addCurve(to point: LayoutPoint, control1: LayoutPoint, control2: LayoutPoint) {
        materializeAndAppend(.curve(to: point, control1: control1, control2: control2))
    }

    /// Adds a quadratic Bézier curve to `point` (`SwiftUI.Path.addQuadCurve(to:control:)`).
    public mutating func addQuadCurve(to point: LayoutPoint, control: LayoutPoint) {
        materializeAndAppend(.quadCurve(to: point, control: control))
    }

    public mutating func closeSubpath() {
        materializeAndAppend(.closeSubpath)
    }

    public mutating func addRect(_ rect: LayoutRect) {
        var list = elements
        list.append(.move(to: rect.origin))
        list.append(.line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y)))
        list.append(.line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height)))
        list.append(.line(to: LayoutPoint(x: rect.origin.x, y: rect.origin.y + rect.size.height)))
        list.append(.closeSubpath)
        storage = .general(list)
    }

    public mutating func addEllipse(in rect: LayoutRect) {
        if case .empty = storage {
            storage = .ellipse(rect)
            return
        }
        var list = elements
        list.append(contentsOf: Self.ellipseSegments(in: rect))
        storage = .general(list)
    }

    public mutating func addPath(_ other: Path) {
        if case .empty = storage {
            storage = other.storage
            return
        }
        if other.isEmpty { return }
        var list = elements
        list.append(contentsOf: other.elements)
        storage = .general(list)
    }

    public var isEmpty: Bool {
        if case .empty = storage { return true }
        if case let .general(list) = storage { return list.isEmpty }
        return false
    }

    /// The smallest rectangle that holds the path; the control points of its curves may be out of it.
    public var boundingRect: LayoutRect {
        switch storage {
        case .empty:
            return .zero
        case .moved(let p):
            return LayoutRect(x: p.x, y: p.y, width: 0, height: 0)
        case let .line(a, b):
            let minX = min(a.x, b.x), minY = min(a.y, b.y)
            return LayoutRect(x: minX, y: minY, width: max(a.x, b.x) - minX, height: max(a.y, b.y) - minY)
        case .ellipse(let rect):
            let minX = min(rect.origin.x, rect.origin.x + rect.size.width)
            let minY = min(rect.origin.y, rect.origin.y + rect.size.height)
            return LayoutRect(x: minX, y: minY, width: abs(rect.size.width), height: abs(rect.size.height))
        case .general:
            break
        }
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        func add(_ p: LayoutPoint) {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        /// Adds the points where a cubic curve turns back, when a control point is out of what there is so far.
        func addTurns(_ p0: LayoutPoint, _ p1: LayoutPoint, _ p2: LayoutPoint, _ p3: LayoutPoint) {
            func isOut(_ p: LayoutPoint) -> Bool { p.x < minX || p.x > maxX || p.y < minY || p.y > maxY }
            guard isOut(p1) || isOut(p2) else { return }
            func turns(_ a: Double, _ b: Double, _ c: Double, _ d: Double) {
                // The roots of the derivative.
                let (q2, q1, q0) = (d - 3 * c + 3 * b - a, 2 * (c - 2 * b + a), b - a)
                let roots: [Double]
                if abs(q2) < 1e-12 {
                    roots = q1 == 0 ? [] : [-q0 / q1]
                } else {
                    let inside = q1 * q1 - 4 * q2 * q0
                    guard inside >= 0 else { return }
                    let root = inside.squareRoot()
                    roots = [(-q1 + root) / (2 * q2), (-q1 - root) / (2 * q2)]
                }
                for t in roots where t > 0 && t < 1 {
                    let u = 1 - t
                    let (k0, k1, k2, k3) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
                    add(LayoutPoint(x: k0 * p0.x + k1 * p1.x + k2 * p2.x + k3 * p3.x,
                                    y: k0 * p0.y + k1 * p1.y + k2 * p2.y + k3 * p3.y))
                }
            }
            turns(p0.x, p1.x, p2.x, p3.x)
            turns(p0.y, p1.y, p2.y, p3.y)
        }
        var start = LayoutPoint.zero, current = LayoutPoint.zero
        for element in elements {
            switch element {
            case .move(to: let p):
                add(p)
                (start, current) = (p, p)
            case .line(to: let p):
                add(p)
                current = p
            case .quadCurve(to: let p, control: let c):
                add(p)
                addTurns(current, current.mixed(with: c, by: 2.0 / 3), p.mixed(with: c, by: 2.0 / 3), p)
                current = p
            case .curve(to: let p, control1: let c1, control2: let c2):
                add(p)
                addTurns(current, c1, c2, p)
                current = p
            case .closeSubpath:
                current = start
            }
        }
        guard minX.isFinite, minY.isFinite, maxX.isFinite, maxY.isFinite else { return .zero }
        return LayoutRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }

    mutating func append(_ element: Segment) {
        materializeAndAppend(element)
    }
}

extension Path {
    /// The path with every point mapped by `transform`.
    func mapped(by transform: AtomicGraphics.CGAffineTransform) -> Path {
        func mapped(_ p: LayoutPoint) -> LayoutPoint {
            let point = AtomicGraphics.CGPoint(x: p.x, y: p.y).applying(transform)
            return LayoutPoint(x: point.x, y: point.y)
        }
        return Path(elements.map { element in
            switch element {
            case let .move(to: p): .move(to: mapped(p))
            case let .line(to: p): .line(to: mapped(p))
            case let .quadCurve(to: p, control: c): .quadCurve(to: mapped(p), control: mapped(c))
            case let .curve(to: p, control1: c1, control2: c2):
                .curve(to: mapped(p), control1: mapped(c1), control2: mapped(c2))
            case .closeSubpath: .closeSubpath
            }
        })
    }

    /// The path with `transform` applied about `anchor` of `rect`.
    private func applying(_ transform: AtomicGraphics.CGAffineTransform, about anchor: UnitPoint, in rect: LayoutRect) -> Path {
        let x = rect.origin.x + anchor.x * rect.size.width, y = rect.origin.y + anchor.y * rect.size.height
        let about = AtomicGraphics.CGAffineTransform(translationX: -x, y: -y)
            .concatenating(transform)
            .concatenating(AtomicGraphics.CGAffineTransform(translationX: x, y: y))
        return mapped(by: about)
    }

    func transformed(a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) -> Path {
        mapped(by: .init(a: a, b: b, c: c, d: d, tx: tx, ty: ty))
    }

    func scaled(x: Double, y: Double, about anchor: UnitPoint, in rect: LayoutRect) -> Path {
        applying(.init(scaleX: x, y: y), about: anchor, in: rect)
    }

    func rotated(by radians: Double, about anchor: UnitPoint, in rect: LayoutRect) -> Path {
        applying(.init(rotationAngle: radians), about: anchor, in: rect)
    }

    /// The path moved by `dx` and `dy`.
    public func offsetBy(dx: Double, dy: Double) -> Path {
        guard dx != 0 || dy != 0 else { return self }
        func moved(_ p: LayoutPoint) -> LayoutPoint { LayoutPoint(x: p.x + dx, y: p.y + dy) }
        return Path(elements.map { element in
            switch element {
            case let .move(to: p): .move(to: moved(p))
            case let .line(to: p): .line(to: moved(p))
            case let .quadCurve(to: p, control: c): .quadCurve(to: moved(p), control: moved(c))
            case let .curve(to: p, control1: c1, control2: c2): .curve(to: moved(p), control1: moved(c1), control2: moved(c2))
            case .closeSubpath: .closeSubpath
            }
        })
    }

    var graphicsPath: AtomicGraphics.CGPath {
        let path = AtomicGraphics.CGPath()
        func point(_ value: LayoutPoint) -> AtomicGraphics.CGPoint {
            AtomicGraphics.CGPoint(x: value.x, y: value.y)
        }
        for element in elements {
            switch element {
            case .move(let p): path.move(to: point(p))
            case .line(let p): path.addLine(to: point(p))
            case .quadCurve(let p, let c): path.addQuadCurve(to: point(p), control: point(c))
            case .curve(let p, let c1, let c2): path.addCurve(to: point(p), control1: point(c1), control2: point(c2))
            case .closeSubpath: path.closeSubpath()
            }
        }
        return path
    }
}

extension Path: Shape {
    public typealias Body = Never

    public var body: Never {
        fatalError("Path.body cannot be evaluated directly")
    }

    /// A path is its own shape, at its own place in any rectangle.
    public func path(in rect: LayoutRect) -> Path {
        self
    }

    public var displayListContent: DisplayListContent {
        .path(
            description: "Path(\(elements.count) elements)",
            colorRed: 1.0,
            colorGreen: 1.0,
            colorBlue: 1.0,
            colorAlpha: 1.0,
            isStroke: false,
            lineWidth: 1.0,
            elements: elements
        )
    }
}

// MARK: - Rounded rectangles

extension Path {
    /// A rectangle with rounded corners, traced clockwise from the middle of its right side as SwiftUI does.
    init(rounded rect: LayoutRect, corners: RenderPath.Corners, style: RoundedCornerStyle) {
        func point(_ p: RenderPoint) -> LayoutPoint { LayoutPoint(x: p.x, y: p.y) }
        self.init()
        elements = RenderPath.rounded(
            RenderRect(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height),
            corners: corners, continuous: style == .continuous
        ).elements.map { element in
            switch element {
            case let .move(to): .move(to: point(to))
            case let .line(to): .line(to: point(to))
            case let .quad(control, end): .quadCurve(to: point(end), control: point(control))
            case let .cubic(control1, control2, end):
                .curve(to: point(end), control1: point(control1), control2: point(control2))
            case .close: .closeSubpath
            }
        }
    }
}
