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
}

extension Path {
    /// A Boolean value indicating whether the path contains no elements.
    public var isEmpty: Bool {
        elements.isEmpty
    }
}
