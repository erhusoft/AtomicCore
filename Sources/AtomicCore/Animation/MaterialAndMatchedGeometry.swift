import Foundation
import AtomicGraph

/// A background material effect with varying blur and translucency levels (`SwiftUI.Material`).
public struct Material: ShapeStyle, Equatable, Sendable {
    public enum Thickness: Hashable, Sendable {
        case ultraThin
        case thin
        case regular
        case thick
        case ultraThick
    }

    public let thickness: Thickness

    private let isBar: Bool
    /// Whether it looks active, when it does not follow the environment.
    private var activeAppearance: MaterialActiveAppearance?

    public init(thickness: Thickness) {
        self.init(thickness: thickness, isBar: false)
    }

    private init(thickness: Thickness, isBar: Bool) {
        self.thickness = thickness
        self.isBar = isBar
    }

    public static let ultraThinMaterial = Material(thickness: .ultraThin)
    public static let thinMaterial = Material(thickness: .thin)
    public static let regularMaterial = Material(thickness: .regular)
    public static let thickMaterial = Material(thickness: .thick)
    public static let ultraThickMaterial = Material(thickness: .ultraThick)

    public static let bar = Material(thickness: .regular, isBar: true)

    public static let ultraThin = Material(thickness: .ultraThin)
    public static let thin = Material(thickness: .thin)
    public static let regular = Material(thickness: .regular)
    public static let thick = Material(thickness: .thick)
    public static let ultraThick = Material(thickness: .ultraThick)

    /// The same material, active or not whatever the environment says (`SwiftUI.Material.materialActiveAppearance(_:)`).
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> Material {
        var material = self
        material.activeAppearance = appearance
        return material
    }

    /// The translucent color the material is drawn with; what is behind it is not blurred.
    func color(in environment: EnvironmentValues) -> Color {
        let isDark = environment.colorScheme == .dark
        // The bar of a window covers what is behind it.
        if isBar { return Color(white: isDark ? 30 / 255.0 : 1) }
        // Over a window, each gives the gray the system's material gives there.
        var (opacity, light, dark): (Double, Double, Double) = switch thickness {
        case .ultraThin: (0.35, 244, 37)
        case .thin: (0.5, 246, 40)
        case .regular: (0.7, 245, 46)
        case .thick: (0.82, 235, 44)
        case .ultraThick: (0.92, 232, 42)
        }
        // An inactive material shows less of what is behind it.
        if (activeAppearance ?? environment.materialActiveAppearance) == .inactive { opacity = min(1, opacity + 0.15) }
        return Color(white: (isDark ? dark : light) / 255, opacity: opacity)
    }
}

extension ShapeStyle where Self == Material {
    public static var ultraThinMaterial: Material { .ultraThinMaterial }
    public static var thinMaterial: Material { .thinMaterial }
    public static var regularMaterial: Material { .regularMaterial }
    public static var thickMaterial: Material { .thickMaterial }
    public static var ultraThickMaterial: Material { .ultraThickMaterial }
    public static var bar: Material { .bar }
}

/// The properties used to configure matched geometry effects across views (`SwiftUI.MatchedGeometryProperties`).
public struct MatchedGeometryProperties: OptionSet, Sendable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    public static let position = MatchedGeometryProperties(rawValue: 1 << 0)
    public static let size = MatchedGeometryProperties(rawValue: 1 << 1)
    public static let frame: MatchedGeometryProperties = [.position, .size]
}

/// The criteria used to determine when an animation completes (`SwiftUI.AnimationCompletionCriteria`).
public struct AnimationCompletionCriteria: Equatable, Hashable, Sendable {
    private enum Kind: Equatable, Hashable, Sendable {
        case logicallyComplete
        case removed
    }

    private let kind: Kind

    public static let logicallyComplete = AnimationCompletionCriteria(kind: .logicallyComplete)
    public static let removed = AnimationCompletionCriteria(kind: .removed)
}

/// The state of an ongoing animation (`SwiftUI.AnimationState`).
public struct AnimationState<Value: VectorArithmetic>: @unchecked Sendable {
    public var value: Value
    public var velocity: Value
    /// The values kept under `AnimationStateKey`s.
    var stored: [ObjectIdentifier: Any] = [:]

    public init() {
        self.init(value: .zero)
    }

    public init(value: Value, velocity: Value = .zero) {
        self.value = value
        self.velocity = velocity
    }
}

nonisolated extension View {
    /// Synchronizes the geometry of this view with another view sharing the same identifier.
    public func matchedGeometryEffect<ID: Hashable>(
        id: ID,
        in namespace: Namespace.ID,
        properties: MatchedGeometryProperties = .frame,
        anchor: UnitPoint = .center,
        isSource: Bool = true
    ) -> some View {
        modifier(_MatchedGeometryModifier(scope: MatchedGeometryScope(
            key: MatchedGeometryKey(namespace: namespace, id: AnyHashable(id)),
            properties: properties, anchor: anchor, isSource: isSource)))
    }
}

// MARK: - The material behind a view

private struct BackgroundMaterialKey: EnvironmentKey { static var defaultValue: Material? { nil } }

extension EnvironmentValues {
    /// The material the view is over, if there is one (`SwiftUI.EnvironmentValues.backgroundMaterial`).
    public var backgroundMaterial: Material? {
        get { self[BackgroundMaterialKey.self] }
        set { self[BackgroundMaterialKey.self] = newValue }
    }
}

/// Tells the views over a material which one it is. For other styles it does nothing at all.
struct _BackgroundMaterialModifier<Style: ShapeStyle>: _RemoveGlobalActorIsolation, ViewModifier {
    let style: Style

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        guard Style.self == Material.self else { return body(_Graph(), inputs) }
        let parent = inputs.base.environment, value = modifier.value
        var inputs = inputs
        inputs.base = GraphInputs(time: inputs.base.time, environment: inputs.owner.apply {
            Attribute(ChildEnvironment(parent: parent) { $0.backgroundMaterial = value.value.style as? Material })
        }, transaction: inputs.base.transaction, host: inputs.base.host)
        return body(_Graph(), inputs)
    }
}

/// A namespace identifier for matched geometry animations (`SwiftUI.Namespace`).
@propertyWrapper
public struct Namespace: DynamicProperty {
    public struct ID: Hashable, Sendable {
        private let uuid = UUID()
    }

    @State private var identity = ID()

    public init() {}

    public var wrappedValue: ID { identity }
}

struct MatchedGeometryKey: Hashable {
    let namespace: Namespace.ID
    let id: AnyHashable
}

struct MatchedGeometryScope {
    let key: MatchedGeometryKey
    let properties: MatchedGeometryProperties
    let anchor: UnitPoint
    let isSource: Bool

    /// The transform to draw a view from its unchanged layout frame into the shared geometry.
    func transform(from view: LayoutRect, to source: LayoutRect, sourceAnchor: UnitPoint) -> _ViewTransform {
        var result = _ViewTransform()
        result.anchorX = anchor.x
        result.anchorY = anchor.y
        if properties.contains(.size) {
            if view.width > 0 { result.scaleX = source.width / view.width }
            if view.height > 0 { result.scaleY = source.height / view.height }
        }
        if properties.contains(.position) {
            result.tx = source.origin.x + source.width * sourceAnchor.x - view.origin.x - view.width * anchor.x
            result.ty = source.origin.y + source.height * sourceAnchor.y - view.origin.y - view.height * anchor.y
        }
        return result
    }
}

private struct _MatchedGeometryModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let scope: MatchedGeometryScope

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let scope = value.value.scope
            let marked = child.surrounded(identity: displayIdentity(value.id)) { (.beginTransform(_ViewTransform()), $0) }
            return marked.redrawing { frame in
                var items = marked.items(in: frame)
                items[0].matchedGeometry = scope
                return items
            }
        }
        return outputs
    }
}

extension Array where Element == DisplayListItem {
    func resolvingMatchedGeometry() -> [DisplayListItem] {
        var sources: [MatchedGeometryKey: (LayoutRect, UnitPoint)] = [:]
        for item in self {
            guard let scope = item.matchedGeometry, scope.isSource, sources[scope.key] == nil else { continue }
            sources[scope.key] = (LayoutRect(origin: item.frame, size: item.size), scope.anchor)
        }
        if sources.isEmpty { return self }
        return map { item in
            guard let scope = item.matchedGeometry, !scope.isSource, let (source, anchor) = sources[scope.key] else {
                return item
            }
            var matched = item
            matched.content = .beginTransform(scope.transform(
                from: LayoutRect(origin: item.frame, size: item.size), to: source, sourceAnchor: anchor))
            return matched
        }
    }
}
