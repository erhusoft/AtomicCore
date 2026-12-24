import AtomicGraph
import Foundation

// MARK: - _SafeAreaIgnoringLayout

/// An internal view modifier configuring safe area edge insets ignoring behavior.
public struct _SafeAreaIgnoringLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public typealias Body = Never

    public var edges: Edge.Set

    public init(edges: Edge.Set = .all) {
        self.edges = edges
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            SafeArea.ignoring(child, edges: value.value.edges)
        }
        return outputs
    }
}

// MARK: - _SafeAreaRegionsIgnoringLayout

/// An internal view modifier configuring safe area regions and edges to ignore.
public struct _SafeAreaRegionsIgnoringLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var regions: SafeAreaRegions
    public var edges: Edge.Set

    public typealias Body = Never

    public init(regions: SafeAreaRegions = .all, edges: Edge.Set = .all) {
        self.regions = regions
        self.edges = edges
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            // Only the container region is made here; there is no keyboard to make room for yet.
            value.value.regions.contains(.container) ? SafeArea.ignoring(child, edges: value.value.edges) : child
        }
        return outputs
    }
}

// MARK: - _ScrollLayout

/// An internal view modifier configuring scroll axis layouts.
public struct _ScrollLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var axes: Axis.Set

    public init(axes: Axis.Set = .vertical) {
        self.axes = axes
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _LayoutRoot

/// An internal view modifier marking the root of a layout evaluation hierarchy.
public struct _LayoutRoot: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _LayoutTrait & _LayoutTraits

/// An internal descriptor representing an individual layout trait key-value pair.
public struct _LayoutTrait: Equatable, Sendable {
    public var name: String
    public var value: Double

    public init(name: String, value: Double) {
        self.name = name
        self.value = value
    }
}

/// An internal collection of layout traits.
public struct _LayoutTraits: Equatable, Sendable {
    public var traits: [_LayoutTrait]

    public init(traits: [_LayoutTrait] = []) {
        self.traits = traits
    }

    public var count: Int {
        traits.count
    }

    public mutating func append(_ trait: _LayoutTrait) {
        traits.append(trait)
    }
}

// MARK: - _TagTraitWritingModifier

/// An internal view modifier writing tag values to layout trait storage.
public struct _TagTraitWritingModifier<V: Hashable & Sendable>: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var tag: V
    /// Whether the tag stands for the optional of its type too.
    public var includeOptional: Bool

    public init(tag: V, includeOptional: Bool = true) {
        self.tag = tag
        self.includeOptional = includeOptional
    }

    public func body(content: Content) -> some View {
        content
    }
}

nonisolated extension View {
    /// Binds a tag to the view, for use with selection-based controls like `Picker`.
    public func tag<V: Hashable & Sendable>(_ tag: V) -> ModifiedContent<Self, _TagTraitWritingModifier<V>> {
        modifier(_TagTraitWritingModifier(tag: tag))
    }
}

// MARK: - _ValueActionModifier

/// An internal view modifier performing an action when a value changes or is emitted.
public struct _ValueActionModifier<Value: Sendable>: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    public var value: Value
    public var action: (Value) -> Void

    public init(value: Value, action: @escaping (Value) -> Void) {
        self.value = value
        self.action = action
    }

    public func perform() {
        action(value)
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _ValueActionModifier: @unchecked Sendable {}

// MARK: - _ValueTransactionModifier

/// An internal view modifier applying transaction mutations conditioned on a value.
public struct _ValueTransactionModifier<Value: Sendable>: _RemoveGlobalActorIsolation, ViewModifier {
    public var value: Value
    public var transform: (Value, inout Transaction) -> Void

    public init(value: Value, transform: @escaping (Value, inout Transaction) -> Void) {
        self.value = value
        self.transform = transform
    }

    public func apply(to transaction: inout Transaction) {
        transform(value, &transaction)
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _ValueTransactionModifier: @unchecked Sendable {}
