// What the systems of Apple give and the others do not. Nothing here is compiled where there is Core Graphics.
#if !canImport(CoreGraphics)
import AtomicGraphics
import Foundation

let M_E = 2.718281828459045

// MARK: - Rectangles

extension AtomicGraphics.CGRect {
    /// The rectangle that is nowhere, which is what two that do not touch have in common.
    public static let null = AtomicGraphics.CGRect(x: .infinity, y: .infinity, width: 0, height: 0)

    public var isNull: Bool { origin.x == .infinity || origin.y == .infinity }

    public var isEmpty: Bool { isNull || size.width == 0 || size.height == 0 }

    /// The same rectangle, without a negative size.
    public var standardized: AtomicGraphics.CGRect {
        AtomicGraphics.CGRect(x: min(origin.x, origin.x + size.width), y: min(origin.y, origin.y + size.height),
                              width: abs(size.width), height: abs(size.height))
    }

    public func offsetBy(dx: Double, dy: Double) -> AtomicGraphics.CGRect {
        isNull ? self : AtomicGraphics.CGRect(x: origin.x + dx, y: origin.y + dy, width: size.width, height: size.height)
    }

    /// The smallest rectangle with both inside.
    public func union(_ other: AtomicGraphics.CGRect) -> AtomicGraphics.CGRect {
        if isNull { return other }
        if other.isNull { return self }
        let (a, b) = (standardized, other.standardized)
        let (x, y) = (min(a.minX, b.minX), min(a.minY, b.minY))
        return AtomicGraphics.CGRect(x: x, y: y, width: max(a.maxX, b.maxX) - x, height: max(a.maxY, b.maxY) - y)
    }

    /// What is inside of both, or ``null`` if they do not touch.
    public func intersection(_ other: AtomicGraphics.CGRect) -> AtomicGraphics.CGRect {
        if isNull || other.isNull { return .null }
        let (a, b) = (standardized, other.standardized)
        let (x, y) = (max(a.minX, b.minX), max(a.minY, b.minY))
        let (width, height) = (min(a.maxX, b.maxX) - x, min(a.maxY, b.maxY) - y)
        return width < 0 || height < 0 ? .null : AtomicGraphics.CGRect(x: x, y: y, width: width, height: height)
    }

    public func intersects(_ other: AtomicGraphics.CGRect) -> Bool { !intersection(other).isEmpty }

    public func contains(_ other: AtomicGraphics.CGRect) -> Bool { !other.isNull && union(other) == standardized }
}

// MARK: - Colors

extension Color.Resolved {
    init(_ color: Color) {
        let color = color.inSRGB
        self.init(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.opacity))
    }
}

// MARK: - Outlines

extension Path {
    /// The outline of the path drawn with a line.
    ///
    /// It is made of a piece for each part of the line and for each corner. All of them turn the same way, so together
    /// they fill the line when the parts over each other count once, which is how a path is filled unless told otherwise.
    public func strokedPath(_ style: StrokeStyle) -> Path {
        let half = style.lineWidth / 2
        guard half > 0 else { return Path() }
        var result = Path()

        func add(_ points: [LayoutPoint]) {
            var area = 0.0
            for (index, p) in points.enumerated() {
                let q = points[(index + 1) % points.count]
                area += p.x * q.y - q.x * p.y
            }
            guard abs(area) > 1e-12 else { return }
            result.addLines(area > 0 ? points : points.reversed())
            result.closeSubpath()
        }
        func addDisc(_ centre: LayoutPoint) {
            let count = max(12, Int((half * 4).squareRoot() * 6))
            add((0..<count).map {
                let angle = 2 * Double.pi * Double($0) / Double(count)
                return LayoutPoint(x: centre.x + half * cos(angle), y: centre.y + half * sin(angle))
            })
        }
        /// The way from `a` to `b`, with a length of one.
        func way(_ a: LayoutPoint, _ b: LayoutPoint) -> LayoutPoint {
            let length = a.distance(to: b)
            return LayoutPoint(x: (b.x - a.x) / length, y: (b.y - a.y) / length)
        }
        func addJoin(_ before: LayoutPoint, _ corner: LayoutPoint, _ after: LayoutPoint) {
            if style.graphicsLineJoin == .round { return addDisc(corner) }
            let (u, v) = (way(before, corner), way(corner, after))
            let turn = u.x * v.y - u.y * v.x
            guard abs(turn) > 1e-9 else { return }
            // The gap is at the outside of the turn.
            let side = turn > 0 ? half : -half
            let p = LayoutPoint(x: corner.x + u.y * side, y: corner.y - u.x * side)
            let q = LayoutPoint(x: corner.x + v.y * side, y: corner.y - v.x * side)
            // How long the point of the corner is, next to the width of the line.
            let cosine = ((1 + u.x * v.x + u.y * v.y) / 2).squareRoot()
            if style.graphicsLineJoin == .miter, cosine > 1e-9, 1 / cosine <= style.miterLimit {
                let middle = LayoutPoint(x: (p.x + q.x) / 2 - corner.x, y: (p.y + q.y) / 2 - corner.y)
                let scale = 1 / (cosine * cosine)
                add([corner, p, LayoutPoint(x: corner.x + middle.x * scale, y: corner.y + middle.y * scale), q])
            } else {
                add([corner, p, q])
            }
        }

        for line in dashed(flattened(), style) {
            let points = line.points
            guard points.count > 1 else {
                if let point = points.first, style.graphicsLineCap == .round { addDisc(point) }
                continue
            }
            let last = points.count - 1
            for index in 0..<last {
                var (a, b) = (points[index], points[index + 1])
                let u = way(a, b)
                if style.graphicsLineCap == .square, !line.isClosed {
                    if index == 0 { a = LayoutPoint(x: a.x - u.x * half, y: a.y - u.y * half) }
                    if index == last - 1 { b = LayoutPoint(x: b.x + u.x * half, y: b.y + u.y * half) }
                }
                let (dx, dy) = (-u.y * half, u.x * half)
                add([LayoutPoint(x: a.x + dx, y: a.y + dy), LayoutPoint(x: b.x + dx, y: b.y + dy),
                     LayoutPoint(x: b.x - dx, y: b.y - dy), LayoutPoint(x: a.x - dx, y: a.y - dy)])
                if index > 0 { addJoin(points[index - 1], points[index], points[index + 1]) }
            }
            if line.isClosed {
                addJoin(points[last - 1], points[0], points[1])
            } else if style.graphicsLineCap == .round {
                addDisc(points[0])
                addDisc(points[last])
            }
        }
        return result
    }

    /// The path as straight lines. The first point of a closed one is also its last.
    private func flattened() -> [(points: [LayoutPoint], isClosed: Bool)] {
        var lines: [(points: [LayoutPoint], isClosed: Bool)] = []
        var points: [LayoutPoint] = []

        func add(_ point: LayoutPoint) {
            if let last = points.last, last.distance(to: point) < 1e-9 { return }
            points.append(point)
        }
        func finish(isClosed: Bool = false) {
            if !points.isEmpty { lines.append((points, isClosed && points.count > 2)) }
            points = []
        }
        func addCurve(_ a: LayoutPoint, _ b: LayoutPoint, _ c: LayoutPoint, _ d: LayoutPoint) {
            let length = a.distance(to: b) + b.distance(to: c) + c.distance(to: d)
            let count = min(200, max(8, Int(length.squareRoot() * 2)))
            for step in 1...count {
                let t = Double(step) / Double(count)
                let (ab, bc, cd) = (a.mixed(with: b, by: t), b.mixed(with: c, by: t), c.mixed(with: d, by: t))
                add(ab.mixed(with: bc, by: t).mixed(with: bc.mixed(with: cd, by: t), by: t))
            }
        }
        for element in elements {
            switch element {
            case let .move(to: p):
                finish()
                add(p)
            case let .line(to: p): add(p)
            case let .quadCurve(to: p, control: c):
                let start = points.last ?? c
                addCurve(start, start.mixed(with: c, by: 2.0 / 3), p.mixed(with: c, by: 2.0 / 3), p)
            case let .curve(to: p, control1: a, control2: b): addCurve(points.last ?? a, a, b, p)
            case .closeSubpath:
                guard let first = points.first else { continue }
                add(first)
                finish(isClosed: true)
                add(first)
            }
        }
        // What is left after closing is only the place where another part would begin.
        if points.count == 1, lines.last?.isClosed == true { points = [] }
        finish()
        return lines
    }

    /// The parts of `lines` that the dashes of `style` draw.
    private func dashed(_ lines: [(points: [LayoutPoint], isClosed: Bool)],
                        _ style: StrokeStyle) -> [(points: [LayoutPoint], isClosed: Bool)] {
        let total = style.dash.reduce(0, +)
        guard total > 0, style.dash.allSatisfy({ $0 >= 0 }) else { return lines }
        let lengths = style.dash.count % 2 == 0 ? style.dash : style.dash + style.dash
        let period = lengths.reduce(0, +)
        var result: [(points: [LayoutPoint], isClosed: Bool)] = []
        for line in lines where line.points.count > 1 {
            var index = 0
            var left = style.dashPhase.truncatingRemainder(dividingBy: period)
            if left < 0 { left += period }
            while left >= lengths[index] {
                left -= lengths[index]
                index = (index + 1) % lengths.count
            }
            left = lengths[index] - left
            var dash = index % 2 == 0 ? [line.points[0]] : []
            for (a, b) in zip(line.points, line.points.dropFirst()) {
                let length = a.distance(to: b)
                var done = 0.0
                while length - done > left {
                    done += left
                    let p = a.mixed(with: b, by: done / length)
                    if index % 2 == 0 {
                        result.append((dash + [p], false))
                        dash = []
                    } else {
                        dash = [p]
                    }
                    index = (index + 1) % lengths.count
                    left = lengths[index]
                }
                left -= length - done
                if index % 2 == 0 { dash.append(b) }
            }
            if dash.count > 1 { result.append((dash, false)) }
        }
        return result
    }
}

// MARK: - Dates

/// Writes amounts of time, as `Date.ComponentsFormatStyle` does where it can format.
enum AmountsOfTime {
    static func text(_ amounts: [(field: Calendar.Component, value: Int)], locale: Locale) -> String {
        let shown = amounts.filter { $0.value != 0 }
        return (shown.isEmpty ? Array(amounts.suffix(1)) : shown).map { text($0.value, $0.field, locale) }
            .joined(separator: ", ")
    }

    private static func text(_ value: Int, _ field: Calendar.Component, _ locale: Locale) -> String {
        func units(_ unit: Duration.UnitsFormatStyle.Unit, _ seconds: Int) -> String {
            Duration.seconds(value * seconds).formatted(
                Duration.UnitsFormatStyle(allowedUnits: [unit], width: .wide).locale(locale))
        }
        let isSpanish = locale.language.languageCode?.identifier == "es"
        switch field {
        // The system has no names here for these two.
        case .year: return "\(value) " + (isSpanish ? (value == 1 ? "año" : "años") : (value == 1 ? "year" : "years"))
        case .month: return "\(value) " + (isSpanish ? (value == 1 ? "mes" : "meses") : (value == 1 ? "month" : "months"))
        case .weekOfMonth: return units(.weeks, 7 * 86400)
        case .day: return units(.days, 86400)
        case .hour: return units(.hours, 3600)
        case .minute: return units(.minutes, 60)
        default: return units(.seconds, 1)
        }
    }
}

// MARK: - Texts

/// A text that knows where it is translated. Foundation only has it on the systems of Apple.
public struct LocalizedStringResource: ExpressibleByStringInterpolation {
    public let key: LocalizedStringKey
    public let table: String?
    public let bundle: Bundle?

    public init(_ key: LocalizedStringKey, table: String? = nil, bundle: Bundle? = nil) {
        self.key = key
        self.table = table
        self.bundle = bundle
    }
    public init(stringLiteral value: String) { self.init(LocalizedStringKey(stringLiteral: value)) }
    public init(stringInterpolation: LocalizedStringKey.StringInterpolation) {
        self.init(LocalizedStringKey(stringInterpolation: stringInterpolation))
    }
}

extension Text {
    @_disfavoredOverload
    public init(_ resource: LocalizedStringResource) {
        self.init(resource.key, tableName: resource.table, bundle: resource.bundle)
    }
    public func accessibilityLabel(_ label: LocalizedStringResource) -> Text { accessibilityLabel(Text(label)) }
}

extension LocalizedStringKey.StringInterpolation {
    public mutating func appendInterpolation(_ resource: LocalizedStringResource) { appendInterpolation(Text(resource)) }
}

// MARK: - Lines of shapes

extension Shape {
    /// The outline of this shape drawn with a line.
    nonisolated public func stroke(style: StrokeStyle) -> some Shape { _StrokedShape(shape: self, style: style) }

    /// The outline of this shape drawn with a line of a width.
    nonisolated public func stroke(lineWidth: CGFloat = 1) -> some Shape {
        _StrokedShape(shape: self, style: StrokeStyle(lineWidth: Double(lineWidth)))
    }
}

// MARK: - _StrokedShape

/// The outline of a shape drawn with a line.
public struct _StrokedShape<S: Shape>: Shape {
    public var shape: S
    public var style: StrokeStyle

    public init(shape: S, style: StrokeStyle) {
        self.shape = shape
        self.style = style
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect).strokedPath(style)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S.AnimatableData, StrokeStyle.AnimatableData> {
        get { AnimatablePair(first: shape.animatableData, second: style.animatableData) }
        set { (shape.animatableData, style.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _StrokedShape: Sendable where S: Sendable {}
extension _StrokedShape: Equatable where S: Equatable {}

#endif
