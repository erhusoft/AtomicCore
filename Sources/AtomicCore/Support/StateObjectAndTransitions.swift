import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

// MARK: - StateObject

/// A property wrapper type that instantiates an observable model object (`SwiftUI.StateObject`).
@propertyWrapper
public struct StateObject<ObjectType: AnyObject>: DynamicProperty {
    private final class Storage: @unchecked Sendable {
        var value: ObjectType?
        let thunk: () -> ObjectType

        init(thunk: @escaping () -> ObjectType) {
            self.thunk = thunk
        }

        func get() -> ObjectType {
            if let value {
                return value
            }
            let initial = thunk()
            self.value = initial
            return initial
        }
    }

    private let storage: Storage

    public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) {
        self.storage = Storage(thunk: thunk)
    }

    public var wrappedValue: ObjectType {
        storage.get()
    }

    public var projectedValue: Binding<ObjectType> {
        let object = wrappedValue
        return Binding(
            get: { object },
            set: { _ in }
        )
    }
}

// MARK: - SlideTransition

/// An asymmetric transition that slides views in and out from an edge (`SwiftUI.SlideTransition`).
public struct SlideTransition: Equatable, Sendable {
    public var edge: Edge

    public init(edge: Edge = .leading) {
        self.edge = edge
    }
}

// MARK: - Subview Proxy

/// A concrete subview proxy for layout containers (`SwiftUI.Subview`).
public struct Subview: Identifiable, Sendable, Equatable {
    public var id: Int
    public var size: LayoutSize

    public init(id: Int, size: LayoutSize = .zero) {
        self.id = id
        self.size = size
    }
}

// MARK: - PreferredColorSchemeKey

/// An environment key for the preferred color scheme (`SwiftUI.PreferredColorSchemeKey`).
public struct PreferredColorSchemeKey: EnvironmentKey {
    public static let defaultValue: ColorScheme? = nil
}

extension EnvironmentValues {
    /// The user's preferred color scheme override.
    public var preferredColorScheme: ColorScheme? {
        get { self[PreferredColorSchemeKey.self] }
        set { self[PreferredColorSchemeKey.self] = newValue }
    }
}

// MARK: - HierarchicalShapeStyleModifier

/// A shape style modifier that applies a hierarchical level (`SwiftUI.HierarchicalShapeStyleModifier`).
@frozen
public struct HierarchicalShapeStyleModifier<Base: ShapeStyle>: ShapeStyle, Sendable where Base: Sendable {
    public var base: Base
    public var level: Int

    public init(base: Base, level: Int) {
        self.base = base
        self.level = level
    }

    public typealias Resolved = Never

    public func _apply(to shape: inout _ShapeStyle_Shape) {}
    public static func _apply(to type: inout _ShapeStyle_ShapeType) {}
}

extension HierarchicalShapeStyleModifier: Equatable where Base: Equatable {}
