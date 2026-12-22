import AtomicGraph
import Foundation

/// The appearance of a material when its window or container is active or inactive (`SwiftUI.MaterialActiveAppearance`).
public struct MaterialActiveAppearance: Equatable, Hashable, Sendable {
    public enum Mode: Hashable, Sendable {
        case automatic
        case active
        case inactive
        case matchWindow
    }

    public let mode: Mode

    public init(mode: Mode) {
        self.mode = mode
    }

    public static let automatic = MaterialActiveAppearance(mode: .automatic)
    public static let active = MaterialActiveAppearance(mode: .active)
    public static let inactive = MaterialActiveAppearance(mode: .inactive)
    /// Active when the window is.
    public static let matchWindow = MaterialActiveAppearance(mode: .matchWindow)
}

/// A transition that moves a view from or toward a specific edge (`SwiftUI.MoveTransition`).
public struct MoveTransition: Equatable, Sendable {
    public var edge: Edge

    public init(edge: Edge) {
        self.edge = edge
    }
}

/// A 2D mesh gradient defined by grid points and colors (`SwiftUI.MeshGradient`).
public struct MeshGradient: ShapeStyle, View, Equatable, Sendable {
    public typealias Body = Never

    public var width: Int
    public var height: Int
    /// The points of the grid, a row at a time, in unit coordinates of the frame.
    public var points: [SIMD2<Float>]
    public var colors: [Color]
    /// The color outside the mesh.
    public var background: Color
    public var smoothsColors: Bool

    public init(
        width: Int,
        height: Int,
        points: [SIMD2<Float>],
        colors: [Color],
        background: Color = Color(red: 0, green: 0, blue: 0, opacity: 0),
        smoothsColors: Bool = true
    ) {
        self.width = width
        self.height = height
        self.points = points
        self.colors = colors
        self.background = background
        self.smoothsColors = smoothsColors
    }

    public var body: Never {
        fatalError("MeshGradient.body cannot be evaluated directly")
    }

    /// How many cells each side of a patch is cut into.
    static let cellsPerPatch = 8

    /// The mesh as small quadrilaterals inside `frame`, each in the color of the mesh at its middle.
    ///
    /// Colors and corners are blended linearly inside each patch; smoothed colors are not curved yet.
    func items(in frame: LayoutRect, identity: UInt32) -> [DisplayListItem] {
        guard width >= 2, height >= 2, points.count >= width * height, colors.count >= width * height else { return [] }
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
        func point(_ x: Int, _ y: Int) -> (Double, Double) {
            let p = points[y * width + x]
            return (frame.origin.x + Double(p.x) * frame.width, frame.origin.y + Double(p.y) * frame.height)
        }
        let n = Self.cellsPerPatch
        for row in 0..<(height - 1) {
            for column in 0..<(width - 1) {
                let corners = [point(column, row), point(column + 1, row), point(column, row + 1), point(column + 1, row + 1)]
                let tints = [colors[row * width + column], colors[row * width + column + 1],
                             colors[(row + 1) * width + column], colors[(row + 1) * width + column + 1]]
                func at(_ u: Double, _ v: Double) -> LayoutPoint {
                    let top = (corners[0].0 + (corners[1].0 - corners[0].0) * u, corners[0].1 + (corners[1].1 - corners[0].1) * u)
                    let bottom = (corners[2].0 + (corners[3].0 - corners[2].0) * u, corners[2].1 + (corners[3].1 - corners[2].1) * u)
                    return LayoutPoint(x: top.0 + (bottom.0 - top.0) * v, y: top.1 + (bottom.1 - top.1) * v)
                }
                func tint(_ u: Double, _ v: Double) -> (Double, Double, Double, Double) {
                    func mix(_ k: KeyPath<Color, Double>) -> Double {
                        let top = tints[0][keyPath: k] + (tints[1][keyPath: k] - tints[0][keyPath: k]) * u
                        let bottom = tints[2][keyPath: k] + (tints[3][keyPath: k] - tints[2][keyPath: k]) * u
                        return top + (bottom - top) * v
                    }
                    return (mix(\.red), mix(\.green), mix(\.blue), mix(\.opacity))
                }
                for j in 0..<n {
                    for i in 0..<n {
                        let (u0, u1) = (Double(i) / Double(n), Double(i + 1) / Double(n))
                        let (v0, v1) = (Double(j) / Double(n), Double(j + 1) / Double(n))
                        var cell = Path()
                        cell.move(to: at(u0, v0))
                        cell.addLine(to: at(u1, v0))
                        cell.addLine(to: at(u1, v1))
                        cell.addLine(to: at(u0, v1))
                        cell.closeSubpath()
                        let bounds = cell.boundingRect
                        let c = tint((u0 + u1) / 2, (v0 + v1) / 2)
                        result.append(item(bounds.origin, bounds.size, .path(
                            description: "Mesh cell", colorRed: c.0, colorGreen: c.1, colorBlue: c.2, colorAlpha: c.3,
                            isStroke: false, lineWidth: 1, elements: cell.elements)))
                    }
                }
            }
        }
        return result
    }

    /// The mesh with the colors `environment` gives it.
    func resolved(in environment: EnvironmentValues) -> MeshGradient {
        var mesh = self
        mesh.colors = colors.map { $0.resolved(in: environment) }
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
            let mesh = source.value.resolved(in: environment.value)
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { LayoutSize(width: $0.width ?? 10, height: $0.height ?? 10) },
                draw: { frame in mesh.items(in: frame, identity: identity) })
        }
    }
}

extension EnvironmentValues {
    private struct MaterialActiveAppearanceKey: EnvironmentKey {
        static let defaultValue: MaterialActiveAppearance = .automatic
    }

    /// The material active appearance in the environment.
    public var materialActiveAppearance: MaterialActiveAppearance {
        get { self[MaterialActiveAppearanceKey.self] }
        set { self[MaterialActiveAppearanceKey.self] = newValue }
    }
}

extension View {
    /// Configures the active appearance of background materials for this view hierarchy.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some View {
        environment(\.materialActiveAppearance, appearance)
    }
}
