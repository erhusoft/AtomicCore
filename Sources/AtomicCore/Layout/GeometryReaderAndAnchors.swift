import Foundation
import AtomicGraph

/// An anchor representing a geometric value in a view's coordinate space.
@frozen public struct Anchor<Value>: Sendable where Value: Sendable {
    public let value: Value

    public init(value: Value) {
        self.value = value
    }

    /// A source that produces an anchor.
    @frozen public struct Source: Sendable {
        public let value: Value

        public init(value: Value) {
            self.value = value
        }
    }
}

extension Anchor: Equatable where Value: Equatable {
    public static func == (lhs: Anchor<Value>, rhs: Anchor<Value>) -> Bool {
        lhs.value == rhs.value
    }
}

/// A proxy for accessing the size and coordinate spaces of the container view.
public struct GeometryProxy: Sendable {
    public var size: LayoutSize
    public var safeAreaInsets: EdgeInsets

    public init(size: LayoutSize = LayoutSize(width: 0, height: 0), safeAreaInsets: EdgeInsets = EdgeInsets()) {
        self.size = size
        self.safeAreaInsets = safeAreaInsets
    }

    public subscript<T>(anchor: Anchor<T>) -> T {
        anchor.value
    }

    public func frame(in coordinateSpace: CoordinateSpace) -> LayoutRect {
        LayoutRect(origin: .zero, size: size)
    }

    public func frame(in coordinateSpace: some CoordinateSpaceProtocol) -> LayoutRect {
        frame(in: coordinateSpace.coordinateSpace)
    }
}

/// A container view that defines its content as a function of its own size and coordinate space.
@frozen public struct GeometryReader<Content: View>: View {
    public typealias Body = Never

    public var content: (GeometryProxy) -> Content

    @inlinable public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) {
        self.content = content
    }

    public var body: Never {
        fatalError("GeometryReader.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<GeometryReader<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let proxy = GeometryProxy(size: LayoutSize(width: 100, height: 100))
        let source = view.value

        let observation = BodyObservation(host: inputs.base.host)
        let content = inputs.owner.apply {
            Attribute(GeometryReaderContentRule(reader: source, proxy: proxy, observation: observation))
        }
        observation.attach(content)
        let childOutputs = Content._makeView(view: _GraphValue(value: content), inputs: inputs)
        return childOutputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<GeometryReader<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct GeometryReaderContentRule<Content: View>: Rule {
    let reader: Attribute<GeometryReader<Content>>
    let proxy: GeometryProxy
    let observation: BodyObservation

    var value: Content {
        let reader = reader.value
        return observation.track { reader.content(proxy) }
    }
}

/// A modifier that produces an anchor value and writes it to a preference key.
@frozen public struct _AnchorWritingModifier<AnchorValue: Sendable, Key: PreferenceKey>: ViewModifier {
    public typealias Body = Never

    public var anchor: Anchor<AnchorValue>.Source
    public var transform: (Anchor<AnchorValue>) -> Key.Value

    @inlinable public init(anchor: Anchor<AnchorValue>.Source, transform: @escaping (Anchor<AnchorValue>) -> Key.Value) {
        self.anchor = anchor
        self.transform = transform
    }

    public func body(content: Content) -> Never {
        fatalError("_AnchorWritingModifier.body cannot be evaluated directly")
    }
}

/// A modifier that transforms a preference value using an anchor.
@frozen public struct _AnchorTransformModifier<AnchorValue: Sendable, Key: PreferenceKey>: ViewModifier {
    public typealias Body = Never

    public var anchor: Anchor<AnchorValue>.Source
    public var transform: (inout Key.Value, Anchor<AnchorValue>) -> Void

    @inlinable public init(anchor: Anchor<AnchorValue>.Source, transform: @escaping (inout Key.Value, Anchor<AnchorValue>) -> Void) {
        self.anchor = anchor
        self.transform = transform
    }

    public func body(content: Content) -> Never {
        fatalError("_AnchorTransformModifier.body cannot be evaluated directly")
    }
}

extension View {
    /// Writes an anchor value to the specified preference key.
    @inlinable public func transformAnchorPreference<A: Sendable, K: PreferenceKey>(
        key: K.Type = K.self,
        value: Anchor<A>.Source,
        transform: @escaping (inout K.Value, Anchor<A>) -> Void
    ) -> ModifiedContent<Self, _AnchorTransformModifier<A, K>> {
        modifier(_AnchorTransformModifier(anchor: value, transform: transform))
    }

    /// Sets an anchor value on the specified preference key.
    @inlinable public func anchorPreference<A: Sendable, K: PreferenceKey>(
        key: K.Type = K.self,
        value: Anchor<A>.Source,
        transform: @escaping (Anchor<A>) -> K.Value
    ) -> ModifiedContent<Self, _AnchorWritingModifier<A, K>> {
        modifier(_AnchorWritingModifier(anchor: value, transform: transform))
    }
}
