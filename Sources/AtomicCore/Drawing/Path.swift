import AtomicGraph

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

extension Path: View {
    public typealias Body = Never

    public var body: Never {
        fatalError("Path.body cannot be evaluated directly")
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
