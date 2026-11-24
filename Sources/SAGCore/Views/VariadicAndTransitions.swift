import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import SwiftAttributeGraph

// MARK: - TransactionKey

/// A key for storing and retrieving typed transaction attributes.
public protocol TransactionKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
    static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool
}

extension TransactionKey {
    public static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool {
        false
    }
}

extension TransactionKey where Self.Value: Equatable {
    public static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool {
        lhs == rhs
    }
}

extension Transaction {
    private final class StorageBox: @unchecked Sendable {
        var values: [ObjectIdentifier: Any] = [:]
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var storageBoxes: [Int: StorageBox] = [:]

    /// Accesses a custom transaction value by key.
    public subscript<K: TransactionKey>(key: K.Type) -> K.Value {
        get {
            Transaction.lock.lock()
            defer { Transaction.lock.unlock() }
            return Transaction.storageBoxes[id]?.values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue
        }
        set {
            Transaction.lock.lock()
            defer { Transaction.lock.unlock() }
            let box = Transaction.storageBoxes[id] ?? StorageBox()
            box.values[ObjectIdentifier(key)] = newValue
            Transaction.storageBoxes[id] = box
        }
    }
}

// MARK: - Transition Protocol & Properties

/// Operational properties and metadata associated with view transitions.
public struct TransitionProperties: Sendable, Equatable {
    public var hasAnimation: Bool

    public init(hasAnimation: Bool = false) {
        self.hasAnimation = hasAnimation
    }
}

/// Content placeholder used to apply transition effects to views.
public struct _Transition_ContentTransition: Sendable {
    public init() {}
}

/// A protocol that defines a custom view transition with lifecycle phases.
public protocol Transition {
    associatedtype Body: View

    typealias Content = PlaceholderContentView<Self>

    @ViewBuilder @MainActor func body(content: Self.Content, phase: TransitionPhase) -> Self.Body

    @MainActor static var properties: TransitionProperties { get }

    @MainActor func _makeContentTransition(transition: inout _Transition_ContentTransition)
}

extension Transition {
    @MainActor public static var properties: TransitionProperties {
        TransitionProperties()
    }

    @MainActor public func _makeContentTransition(transition: inout _Transition_ContentTransition) {}
}

// MARK: - VisualEffect Protocol

/// A protocol for defining animatable visual effects applied to views.
public protocol VisualEffect: Sendable, Animatable {
    static func _makeVisualEffect(
        effect: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs
}

extension VisualEffect {
    public static func _makeVisualEffect(
        effect: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        body(_Graph(), inputs)
    }

    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }
}

extension EmptyVisualEffect: VisualEffect {}

extension View {
    /// Applies an animatable visual effect to this view based on its geometry.
    public func visualEffect(
        _ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect
    ) -> some View {
        modifier(_VisualEffectModifier(effect: effect))
    }
}

private struct _VisualEffectModifier<Effect: VisualEffect>: ViewModifier {
    let effect: @Sendable (EmptyVisualEffect, GeometryProxy) -> Effect

    func body(content: Content) -> some View {
        content
    }
}

// MARK: - _VariadicView & Tree Container

/// Types and containers for managing variadic collections of views.
public enum _VariadicView {
    public typealias Root = _VariadicView_Root
    public typealias ViewRoot = _VariadicView_ViewRoot
    public typealias Children = _VariadicView_Children
    public typealias UnaryViewRoot = _VariadicView_UnaryViewRoot
    public typealias MultiViewRoot = _VariadicView_MultiViewRoot

    /// A tree representation of variadic views with a root controller.
    public struct Tree<Root: _VariadicView_Root, Content>: View {
        public typealias Body = Never

        public var root: Root
        public var content: Content

        public init(root: Root, content: Content) {
            self.root = root
            self.content = content
        }

        public init(_ root: Root, @ViewBuilder content: () -> Content) {
            self.root = root
            self.content = content()
        }

        public var body: Never {
            fatalError("_VariadicView.Tree.body cannot be evaluated directly")
        }

        nonisolated public static func _makeView(
            view: _GraphValue<Self>,
            inputs: _ViewInputs
        ) -> _ViewOutputs {
            _ViewOutputs()
        }
    }
}

/// The root protocol for variadic view containers.
public protocol _VariadicView_Root {
    static var _viewListOptions: Int { get }
}

extension _VariadicView_Root {
    public static var _viewListOptions: Int { 0 }
}

/// A variadic view root that produces views.
public protocol _VariadicView_ViewRoot: _VariadicView_Root {
    associatedtype Body: View = Never

    @ViewBuilder
    @MainActor
    func body(children: _VariadicView.Children) -> Self.Body

    static func _makeView(
        root: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: (_Graph, _ViewInputs) -> _ViewListOutputs
    ) -> _ViewOutputs

    static func _makeViewList(
        root: _GraphValue<Self>,
        inputs: _ViewListInputs,
        body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs
}

extension _VariadicView_ViewRoot {
    public static func _makeView(
        root: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: (_Graph, _ViewInputs) -> _ViewListOutputs
    ) -> _ViewOutputs {
        _ViewOutputs()
    }

    public static func _makeViewList(
        root: _GraphValue<Self>,
        inputs: _ViewListInputs,
        body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

extension _VariadicView_ViewRoot where Self.Body == Never {
    @MainActor
    public func body(children: _VariadicView.Children) -> Never {
        fatalError("Primitive _VariadicView_ViewRoot cannot evaluate body directly")
    }
}

/// A unary variadic view root.
public protocol _VariadicView_UnaryViewRoot: _VariadicView_ViewRoot {}

/// A multi-child variadic view root.
public protocol _VariadicView_MultiViewRoot: _VariadicView_ViewRoot {}

/// A collection representing the children of a variadic view container.
public struct _VariadicView_Children: RandomAccessCollection, View {
    public typealias Element = AnyView
    public typealias Body = Never

    private var elements: [AnyView] = []

    public init(elements: [AnyView] = []) {
        self.elements = elements
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { elements.count }

    public subscript(position: Int) -> AnyView {
        elements[position]
    }

    public var body: Never {
        fatalError("_VariadicView_Children.body cannot be evaluated directly")
    }
}

// MARK: - _ViewDebug

/// Debugging introspection flags and properties for runtime view inspection.
public enum _ViewDebug {
    public enum Property: UInt32, Hashable, Sendable {
        case type = 0
        case value = 1
        case transform = 2
        case position = 3
        case size = 4
        case environment = 5
        case phase = 6
        case layoutComputer = 7
        case displayList = 8
    }

    public struct Properties: OptionSet, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        public init(_ property: _ViewDebug.Property) {
            self.init(rawValue: 1 << property.rawValue)
        }

        public static let type = Properties(.type)
        public static let value = Properties(.value)
        public static let transform = Properties(.transform)
        public static let position = Properties(.position)
        public static let size = Properties(.size)
        public static let environment = Properties(.environment)
        public static let phase = Properties(.phase)
        public static let layoutComputer = Properties(.layoutComputer)
        public static let displayList = Properties(.displayList)
        public static let all: Properties = [.type, .value, .transform, .position, .size, .environment, .phase, .layoutComputer, .displayList]
    }
}
