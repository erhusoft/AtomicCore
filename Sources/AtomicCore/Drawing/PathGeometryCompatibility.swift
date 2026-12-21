import Foundation

// Preserve the platform geometry overloads exposed by AtomicCore.
extension Path {
    public init(_ rect: CGRect) {
        self.init(LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                             width: Double(rect.size.width), height: Double(rect.size.height)))
    }

    public init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        self.init(
            roundedRect: LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                                    width: Double(rect.size.width), height: Double(rect.size.height)),
            cornerRadius: Double(cornerRadius)
        )
    }

    public init(ellipseIn rect: CGRect) {
        self.init(ellipseIn: LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                                        width: Double(rect.size.width), height: Double(rect.size.height)))
    }

    public mutating func move(to point: CGPoint) {
        move(to: LayoutPoint(x: Double(point.x), y: Double(point.y)))
    }

    public mutating func addLine(to point: CGPoint) {
        addLine(to: LayoutPoint(x: Double(point.x), y: Double(point.y)))
    }

    public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        addCurve(
            to: LayoutPoint(x: Double(point.x), y: Double(point.y)),
            control1: LayoutPoint(x: Double(control1.x), y: Double(control1.y)),
            control2: LayoutPoint(x: Double(control2.x), y: Double(control2.y))
        )
    }

    public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) {
        addQuadCurve(
            to: LayoutPoint(x: Double(point.x), y: Double(point.y)),
            control: LayoutPoint(x: Double(control.x), y: Double(control.y))
        )
    }

    public mutating func addRect(_ rect: CGRect) {
        addRect(LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                           width: Double(rect.size.width), height: Double(rect.size.height)))
    }

    public mutating func addEllipse(in rect: CGRect) {
        addEllipse(in: LayoutRect(x: Double(rect.origin.x), y: Double(rect.origin.y),
                                  width: Double(rect.size.width), height: Double(rect.size.height)))
    }
}
