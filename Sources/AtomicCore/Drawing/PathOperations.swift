import AtomicGraphics
import Foundation


extension LayoutPoint {
    init(_ point: AtomicGraphics.CGPoint.PlatformValue) { self.init(x: Double(point.x), y: Double(point.y)) }

    var platformPoint: AtomicGraphics.CGPoint.PlatformValue { .init(x: x, y: y) }

    func distance(to other: LayoutPoint) -> Double { hypot(x - other.x, y - other.y) }

    func mixed(with other: LayoutPoint, by amount: Double) -> LayoutPoint {
        LayoutPoint(x: x + (other.x - x) * amount, y: y + (other.y - y) * amount)
    }
}

extension LayoutRect {
    init(_ rect: AtomicGraphics.CGRect.PlatformValue) {
        self.init(x: Double(rect.origin.x), y: Double(rect.origin.y),
                  width: Double(rect.size.width), height: Double(rect.size.height))
    }

    var platformRect: AtomicGraphics.CGRect.PlatformValue {
        .init(x: origin.x, y: origin.y, width: size.width, height: size.height)
    }
}

// MARK: - Building

extension Path {
    /// Creates a path that `callback` fills in.
    public init(_ callback: (inout Path) -> ()) {
        self.init()
        callback(&self)
    }

    /// Creates a rectangle with elliptical corners.
    public init(roundedRect rect: AtomicGraphics.CGRect.PlatformValue, cornerSize: AtomicGraphics.CGSize.PlatformValue,
                style: RoundedCornerStyle = .continuous) {
        self = RoundedRectangle(cornerSize: LayoutSize(width: Double(cornerSize.width), height: Double(cornerSize.height)),
                                style: style).path(in: LayoutRect(rect))
    }

    /// Creates a rectangle with round corners.
    public init(roundedRect rect: AtomicGraphics.CGRect.PlatformValue, cornerRadius: Double,
                style: RoundedCornerStyle = .continuous) {
        self = RoundedRectangle(cornerRadius: Double(cornerRadius), style: style).path(in: LayoutRect(rect))
    }

    /// Creates a rectangle whose corners have a radius each.
    public init(roundedRect rect: AtomicGraphics.CGRect.PlatformValue, cornerRadii: RectangleCornerRadii,
                style: RoundedCornerStyle = .continuous) {
        self = UnevenRoundedRectangle(cornerRadii: cornerRadii, style: style).path(in: LayoutRect(rect))
    }

    private mutating func add(_ other: Path, _ transform: AtomicGraphics.CGAffineTransform.PlatformValue) {
        addPath(transform == .identity ? other : other.applying(transform))
    }

    /// Adds a rectangle.
    public mutating func addRect(_ rect: AtomicGraphics.CGRect.PlatformValue,
                                 transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        add(Path(LayoutRect(rect)), transform)
    }

    /// Adds a rectangle with elliptical corners.
    public mutating func addRoundedRect(in rect: AtomicGraphics.CGRect.PlatformValue,
                                        cornerSize: AtomicGraphics.CGSize.PlatformValue,
                                        style: RoundedCornerStyle = .continuous,
                                        transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        add(Path(roundedRect: rect, cornerSize: cornerSize, style: style), transform)
    }

    /// Adds a rectangle whose corners have a radius each.
    public mutating func addRoundedRect(in rect: AtomicGraphics.CGRect.PlatformValue, cornerRadii: RectangleCornerRadii,
                                        style: RoundedCornerStyle = .continuous,
                                        transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        add(Path(roundedRect: rect, cornerRadii: cornerRadii, style: style), transform)
    }

    /// Adds the ellipse that fits in a rectangle.
    public mutating func addEllipse(in rect: AtomicGraphics.CGRect.PlatformValue,
                                    transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        add(Path(ellipseIn: LayoutRect(rect)), transform)
    }

    /// Adds several rectangles.
    public mutating func addRects(_ rects: [AtomicGraphics.CGRect.PlatformValue],
                                  transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        for rect in rects { addRect(rect, transform: transform) }
    }

    /// Adds the lines that join some points.
    public mutating func addLines(_ lines: [AtomicGraphics.CGPoint.PlatformValue]) {
        guard let first = lines.first else { return }
        move(to: LayoutPoint(first))
        for point in lines.dropFirst() { addLine(to: LayoutPoint(point)) }
    }

    /// Adds another path mapped by a transform.
    public mutating func addPath(_ path: Path, transform: AtomicGraphics.CGAffineTransform.PlatformValue) {
        add(path, transform)
    }

    /// Adds an arc of a circle, from an angle and turning by `delta`.
    public mutating func addRelativeArc(center: AtomicGraphics.CGPoint.PlatformValue, radius: Double,
                                        startAngle: Angle, delta: Angle,
                                        transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        let start = startAngle.radians, turn = delta.radians
        func point(_ angle: Double, _ tangent: Double = 0) -> LayoutPoint {
            LayoutPoint(x: Double(center.x) + radius * (cos(angle) - tangent * sin(angle)),
                        y: Double(center.y) + radius * (sin(angle) + tangent * cos(angle)))
        }
        // Quarters of the circle, and what is left of the last one.
        var arc = Path()
        arc.addLine(to: point(start))
        var angle = start, left = abs(turn)
        while left > 1e-6 {
            let step = min(left, .pi / 2) * (turn < 0 ? -1 : 1)
            let handle = 4.0 / 3 * tan(step / 4)
            arc.addCurve(to: point(angle + step), control1: point(angle, handle), control2: point(angle + step, -handle))
            angle += step
            left -= .pi / 2
        }
        if transform != .identity { arc = arc.applying(transform) }
        let isAlone = currentPoint == nil
        if isAlone, case let .line(to: first)? = arc.elements.first {
            arc = Path([.move(to: first)] + arc.elements.dropFirst())
        }
        addPath(arc)
    }

    /// Adds an arc of a circle between two angles.
    ///
    /// With y growing downwards, a `clockwise` arc is seen turning the other way.
    public mutating func addArc(center: AtomicGraphics.CGPoint.PlatformValue, radius: Double,
                                startAngle: Angle, endAngle: Angle, clockwise: Bool,
                                transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        var turn = endAngle.radians - startAngle.radians
        let circle = 2 * Double.pi
        if clockwise, turn > 0 { turn -= circle * ((turn / circle).rounded(.down) + 1) }
        if !clockwise, turn < 0 { turn += circle * ((-turn / circle).rounded(.down) + 1) }
        let isAlone = isEmpty
        addRelativeArc(center: center, radius: radius, startAngle: startAngle, delta: .radians(turn), transform: transform)
        if isAlone, startAngle.radians == 0, abs(abs(turn) - circle) < 1e-9 { closeSubpath() }
    }

    /// Adds an arc that touches the line to `tangent1End` and the one from there to `tangent2End`.
    public mutating func addArc(tangent1End: AtomicGraphics.CGPoint.PlatformValue,
                                tangent2End: AtomicGraphics.CGPoint.PlatformValue, radius: Double,
                                transform: AtomicGraphics.CGAffineTransform.PlatformValue = .identity) {
        let corner = LayoutPoint(tangent1End), end = LayoutPoint(tangent2End)
        let start = currentPoint.map(LayoutPoint.init) ?? .zero
        let (a, b) = (corner.distance(to: start), corner.distance(to: end))
        let toStart = LayoutPoint(x: (start.x - corner.x) / a, y: (start.y - corner.y) / a)
        let toEnd = LayoutPoint(x: (end.x - corner.x) / b, y: (end.y - corner.y) / b)
        let cross = toStart.x * toEnd.y - toStart.y * toEnd.x
        guard a > 0, b > 0, abs(cross) > 1e-9, radius > 0 else {
            var line = Path()
            line.addLine(to: corner)
            return add(line, transform)
        }
        let half = acos(max(-1, min(1, toStart.x * toEnd.x + toStart.y * toEnd.y))) / 2
        let reach = radius / tan(half), toCenter = radius / sin(half)
        let middle = LayoutPoint(x: toStart.x + toEnd.x, y: toStart.y + toEnd.y)
        let length = hypot(middle.x, middle.y)
        let center = LayoutPoint(x: corner.x + middle.x / length * toCenter, y: corner.y + middle.y / length * toCenter)
        let first = LayoutPoint(x: corner.x + toStart.x * reach, y: corner.y + toStart.y * reach)
        let turn = (.pi - 2 * half) * (cross > 0 ? -1 : 1)
        addRelativeArc(center: center.platformPoint, radius: radius,
                       startAngle: .radians(atan2(first.y - center.y, first.x - center.x)), delta: .radians(turn),
                       transform: transform)
    }
}

// MARK: - Reading

extension Path {
    /// An element of a path.
    public enum Element: Equatable, Sendable {
        case move(to: AtomicGraphics.CGPoint.PlatformValue)
        case line(to: AtomicGraphics.CGPoint.PlatformValue)
        case quadCurve(to: AtomicGraphics.CGPoint.PlatformValue, control: AtomicGraphics.CGPoint.PlatformValue)
        case curve(to: AtomicGraphics.CGPoint.PlatformValue, control1: AtomicGraphics.CGPoint.PlatformValue,
                   control2: AtomicGraphics.CGPoint.PlatformValue)
        case closeSubpath
    }

    /// Calls `body` with each element of the path.
    public func forEach(_ body: (Path.Element) -> Void) {
        for element in elements {
            switch element {
            case let .move(to: p): body(.move(to: p.platformPoint))
            case let .line(to: p): body(.line(to: p.platformPoint))
            case let .quadCurve(to: p, control: c): body(.quadCurve(to: p.platformPoint, control: c.platformPoint))
            case let .curve(to: p, control1: a, control2: b):
                body(.curve(to: p.platformPoint, control1: a.platformPoint, control2: b.platformPoint))
            case .closeSubpath: body(.closeSubpath)
            }
        }
    }

    /// Where the next element would start.
    public var currentPoint: AtomicGraphics.CGPoint.PlatformValue? {
        var start: LayoutPoint?, current: LayoutPoint?
        for element in elements {
            switch element {
            case let .move(to: p): (start, current) = (p, p)
            case let .line(to: p), let .quadCurve(to: p, control: _), let .curve(to: p, control1: _, control2: _):
                if start != nil { current = p }
            case .closeSubpath: current = start
            }
        }
        return current?.platformPoint
    }

    /// Whether a point is inside of the path.
    public func contains(_ p: AtomicGraphics.CGPoint.PlatformValue, eoFill: Bool = false) -> Bool {
        graphicsPath.contains(.init(x: Double(p.x), y: Double(p.y)), evenOdd: eoFill)
    }

    /// The path with every point mapped by a transform.
    public func applying(_ transform: AtomicGraphics.CGAffineTransform.PlatformValue) -> Path {
        transformed(a: Double(transform.a), b: Double(transform.b), c: Double(transform.c), d: Double(transform.d),
                    tx: Double(transform.tx), ty: Double(transform.ty))
    }

    /// The part of the path between two fractions of its length.
    public func trimmedPath(from: Double, to: Double) -> Path {
        let from = max(0, Double(from)), to = min(1, Double(to))
        guard from < to else { return Path() }
        guard from > 0 || to < 1 else { return self }
        var pieces: [Piece] = []
        var start = LayoutPoint.zero, current = LayoutPoint.zero, isFirst = true
        for element in elements {
            let piece: Piece
            switch element {
            case let .move(to: p):
                (start, current, isFirst) = (p, p, true)
                continue
            case let .line(to: p): piece = Piece(from: current, element: element, end: p, startsSubpath: isFirst)
            case let .quadCurve(to: p, control: c):
                // As a cubic curve.
                let cubic = Segment.curve(to: p, control1: current.mixed(with: c, by: 2.0 / 3),
                                          control2: p.mixed(with: c, by: 2.0 / 3))
                piece = Piece(from: current, element: cubic, end: p, startsSubpath: isFirst)
            case let .curve(to: p, control1: _, control2: _):
                piece = Piece(from: current, element: element, end: p, startsSubpath: isFirst)
            case .closeSubpath:
                piece = Piece(from: current, element: .line(to: start), end: start, startsSubpath: isFirst, closes: true)
            }
            pieces.append(piece)
            (current, isFirst) = (piece.end, false)
        }
        let total = pieces.reduce(0) { $0 + $1.length }
        let (low, high) = (from * total, to * total)
        var result = Path(), passed = 0.0, isWhole = false, isOpen = false
        for piece in pieces {
            defer { passed += piece.length }
            if piece.startsSubpath { (isWhole, isOpen) = (passed >= low, false) }
            guard piece.length > 0, passed + piece.length > low, passed < high else { continue }
            let a = max(0, (low - passed) / piece.length), b = min(1, (high - passed) / piece.length)
            let (first, element) = piece.part(from: a, to: b)
            if !isOpen { result.move(to: first) }
            isOpen = true
            result.append(element)
            if piece.closes, isWhole, b == 1 { result.closeSubpath() }
        }
        return result
    }

    /// One stretch of a path, with its length.
    private struct Piece {
        let from: LayoutPoint
        let element: Segment
        let end: LayoutPoint
        let startsSubpath: Bool
        var closes = false
        let length: Double

        init(from: LayoutPoint, element: Segment, end: LayoutPoint, startsSubpath: Bool, closes: Bool = false) {
            self.from = from; self.element = element; self.end = end
            self.startsSubpath = startsSubpath; self.closes = closes
            if case let .curve(to: p, control1: c1, control2: c2) = element {
                length = Self.length(from, c1, c2, p, upTo: 1)
            } else {
                length = from.distance(to: end)
            }
        }

        /// The length of a cubic curve up to a parameter, by Gauss-Legendre in four stretches.
        static func length(_ p0: LayoutPoint, _ p1: LayoutPoint, _ p2: LayoutPoint, _ p3: LayoutPoint, upTo t: Double) -> Double {
            let nodes = [(0.0, 0.5688888888888889), (0.5384693101056831, 0.47862867049936647),
                         (-0.5384693101056831, 0.47862867049936647), (0.906179845938664, 0.23692688505618908),
                         (-0.906179845938664, 0.23692688505618908)]
            let stretch = t / 4
            var sum = 0.0
            for i in 0..<4 {
                for (x, weight) in nodes {
                    let s = (Double(i) + (x + 1) / 2) * stretch, u = 1 - s
                    let dx = 3 * u * u * (p1.x - p0.x) + 6 * u * s * (p2.x - p1.x) + 3 * s * s * (p3.x - p2.x)
                    let dy = 3 * u * u * (p1.y - p0.y) + 6 * u * s * (p2.y - p1.y) + 3 * s * s * (p3.y - p2.y)
                    sum += weight * hypot(dx, dy)
                }
            }
            return sum * stretch / 2
        }

        /// The stretch between two fractions of the length, and where it starts.
        func part(from a: Double, to b: Double) -> (LayoutPoint, Segment) {
            guard a > 0 || b < 1 else { return (from, element) }
            guard case let .curve(to: p, control1: c1, control2: c2) = element else {
                return (from.mixed(with: end, by: a), .line(to: from.mixed(with: end, by: b)))
            }
            func parameter(_ fraction: Double) -> Double {
                guard fraction > 0, fraction < 1 else { return fraction }
                var (low, high) = (0.0, 1.0)
                for _ in 0..<30 {
                    let middle = (low + high) / 2
                    if Self.length(from, c1, c2, p, upTo: middle) < fraction * length { low = middle } else { high = middle }
                }
                return (low + high) / 2
            }
            let (s, t) = (parameter(a), parameter(b))
            /// The blossom of the curve: its control points between `s` and `t` are the values at sss, sst, stt and ttt.
            func blossom(_ x: Double, _ y: Double, _ z: Double) -> LayoutPoint {
                let q0 = from.mixed(with: c1, by: x), q1 = c1.mixed(with: c2, by: x), q2 = c2.mixed(with: p, by: x)
                return q0.mixed(with: q1, by: y).mixed(with: q1.mixed(with: q2, by: y), by: z)
            }
            return (blossom(s, s, s), .curve(to: blossom(t, t, t), control1: blossom(s, s, t), control2: blossom(s, t, t)))
        }
    }
}

extension Path: LosslessStringConvertible {
    /// The numbers and the letters of the elements: `m`ove, `l`ine, `q`uadratic and `c`ubic curves, and `h` to close.
    public var description: String {
        func text(_ points: LayoutPoint...) -> String {
            points.map { String(format: "%g %g ", $0.x, $0.y) }.joined()
        }
        return elements.map { element in
            switch element {
            case let .move(to: p): text(p) + "m"
            case let .line(to: p): text(p) + "l"
            case let .quadCurve(to: p, control: c): text(c, p) + "q"
            case let .curve(to: p, control1: a, control2: b): text(a, b, p) + "c"
            case .closeSubpath: "h"
            }
        }.joined(separator: " ")
    }

    /// Creates a path from its description.
    public init?(_ string: String) {
        self.init()
        var points: [LayoutPoint] = [], x: Double?
        for word in string.split(whereSeparator: \.isWhitespace) {
            if let number = Double(word) {
                if let first = x { points.append(LayoutPoint(x: first, y: number)); x = nil } else { x = number }
                continue
            }
            guard x == nil else { return nil }
            switch (word, points.count) {
            case ("m", 1): move(to: points[0])
            case ("l", 1): addLine(to: points[0])
            case ("q", 2): addQuadCurve(to: points[1], control: points[0])
            case ("c", 3): addCurve(to: points[2], control1: points[0], control2: points[1])
            case ("h", 0): closeSubpath()
            case ("re", 2):
                addRect(LayoutRect(x: points[0].x, y: points[0].y, width: points[1].x, height: points[1].y))
            default: return nil
            }
            points = []
        }
        guard points.isEmpty, x == nil else { return nil }
    }
}

// MARK: - Core Graphics

#if canImport(CoreGraphics)
import CoreGraphics

extension Path {
    /// Creates a path from a Core Graphics one.
    public init(_ path: CoreGraphics.CGPath) {
        self.init()
        var elements: [Segment] = []
        path.applyWithBlock { pointer in
            let points = pointer.pointee.points
            switch pointer.pointee.type {
            case .moveToPoint: elements.append(.move(to: LayoutPoint(points[0])))
            case .addLineToPoint: elements.append(.line(to: LayoutPoint(points[0])))
            case .addQuadCurveToPoint:
                elements.append(.quadCurve(to: LayoutPoint(points[1]), control: LayoutPoint(points[0])))
            case .addCurveToPoint:
                elements.append(.curve(to: LayoutPoint(points[2]), control1: LayoutPoint(points[0]),
                                       control2: LayoutPoint(points[1])))
            case .closeSubpath: elements.append(.closeSubpath)
            @unknown default: break
            }
        }
        self.init(elements)
    }

    /// The path for Core Graphics.
    public var cgPath: CoreGraphics.CGPath {
        let path = CGMutablePath()
        for element in elements {
            // A line needs a point to start from.
            if path.isEmpty {
                switch element {
                case .move: break
                case let .line(to: p), let .quadCurve(to: p, control: _), let .curve(to: p, control1: _, control2: _):
                    path.move(to: p.platformPoint)
                    continue
                case .closeSubpath: continue
                }
            }
            switch element {
            case let .move(to: p): path.move(to: p.platformPoint)
            case let .line(to: p): path.addLine(to: p.platformPoint)
            case let .quadCurve(to: p, control: c): path.addQuadCurve(to: p.platformPoint, control: c.platformPoint)
            case let .curve(to: p, control1: a, control2: b):
                path.addCurve(to: p.platformPoint, control1: a.platformPoint, control2: b.platformPoint)
            case .closeSubpath: path.closeSubpath()
            }
        }
        return path
    }

    /// The outline of the path drawn with a line.
    public func strokedPath(_ style: StrokeStyle) -> Path {
        var path = cgPath
        if !style.dash.isEmpty {
            path = path.copy(dashingWithPhase: style.dashPhase, lengths: style.dash.map { CoreGraphics.CGFloat($0) })
        }
        return Path(path.copy(strokingWithWidth: style.lineWidth, lineCap: style.lineCap, lineJoin: style.lineJoin,
                              miterLimit: style.miterLimit))
    }

    /// The path without parts over each other.
    public func normalized(eoFill: Bool = true) -> Path { Path(cgPath.normalized(using: eoFill ? .evenOdd : .winding)) }

    /// What is inside of both paths.
    public func intersection(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.intersection(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    /// What is inside of either path.
    public func union(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.union(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    /// What is inside of this path and outside of the other one.
    public func subtracting(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.subtracting(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    /// What is inside of one path only.
    public func symmetricDifference(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.symmetricDifference(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    /// The parts of the line of this path that are inside of the other one.
    public func lineIntersection(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.lineIntersection(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    /// The parts of the line of this path that are outside of the other one.
    public func lineSubtraction(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.lineSubtracting(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }
}
#endif
