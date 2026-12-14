import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

/// A background material effect with varying blur and translucency levels (`SwiftUI.Material`).
public struct Material: ShapeStyle, Sendable {
    public enum Thickness: Hashable, Sendable {
        case ultraThin
        case thin
        case regular
        case thick
        case ultraThick
    }

    public let thickness: Thickness

    public init(thickness: Thickness) {
        self.thickness = thickness
    }

    public static let ultraThinMaterial = Material(thickness: .ultraThin)
    public static let thinMaterial = Material(thickness: .thin)
    public static let regularMaterial = Material(thickness: .regular)
    public static let thickMaterial = Material(thickness: .thick)
    public static let ultraThickMaterial = Material(thickness: .ultraThick)

    public static let bar = Material(thickness: .regular)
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
public struct AnimationCompletionCriteria: Sendable {
    private enum Kind: Sendable {
        case logisticallyComplete
        case removed
    }

    private let kind: Kind

    public static let logisticallyComplete = AnimationCompletionCriteria(kind: .logisticallyComplete)
    public static let removed = AnimationCompletionCriteria(kind: .removed)
}

/// The state of an ongoing animation (`SwiftUI.AnimationState`).
public struct AnimationState<Value: VectorArithmetic>: @unchecked Sendable {
    public var value: Value
    public var velocity: Value

    public init(value: Value, velocity: Value = .zero) {
        self.value = value
        self.velocity = velocity
    }
}

/// A result builder for composing keyframe sequences (`SwiftUI.KeyframesBuilder`).
@resultBuilder
public struct KeyframesBuilder<Value> {
    public static func buildBlock() -> [Any] {
        []
    }

    public static func buildBlock<K>(_ components: K...) -> [K] {
        components
    }

    public static func buildBlock<K>(_ component: K) -> K {
        component
    }

    public static func buildOptional<K>(_ component: [K]?) -> [K] {
        component ?? []
    }

    public static func buildEither<K>(first component: [K]) -> [K] {
        component
    }

    public static func buildEither<K>(second component: [K]) -> [K] {
        component
    }
}

extension View {
    /// Synchronizes the geometry of this view with another view sharing the same identifier.
    public func matchedGeometryEffect<ID: Hashable>(
        id: ID,
        in namespace: Namespace.ID,
        properties: MatchedGeometryProperties = .frame,
        anchor: UnitPoint = .center,
        isSource: Bool = true
    ) -> some View {
        modifier(_MatchedGeometryModifier(id: id, properties: properties, anchor: anchor, isSource: isSource))
    }
}

/// A namespace identifier for matched geometry animations (`SwiftUI.Namespace`).
@propertyWrapper
public struct Namespace: DynamicProperty {
    public struct ID: Hashable, Sendable {
        private let uuid = UUID()
    }

    public init() {}

    public var wrappedValue: ID {
        ID()
    }
}

private struct _MatchedGeometryModifier<ID: Hashable>: ViewModifier {
    let id: ID
    let properties: MatchedGeometryProperties
    let anchor: UnitPoint
    let isSource: Bool

    func body(content: Content) -> some View {
        content
    }
}
