import Foundation
import AtomicGraph

/// An anchor representing a geometric value in a view's coordinate space.
@frozen public struct Anchor<Value>: Sendable where Value: Sendable {
    public let value: Value
    let needsConversion: Bool

    public init(value: Value) {
        self.init(value: value, needsConversion: false)
    }

    init(value: Value, needsConversion: Bool) {
        self.value = value
        self.needsConversion = needsConversion
    }

    /// A source that produces an anchor.
    @frozen public struct Source: Sendable {
        public let value: Value
        let resolve: (@Sendable (LayoutRect) -> Value)?

        public init(value: Value) {
            self.init(value: value, resolve: nil)
        }

        init(value: Value, resolve: (@Sendable (LayoutRect) -> Value)?) {
            self.value = value
            self.resolve = resolve
        }

        func anchor(in frame: LayoutRect) -> Anchor<Value> {
            Anchor(value: resolve?(frame) ?? value, needsConversion: resolve != nil)
        }
    }
}

extension Anchor<LayoutRect>.Source {
    /// The bounds of the attached view.
    public static var bounds: Self { Self(value: .zero, resolve: { $0 }) }

    /// A part of the attached view, in its own coordinates (`SwiftUI.Anchor.Source.rect(_:)`).
    public static func rect(_ rect: LayoutRect) -> Self {
        Self(value: rect, resolve: { frame in
            LayoutRect(x: frame.origin.x + rect.origin.x, y: frame.origin.y + rect.origin.y,
                       width: rect.width, height: rect.height)
        })
    }

    /// The part of a view that takes up `frame`.
    @_spi(Host) public func _part(of frame: LayoutRect) -> LayoutRect { anchor(in: frame).value }
}

extension Anchor<LayoutPoint>.Source {
    /// A point relative to the bounds of the attached view.
    public static func unitPoint(_ point: UnitPoint) -> Self {
        Self(value: .zero, resolve: { frame in
            LayoutPoint(x: frame.origin.x + frame.width * point.x, y: frame.origin.y + frame.height * point.y)
        })
    }

    /// A point of the attached view, in its own coordinates (`SwiftUI.Anchor.Source.point(_:)`).
    public static func point(_ point: LayoutPoint) -> Self {
        Self(value: point, resolve: { frame in LayoutPoint(x: frame.origin.x + point.x, y: frame.origin.y + point.y) })
    }

    public static var topLeading: Self { unitPoint(.topLeading) }
    public static var top: Self { unitPoint(.top) }
    public static var topTrailing: Self { unitPoint(.topTrailing) }
    public static var leading: Self { unitPoint(.leading) }
    public static var center: Self { unitPoint(.center) }
    public static var trailing: Self { unitPoint(.trailing) }
    public static var bottomLeading: Self { unitPoint(.bottomLeading) }
    public static var bottom: Self { unitPoint(.bottom) }
    public static var bottomTrailing: Self { unitPoint(.bottomTrailing) }
}

extension Anchor: Equatable where Value: Equatable {
    public static func == (lhs: Anchor<Value>, rhs: Anchor<Value>) -> Bool {
        lhs.value == rhs.value && lhs.needsConversion == rhs.needsConversion
    }
}

/// A proxy for accessing the size and coordinate spaces of the container view.
public struct GeometryProxy: Sendable {
    public var size: CGSize
    public var safeAreaInsets: EdgeInsets
    private var origin = LayoutPoint.zero
    private var spaces = DrawingCoordinateSpaces()

    public init(size: LayoutSize = LayoutSize(width: 0, height: 0), safeAreaInsets: EdgeInsets = EdgeInsets()) {
        self.size = CGSize(width: size.width, height: size.height)
        self.safeAreaInsets = safeAreaInsets
    }

    init(placement: GeometryPlacement) {
        self.init(size: placement.frame.size, safeAreaInsets: placement.insets)
        origin = placement.frame.origin
        spaces = placement.spaces
    }

    public subscript<T>(anchor: Anchor<T>) -> T {
        guard anchor.needsConversion else { return anchor.value }
        func local(_ point: LayoutPoint) -> LayoutPoint {
            LayoutPoint(x: point.x - origin.x, y: point.y - origin.y)
        }
        if let rect = anchor.value as? LayoutRect,
           let converted = LayoutRect(origin: local(rect.origin), size: rect.size) as? T { return converted }
        if let point = anchor.value as? LayoutPoint, let converted = local(point) as? T { return converted }
        return anchor.value
    }

    public func frame(in coordinateSpace: CoordinateSpace) -> LayoutRect {
        let reference: LayoutPoint
        switch coordinateSpace {
        case .local: reference = origin
        case .global: reference = LayoutPoint(x: -spaces.root.x, y: -spaces.root.y)
        case .named(let name): reference = spaces.frames[name]?.origin ?? .zero
        }
        return LayoutRect(x: origin.x - reference.x, y: origin.y - reference.y, width: size.width, height: size.height)
    }

    /// The frame in the coordinates of the root view, whatever its place in the window.
    @_spi(Host) public var frameInRoot: LayoutRect {
        LayoutRect(x: origin.x, y: origin.y, width: size.width, height: size.height)
    }

    /// The named ancestor's bounds expressed in the reader's own coordinates.
    public func bounds(of coordinateSpace: NamedCoordinateSpace) -> LayoutRect? {
        guard let bounds = spaces.frames[coordinateSpace.name] else { return nil }
        return LayoutRect(x: bounds.origin.x - origin.x, y: bounds.origin.y - origin.y,
                          width: bounds.width, height: bounds.height)
    }

    public func frame(in coordinateSpace: some CoordinateSpaceProtocol) -> LayoutRect {
        frame(in: coordinateSpace.coordinateSpace)
    }
}

/// A container view that defines its content as a function of its own size and coordinate space.
@frozen public struct GeometryReader<Content: View>: _RemoveGlobalActorIsolation, View {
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
        let source = view.value
        let host = inputs.base.host
        // The size the reader was last drawn at. Layout runs while the graph is being read, so a new size is written
        // in a transaction and the content is built again at the next render.
        let placement = inputs.owner.apply { Attribute(value: GeometryPlacement(frame: .zero)) }
        let weakPlacement = WeakAttribute(placement)
        let requested = GeometryReaderRequestedPlacement()

        let observation = BodyObservation(host: host)
        let content = inputs.owner.apply {
            Attribute(GeometryReaderContentRule(reader: source, placement: placement, observation: observation))
        }
        observation.attach(content)
        var childInputs = inputs
        childInputs.container = nil
        var outputs = Content._makeView(view: _GraphValue(value: content), inputs: childInputs.listed())
        weak let weakHost = host
        wrapNode(&outputs, owner: inputs.owner) { child in
            let node = LayoutEngineBox(
                // It takes all the space it is offered, and 10 points along a side left unspecified.
                measure: { proposal in LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10) },
                draw: { frame in
                    let next = GeometryPlacement(drawing: frame)
                    if requested.value != next, let host = weakHost {
                        if requested.value == nil { host.hasNewReaders = true }
                        requested.value = next
                        host.asyncTransaction { _ in
                            guard let placement = weakPlacement.attribute, placement.value != next else { return }
                            placement.value = next
                        }
                    }
                    // The content sits at the top leading corner of the reader.
                    let placed = child.size(proposing: frame.size)
                    return child.items(in: LayoutRect(origin: frame.origin, size: placed))
                })
            node.spacingSource = .standard
            return node
        }
        return outputs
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
    let placement: Attribute<GeometryPlacement>
    let observation: BodyObservation

    var value: Content {
        let reader = reader.value
        let proxy = GeometryProxy(placement: placement.value)
        return observation.track { reader.content(proxy) }
    }
}

struct GeometryPlacement: Equatable, Sendable {
    var frame: LayoutRect
    var spaces = DrawingCoordinateSpaces()
    /// The safe area at each side of the frame.
    var insets = EdgeInsets()

    init(frame: LayoutRect) {
        self.frame = frame
    }

    /// The placement of a view that is drawn in `frame`.
    init(drawing frame: LayoutRect) {
        LayoutEngineBox.markDependsOnOrigin()
        self.frame = frame
        spaces = DrawingCoordinateSpaces.current
        if let insets = SafeArea.region?.insets(of: frame) {
            self.insets = EdgeInsets(top: insets.top, leading: insets.leading, bottom: insets.bottom, trailing: insets.trailing)
        }
    }
}

/// The last placement a reader asked for so unchanged geometry triggers no transaction.
private final class GeometryReaderRequestedPlacement: @unchecked Sendable {
    var value: GeometryPlacement?
}

/// A modifier that produces an anchor value and writes it to a preference key.
@frozen public struct _AnchorWritingModifier<AnchorValue: Sendable, Key: PreferenceKey>: _RemoveGlobalActorIsolation, ViewModifier {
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
@frozen public struct _AnchorTransformModifier<AnchorValue: Sendable, Key: PreferenceKey>: _RemoveGlobalActorIsolation, ViewModifier {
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

nonisolated extension View {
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

/// Reads a value from the geometry its view is drawn with, and hears of it: first when the view is drawn, then each
/// time the value changes (`onGeometryChange`).
public struct _GeometryChangeModifier<Value: Equatable>: _RemoveGlobalActorIsolation, ViewModifier {
    let transform: (GeometryProxy) -> Value
    /// The value before, or `nil` the first time, and the value now.
    let action: (Value?, Value) -> Void
    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_GeometryChangeModifier<Value>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        // It is always a view of its own, even around none, and what the one inside says to a container stays there
        // [O: AtomicUI/Probes, `empties` and `stacks`].
        makeOutputs(modifier, inputs: inputs, isPart: false, body: body)
    }

    /// - Parameter isPart: Whether it is a part of another modifier, which is not a view of its own.
    fileprivate nonisolated static func makeOutputs(
        _ modifier: _GraphValue<Self>, inputs: _ViewInputs, isPart: Bool, body: (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        // As a view of its own, what is inside does not know the stack around; a spacer in it goes up and down, as in
        // SwiftUI of macOS 15.8.3, whatever the stack is [O: AtomicUI/Probes, `stacks`].
        var inner = inputs.arranged(nil)
        inner.lonelyAxis = .vertical
        var outputs = body(_Graph(), isPart ? inputs : inner)
        let attribute = modifier.value
        let host = inputs.base.host
        let last = GeometryChangeLast<Value>()
        weak let weakHost = host
        func around(_ child: LayoutEngineBox) -> LayoutEngineBox {
            let modifier = attribute.value
            return LayoutEngineBox(
                priority: child.priority,
                measure: { child.size($0) },
                draw: { frame in
                    // Layout runs while the graph is read, so the action runs in a transaction, at the next render.
                    let value = modifier.transform(GeometryProxy(placement: GeometryPlacement(drawing: frame)))
                    if last.value != value, let host = weakHost {
                        let old = last.value
                        last.value = value
                        host.asyncTransaction { _ in modifier.action(old, value) }
                    }
                    return child.items(in: frame)
                })
        }
        if isPart {
            wrapNode(&outputs, in: inputs, around)
        } else {
            wrapNode(&outputs, owner: inputs.owner, isContainer: true, around)
        }
        return outputs
    }
}

/// What a modifier made of others hears the geometry of its view with.
@_spi(Host) public struct _GeometryPartModifier<Value: Equatable>: _RemoveGlobalActorIsolation, ViewModifier {
    let change: _GeometryChangeModifier<Value>

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        _GeometryChangeModifier<Value>.makeOutputs(modifier[\.change], inputs: inputs, isPart: true, body: body)
    }
}

/// The value a geometry change modifier last heard of.
private final class GeometryChangeLast<Value>: @unchecked Sendable {
    var value: Value?
}

nonisolated extension View {
    /// Runs `action` with the value `transform` reads from this view's geometry when it is first drawn and each time
    /// the value changes (`SwiftUI.View.onGeometryChange(for:of:action:)`).
    nonisolated public func onGeometryChange<T: Equatable>(
        for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void
    ) -> some View {
        modifier(_GeometryChangeModifier(transform: transform) { _, new in action(new) })
    }

    /// `onGeometryChange` for a modifier made of others, which goes on each view and leaves it as it is.
    @_spi(Host) nonisolated public func _onGeometry<T: Equatable>(
        for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void
    ) -> some View {
        modifier(_GeometryPartModifier(change: _GeometryChangeModifier(transform: transform) { _, new in action(new) }))
    }

    /// Runs `action` with the value before and the value now each time the value `transform` reads from this view's
    /// geometry changes (`SwiftUI.View.onGeometryChange(for:of:action:)`).
    nonisolated public func onGeometryChange<T: Equatable>(
        for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T, T) -> Void
    ) -> some View {
        modifier(_GeometryChangeModifier(transform: transform) { old, new in
            if let old { action(old, new) }
        })
    }
}
