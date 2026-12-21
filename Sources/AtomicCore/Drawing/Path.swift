import AtomicGraph
import AtomicGraphics

/// A 2D geometric path (`SwiftUI.Path` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Path: Equatable, Sendable {
    /// An element in a 2D path.
    public enum Element: Equatable, Sendable {
        case move(to: LayoutPoint)
        case line(to: LayoutPoint)
        case quadCurve(to: LayoutPoint, control: LayoutPoint)
        case curve(to: LayoutPoint, control1: LayoutPoint, control2: LayoutPoint)
        case closeSubpath
    }

    public private(set) var elements: [Element]

    public init() {
        self.elements = []
    }

    public init(_ elements: [Element]) {
        self.elements = elements
    }

    public init(_ rect: LayoutRect) {
        self.elements = [
            .move(to: rect.origin),
            .line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y)),
            .line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height)),
            .line(to: LayoutPoint(x: rect.origin.x, y: rect.origin.y + rect.size.height)),
            .closeSubpath
        ]
    }

    public init(ellipseIn rect: LayoutRect) {
        let center = LayoutPoint(x: rect.origin.x + rect.size.width / 2, y: rect.origin.y + rect.size.height / 2)
        let rx = rect.size.width / 2
        let ry = rect.size.height / 2
        // Approximate circle / ellipse with 4 cubic bezier segments
        let c = 0.5522847498307935
        self.elements = [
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

    public mutating func move(to point: LayoutPoint) {
        elements.append(.move(to: point))
    }

    public mutating func addLine(to point: LayoutPoint) {
        elements.append(.line(to: point))
    }

    /// Adds a cubic Bézier curve to `point` (`SwiftUI.Path.addCurve(to:control1:control2:)`).
    public mutating func addCurve(to point: LayoutPoint, control1: LayoutPoint, control2: LayoutPoint) {
        elements.append(.curve(to: point, control1: control1, control2: control2))
    }

    /// Adds a quadratic Bézier curve to `point` (`SwiftUI.Path.addQuadCurve(to:control:)`).
    public mutating func addQuadCurve(to point: LayoutPoint, control: LayoutPoint) {
        elements.append(.quadCurve(to: point, control: control))
    }

    public mutating func closeSubpath() {
        elements.append(.closeSubpath)
    }

    public mutating func addRect(_ rect: LayoutRect) {
        elements.append(.move(to: rect.origin))
        elements.append(.line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y)))
        elements.append(.line(to: LayoutPoint(x: rect.origin.x + rect.size.width, y: rect.origin.y + rect.size.height)))
        elements.append(.line(to: LayoutPoint(x: rect.origin.x, y: rect.origin.y + rect.size.height)))
        elements.append(.closeSubpath)
    }

    public mutating func addEllipse(in rect: LayoutRect) {
        let ellipse = Path(ellipseIn: rect)
        elements.append(contentsOf: ellipse.elements)
    }

    public mutating func addPath(_ other: Path) {
        elements.append(contentsOf: other.elements)
    }

    public var isEmpty: Bool {
        elements.isEmpty
    }

    /// The bounding box containing all points of the path.
    public var boundingRect: LayoutRect {
        guard !elements.isEmpty else { return .zero }
        var minX = Double.infinity
        var minY = Double.infinity
        var maxX = -Double.infinity
        var maxY = -Double.infinity

        for el in elements {
            let pts: [LayoutPoint]
            switch el {
            case .move(to: let pt), .line(to: let pt):
                pts = [pt]
            case .quadCurve(to: let pt, control: let c):
                pts = [pt, c]
            case .curve(to: let pt, control1: let c1, control2: let c2):
                pts = [pt, c1, c2]
            case .closeSubpath:
                pts = []
            }
            for p in pts {
                minX = min(minX, p.x)
                minY = min(minY, p.y)
                maxX = max(maxX, p.x)
                maxY = max(maxY, p.y)
            }
        }
        guard minX.isFinite, minY.isFinite, maxX.isFinite, maxY.isFinite else { return .zero }
        return LayoutRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }
}

extension Path {
    /// The path with every point mapped by `transform`.
    func applying(_ transform: AtomicGraphics.CGAffineTransform) -> Path {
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
        return applying(about)
    }

    func transformed(a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) -> Path {
        applying(.init(a: a, b: b, c: c, d: d, tx: tx, ty: ty))
    }

    func scaled(x: Double, y: Double, about anchor: UnitPoint, in rect: LayoutRect) -> Path {
        applying(.init(scaleX: x, y: y), about: anchor, in: rect)
    }

    func rotated(by radians: Double, about anchor: UnitPoint, in rect: LayoutRect) -> Path {
        applying(.init(rotationAngle: radians), about: anchor, in: rect)
    }

    /// The path moved by `dx` and `dy`.
    func offsetBy(dx: Double, dy: Double) -> Path {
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

    nonisolated public static func _makeView(
        view: _GraphValue<Path>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        return makeNodeOutputs(in: inputs.owner) {
            let path = source.value
            let bounds = path.boundingRect
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in
                    LayoutSize(
                        width: proposal.width ?? bounds.size.width,
                        height: proposal.height ?? bounds.size.height
                    )
                },
                draw: { frame in
                    [DisplayListItem(
                        frame: LayoutPoint(x: frame.origin.x + bounds.origin.x, y: frame.origin.y + bounds.origin.y),
                        size: bounds.size,
                        version: DisplayVersion(value: 1),
                        identity: identity,
                        payload: 5,
                        content: path.displayListContent
                    )]
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Path>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

// MARK: - Rounded rectangles

extension Path {
    public init(roundedRect rect: LayoutRect, cornerRadius: Double) {
        let r = max(0, min(cornerRadius, min(rect.width, rect.height) / 2))
        let x0 = rect.origin.x
        let y0 = rect.origin.y
        let x1 = x0 + rect.width
        let y1 = y0 + rect.height
        let c = 0.5522847498307935 * r
        self.elements = [
            .move(to: LayoutPoint(x: x0 + r, y: y0)),
            .line(to: LayoutPoint(x: x1 - r, y: y0)),
            .curve(
                to: LayoutPoint(x: x1, y: y0 + r),
                control1: LayoutPoint(x: x1 - r + c, y: y0),
                control2: LayoutPoint(x: x1, y: y0 + r - c)
            ),
            .line(to: LayoutPoint(x: x1, y: y1 - r)),
            .curve(
                to: LayoutPoint(x: x1 - r, y: y1),
                control1: LayoutPoint(x: x1, y: y1 - r + c),
                control2: LayoutPoint(x: x1 - r + c, y: y1)
            ),
            .line(to: LayoutPoint(x: x0 + r, y: y1)),
            .curve(
                to: LayoutPoint(x: x0, y: y1 - r),
                control1: LayoutPoint(x: x0 + r - c, y: y1),
                control2: LayoutPoint(x: x0, y: y1 - r + c)
            ),
            .line(to: LayoutPoint(x: x0, y: y0 + r)),
            .curve(
                to: LayoutPoint(x: x0 + r, y: y0),
                control1: LayoutPoint(x: x0, y: y0 + r - c),
                control2: LayoutPoint(x: x0 + r - c, y: y0)
            ),
            .closeSubpath
        ]
    }
}
