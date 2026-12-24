import AtomicGraph
@_spi(Host) import AtomicRender
import Foundation

/// A mesh of colors: a grid of points, each with a color, that is blended between them (`SwiftUI.MeshGradient`).
public struct MeshGradient: _RemoveGlobalActorIsolation, ShapeStyle, View, Equatable, Sendable {
    public typealias Body = Never

    /// A point of the grid with the handles of the curves that go through it, all in unit coordinates of the frame.
    public struct BezierPoint: Equatable, Sendable {
        public var position: SIMD2<Float>
        public var leadingControlPoint: SIMD2<Float>
        public var topControlPoint: SIMD2<Float>
        public var trailingControlPoint: SIMD2<Float>
        public var bottomControlPoint: SIMD2<Float>

        public init(position: SIMD2<Float>, leadingControlPoint: SIMD2<Float>, topControlPoint: SIMD2<Float>,
                    trailingControlPoint: SIMD2<Float>, bottomControlPoint: SIMD2<Float>) {
            self.position = position
            self.leadingControlPoint = leadingControlPoint
            self.topControlPoint = topControlPoint
            self.trailingControlPoint = trailingControlPoint
            self.bottomControlPoint = bottomControlPoint
        }
    }

    /// Where the points are, a row at a time.
    public enum Locations: Equatable, Sendable {
        /// Points the curves go through smoothly.
        case points([SIMD2<Float>])
        case bezierPoints([BezierPoint])
    }

    /// The colors of the points, a row at a time.
    public enum Colors: Equatable, Sendable {
        case colors([Color])
        case resolvedColors([Color.Resolved])
    }

    /// How many points there are in a row.
    public var width: Int
    /// How many rows there are.
    public var height: Int
    public var locations: Locations
    public var colors: Colors
    /// The color outside the mesh.
    public var background: Color
    /// Whether the colors change smoothly across the points, or straight from one to the next.
    public var smoothsColors: Bool
    /// Where the colors are blended.
    public var colorSpace: Gradient.ColorSpace

    public init(width: Int, height: Int, locations: Locations, colors: Colors, background: Color = .clear,
                smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.width = width
        self.height = height
        self.locations = locations
        self.colors = colors
        self.background = background
        self.smoothsColors = smoothsColors
        self.colorSpace = colorSpace
    }

    public init(width: Int, height: Int, points: [SIMD2<Float>], colors: [Color], background: Color = .clear,
                smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .colors(colors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public init(width: Int, height: Int, points: [SIMD2<Float>], resolvedColors: [Color.Resolved],
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .resolvedColors(resolvedColors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public init(width: Int, height: Int, bezierPoints: [BezierPoint], colors: [Color], background: Color = .clear,
                smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints), colors: .colors(colors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public init(width: Int, height: Int, bezierPoints: [BezierPoint], resolvedColors: [Color.Resolved],
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints),
                  colors: .resolvedColors(resolvedColors), background: background, smoothsColors: smoothsColors,
                  colorSpace: colorSpace)
    }

    public var body: Never {
        fatalError("MeshGradient.body cannot be evaluated directly")
    }

    /// The mesh with the colors `environment` gives it.
    func resolved(in environment: EnvironmentValues) -> MeshGradient {
        var mesh = self
        if case .colors(let given) = colors { mesh.colors = .colors(given.map { $0.resolved(in: environment) }) }
        mesh.background = background.resolved(in: environment)
        return mesh
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let values = environment.value
            let mesh = source.value.resolved(in: values)
            let identity = displayIdentity(source.id)
            let scale = values.displayScale
            let drawn = LastValue<LayoutSize, [DisplayListItem]>()
            return LayoutEngineBox(
                measure: { LayoutSize(width: $0.width ?? 10, height: $0.height ?? 10) },
                draw: { frame in
                    // The same wherever it is, so that only its place changes.
                    drawn.value(for: frame.size) {
                        mesh.items(in: LayoutRect(size: frame.size), identity: identity, scale: scale)
                    }.moved(x: frame.minX, y: frame.minY)
                })
        }
    }
}

// MARK: - The surface

extension MeshGradient {
    /// The mesh as curved patches of color, in unit coordinates.
    struct Surface {
        let width: Int, height: Int
        var points: [BezierPoint]
        /// The colors by how much they cover, in the space they are blended in.
        var colors: [SIMD4<Float>]
        /// How the colors change along a row and along a column at each point, when they change smoothly.
        var slopes: (along: [SIMD4<Float>], down: [SIMD4<Float>])?
        let space: Gradient.ColorSpace

        init?(_ mesh: MeshGradient) {
            let count = mesh.width * mesh.height
            guard mesh.width >= 2, mesh.height >= 2 else { return nil }
            (width, height, space) = (mesh.width, mesh.height, mesh.colorSpace)
            switch mesh.locations {
            case .points(let given):
                guard given.count >= count else { return nil }
                points = Self.smooth(given, width: mesh.width, height: mesh.height)
            case .bezierPoints(let given):
                guard given.count >= count else { return nil }
                points = given
            }
            let given: [Color] = switch mesh.colors {
            case .colors(let given): given
            case .resolvedColors(let given): given.map { Color($0) }
            }
            guard given.count >= count else { return nil }
            colors = given.map { $0.components(in: mesh.colorSpace) }
            if mesh.smoothsColors {
                let colors = colors, columns = width, rows = height
                /// Half of the way between the neighbours, but not so steep that the color goes past them, and nothing
                /// at the ends and where it turns back.
                func slope(_ i: Int, _ position: Int, _ last: Int, _ step: Int) -> SIMD4<Float> {
                    guard position > 0, position < last else { return .zero }
                    let before = colors[i] - colors[i - step], after = colors[i + step] - colors[i]
                    var result = (before + after) / 2
                    for part in 0..<4 {
                        let (a, b) = (before[part], after[part])
                        let limit = a * b > 0 ? 3 * min(abs(a), abs(b)) : 0
                        result[part] = min(max(result[part], -limit), limit)
                    }
                    return result
                }
                slopes = ((0..<count).map { slope($0, $0 % columns, columns - 1, 1) },
                          (0..<count).map { slope($0, $0 / columns, rows - 1, columns) })
            }
        }

        /// `points` with handles that make the curves through them smooth: at each one they lie along the middle of
        /// the directions from the one before and to the one after, a third of the way to it.
        static func smooth(_ points: [SIMD2<Float>], width: Int, height: Int) -> [BezierPoint] {
            func length(_ v: SIMD2<Float>) -> Float { (v * v).sum().squareRoot() }
            func unit(_ v: SIMD2<Float>) -> SIMD2<Float> { length(v) > 0 ? v / length(v) : .zero }
            func handles(_ i: Int, _ position: Int, _ last: Int, _ step: Int) -> (SIMD2<Float>, SIMD2<Float>) {
                let point = points[i]
                let before = position > 0 ? point - points[i - step] : nil
                let after = position < last ? points[i + step] - point : nil
                guard let before, let after else {
                    return (point - (before ?? .zero) / 3, point + (after ?? .zero) / 3)
                }
                let direction = unit(unit(before) + unit(after))
                return (point - direction * length(before) / 3, point + direction * length(after) / 3)
            }
            return (0..<(width * height)).map { i in
                let along = handles(i, i % width, width - 1, 1)
                let down = handles(i, i / width, height - 1, width)
                return BezierPoint(position: points[i], leadingControlPoint: along.0, topControlPoint: down.0,
                                   trailingControlPoint: along.1, bottomControlPoint: down.1)
            }
        }

        /// The patch between the point at `column` and `row` and the next ones.
        func patch(_ column: Int, _ row: Int) -> Patch {
            let first = row * width + column
            let corners = [first, first + 1, first + width, first + width + 1]
            var tints = SurfaceTints(corners: corners.map { colors[$0] })
            if let slopes {
                tints.along = corners.map { slopes.along[$0] }
                tints.down = corners.map { slopes.down[$0] }
            }
            return Patch(corners: corners.map { points[$0] }, tints: tints)
        }
    }

    struct SurfaceTints {
        let corners: [SIMD4<Float>]
        var along: [SIMD4<Float>]?
        var down: [SIMD4<Float>]?

        func at(_ u: Float, _ v: Float) -> SIMD4<Float> {
            guard let along, let down else {
                let top = corners[0] + (corners[1] - corners[0]) * u
                let bottom = corners[2] + (corners[3] - corners[2]) * u
                return top + (bottom - top) * v
            }
            func weights(_ t: Float) -> (Float, Float, Float, Float) {
                let end = t * t * (3 - 2 * t)
                return (1 - end, end, t * (1 - t) * (1 - t), -t * t * (1 - t))
            }
            let (x, y) = (weights(u), weights(v))
            let top = corners[0] * x.0 + corners[1] * x.1 + along[0] * x.2 + along[1] * x.3
            let bottom = corners[2] * x.0 + corners[3] * x.1 + along[2] * x.2 + along[3] * x.3
            let topSlope = down[0] * x.0 + down[1] * x.1, bottomSlope = down[2] * x.0 + down[3] * x.1
            return top * y.0 + bottom * y.1 + topSlope * y.2 + bottomSlope * y.3
        }
    }

    /// Four points, the curves between them and what is inside, which follows the curves.
    struct Patch {
        let corners: [BezierPoint]
        let tints: SurfaceTints

        private func curve(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>, _ t: Float) -> SIMD2<Float> {
            let s = 1 - t
            return a * (s * s * s) + b * (3 * s * s * t) + c * (3 * s * t * t) + d * (t * t * t)
        }

        func point(_ u: Float, _ v: Float) -> SIMD2<Float> {
            let (a, b, c, d) = (corners[0], corners[1], corners[2], corners[3])
            let top = curve(a.position, a.trailingControlPoint, b.leadingControlPoint, b.position, u)
            let bottom = curve(c.position, c.trailingControlPoint, d.leadingControlPoint, d.position, u)
            let left = curve(a.position, a.bottomControlPoint, c.topControlPoint, c.position, v)
            let right = curve(b.position, b.bottomControlPoint, d.topControlPoint, d.position, v)
            let flatTop = a.position + (b.position - a.position) * u
            let flatBottom = c.position + (d.position - c.position) * u
            return top * (1 - v) + bottom * v + left * (1 - u) + right * u - (flatTop * (1 - v) + flatBottom * v)
        }
    }

    // MARK: Drawing

    /// The mesh inside `frame`, `scale` pixels to a point.
    func items(in frame: LayoutRect, identity: UInt32, scale: Double = 1) -> [DisplayListItem] {
        guard frame.width > 0, frame.height > 0 else { return [] }
        func item(_ origin: LayoutPoint, _ size: LayoutSize, _ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(frame: origin, size: size, version: DisplayVersion(value: 1), identity: identity,
                            payload: 5, content: content)
        }
        var result: [DisplayListItem] = []
        if background.opacity > 0 {
            result.append(item(frame.origin, frame.size, .fillRect(
                colorRed: background.red, colorGreen: background.green, colorBlue: background.blue,
                colorAlpha: background.opacity)))
        }
        guard let surface = Surface(self) else { return result }
        #if canImport(CoreGraphics)
        if let image = surface.image(size: frame.size, scale: scale) {
            var drawn = item(frame.origin, frame.size, .encodedImage(image))
            drawn.accessibilityLabel = ""
            return result + [drawn]
        }
        #endif
        // A piece at a time, each in the color of its middle.
        let n = 8
        for row in 0..<(height - 1) {
            for column in 0..<(width - 1) {
                let patch = surface.patch(column, row)
                func at(_ i: Int, _ j: Int) -> LayoutPoint {
                    let point = patch.point(Float(i) / Float(n), Float(j) / Float(n))
                    return LayoutPoint(x: frame.minX + Double(point.x) * frame.width,
                                       y: frame.minY + Double(point.y) * frame.height)
                }
                for j in 0..<n {
                    for i in 0..<n {
                        var cell = Path()
                        cell.addLines([at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)])
                        cell.closeSubpath()
                        let bounds = cell.boundingRect
                        let color = Color(components: patch.tints.at((Float(i) + 0.5) / Float(n), (Float(j) + 0.5) / Float(n)),
                                          in: colorSpace)
                        result.append(item(bounds.origin, bounds.size, .path(
                            description: "Mesh cell", colorRed: color.red, colorGreen: color.green, colorBlue: color.blue,
                            colorAlpha: color.opacity, isStroke: false, lineWidth: 1, elements: cell.elements)))
                    }
                }
            }
        }
        return result
    }
}

#if canImport(CoreGraphics)
import CoreGraphics

extension MeshGradient.Surface {
    /// The most pixels a side of the image has; a larger one is stretched, which a smooth picture hides.
    static let largestSide = 1024.0

    /// The mesh as pixels, `scale` to a point.
    func image(size: LayoutSize, scale: Double) -> _ImageData? {
        let wanted = max(size.width, size.height) * max(scale, 1)
        let scale = max(scale, 1) * min(1, Self.largestSide / wanted)
        let columns = max(1, Int((size.width * scale).rounded(.up))), rows = max(1, Int((size.height * scale).rounded(.up)))
        var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
        let pixelSize = SIMD2(Float(columns), Float(rows))
        pixels.withUnsafeMutableBufferPointer { buffer in
            let canvas = Canvas(pixels: buffer, columns: columns, rows: rows)
            for row in 0..<(height - 1) {
                for column in 0..<(width - 1) { fill(patch(column, row), pixelSize, canvas) }
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let image = CGImage(
            width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return _ImageData(RenderBitmap(image), width: size.width, height: size.height)
    }

    private struct Canvas {
        let pixels: UnsafeMutableBufferPointer<UInt8>
        let columns: Int, rows: Int

        /// Fills a triangle whose corners have a color each. Triangles that share a side do not overlap or leave a gap.
        func fill(_ a: Corner, _ b: Corner, _ c: Corner) {
            let (p, q) = (b.point - a.point, c.point - a.point)
            let area = p.x * q.y - p.y * q.x
            guard abs(area) > 1e-9 else { return }
            let (cb, cc) = (b.color - a.color, c.color - a.color)
            let byColumn = (cb * q.y - cc * p.y) / area, byRow = (cc * p.x - cb * q.x) / area
            let top = min(a.point.y, b.point.y, c.point.y), bottom = max(a.point.y, b.point.y, c.point.y)
            let first = max(0, Int((top - 0.5).rounded(.up))), end = min(rows, Int((bottom - 0.5).rounded(.up)))
            guard first < end else { return }
            let sides = [(a.point, b.point), (b.point, c.point), (c.point, a.point)].map { $0.0.y <= $0.1.y ? $0 : ($0.1, $0.0) }
            for row in first..<end {
                let y = Float(row) + 0.5
                var (left, right) = (Float.infinity, -Float.infinity)
                for (from, to) in sides where from.y <= y && y < to.y {
                    let x = from.x + (to.x - from.x) * ((y - from.y) / (to.y - from.y))
                    (left, right) = (min(left, x), max(right, x))
                }
                guard left < right else { continue }
                let start = max(0, Int(max(left - 0.5, -1).rounded(.up)))
                let stop = min(columns, Int(min(right - 0.5, Float(columns)).rounded(.up)))
                guard start < stop else { continue }
                var color = a.color + byColumn * (Float(start) + 0.5 - a.point.x) + byRow * (y - a.point.y)
                var offset = (row * columns + start) * 4
                for _ in start..<stop {
                    let shown = (color * 255).clamped(lowerBound: .zero, upperBound: .init(repeating: 255))
                    let bytes = SIMD4<UInt8>(shown, rounding: .toNearestOrAwayFromZero)
                    (pixels[offset], pixels[offset + 1]) = (bytes.x, bytes.y)
                    (pixels[offset + 2], pixels[offset + 3]) = (bytes.z, bytes.w)
                    color += byColumn
                    offset += 4
                }
            }
        }
    }

    private struct Corner {
        /// In pixels.
        var point: SIMD2<Float>
        /// By how much it covers, in sRGB.
        var color: SIMD4<Float>
    }

    /// Fills a patch cut into pieces small enough to look curved.
    private func fill(_ patch: MeshGradient.Patch, _ size: SIMD2<Float>, _ canvas: Canvas) {
        let n = 20
        var above: [Corner] = []
        for j in 0...n {
            let line = (0...n).map { i -> Corner in
                let (u, v) = (Float(i) / Float(n), Float(j) / Float(n))
                var color = patch.tints.at(u, v)
                if space == .perceptual {
                    let shown = Color(components: color, in: space)
                    color = shown.components(in: .device)
                }
                return Corner(point: patch.point(u, v) * size, color: color)
            }
            if j > 0 {
                for i in 0..<n {
                    canvas.fill(above[i], above[i + 1], line[i + 1])
                    canvas.fill(above[i], line[i + 1], line[i])
                }
            }
            above = line
        }
    }
}
#endif
