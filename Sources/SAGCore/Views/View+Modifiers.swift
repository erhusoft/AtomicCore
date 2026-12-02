import SwiftAttributeGraph

/// A modifier that positions this view within an invisible frame with the specified size (`SwiftUI._FrameLayout` [O, FASE7 §1]).
public struct _FrameLayout: ViewModifier, Equatable, Sendable {
    public var width: Double?
    public var height: Double?
    public var alignment: Alignment

    public init(width: Double? = nil, height: Double? = nil, alignment: Alignment = .center) {
        self.width = width
        self.height = height
        self.alignment = alignment
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_FrameLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)
        let graph = inputs.owner.graph
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        let w = graph.value(of: modifier[\.width].value)
        let h = graph.value(of: modifier[\.height].value)
        let engine = FrameLayout.engine(child: childEngine, width: w, height: h)
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        contentOutputs[LayoutOutputKey.self] = computer

        // Propagate explicit frame width and height to child DisplayList items if their size is zero or unassigned
        if let dlAttr = contentOutputs[DisplayListOutputKey.self] {
            let dl: DisplayList = graph.value(of: dlAttr)
            var updatedItems: [DisplayListItem] = []
            for var item in dl.items {
                if let w, item.size.width <= 0 {
                    item.size.width = w
                }
                if let h, item.size.height <= 0 {
                    item.size.height = h
                }
                updatedItems.append(item)
            }
            contentOutputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: updatedItems))
        }

        return contentOutputs
    }
}

/// A modifier that positions this view within an invisible frame with constraints (`SwiftUI._FlexFrameLayout` [O, FASE7 §1]).
public struct _FlexFrameLayout: ViewModifier, Equatable, Sendable {
    public var minWidth: Double?
    public var idealWidth: Double?
    public var maxWidth: Double?
    public var minHeight: Double?
    public var idealHeight: Double?
    public var maxHeight: Double?
    public var alignment: Alignment

    public init(
        minWidth: Double? = nil,
        idealWidth: Double? = nil,
        maxWidth: Double? = nil,
        minHeight: Double? = nil,
        idealHeight: Double? = nil,
        maxHeight: Double? = nil,
        alignment: Alignment = .center
    ) {
        self.minWidth = minWidth
        self.idealWidth = idealWidth
        self.maxWidth = maxWidth
        self.minHeight = minHeight
        self.idealHeight = idealHeight
        self.maxHeight = maxHeight
        self.alignment = alignment
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_FlexFrameLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)
        let graph = inputs.owner.graph
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        let minW = graph.value(of: modifier[\.minWidth].value)
        let maxW = graph.value(of: modifier[\.maxWidth].value)
        let minH = graph.value(of: modifier[\.minHeight].value)
        let maxH = graph.value(of: modifier[\.maxHeight].value)
        let engine = FrameLayout.constrained(child: childEngine, minWidth: minW, maxWidth: maxW, minHeight: minH, maxHeight: maxH)
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        contentOutputs[LayoutOutputKey.self] = computer
        return contentOutputs
    }
}

/// A modifier that pads this view using the specified edge insets (`SwiftUI._PaddingLayout` [O, FASE7 §1]).
public struct _PaddingLayout: ViewModifier, Equatable, Sendable {
    public var edges: Edge.Set
    public var insets: EdgeInsets?

    public init(edges: Edge.Set = .all, insets: EdgeInsets? = nil) {
        self.edges = edges
        self.insets = insets
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PaddingLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var contentOutputs = body(_Graph(), inputs)
        let graph = inputs.owner.graph
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        let insets = graph.value(of: modifier[\.insets].value) ?? EdgeInsets()
        let layoutInsets = LayoutInsets(
            top: insets.top,
            leading: insets.leading,
            bottom: insets.bottom,
            trailing: insets.trailing
        )
        let engine = PaddingLayout.engine(child: childEngine, insets: layoutInsets)
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        contentOutputs[LayoutOutputKey.self] = computer

        // Apply insets translation to child DisplayList items
        if let dlAttr = contentOutputs[DisplayListOutputKey.self] {
            let dl: DisplayList = graph.value(of: dlAttr)
            var translatedItems: [DisplayListItem] = []
            for var item in dl.items {
                item.frame.x += layoutInsets.leading
                item.frame.y += layoutInsets.top
                translatedItems.append(item)
            }
            contentOutputs[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: translatedItems))
        }

        return contentOutputs
    }
}

/// A modifier that sets an environment value for a key path (`SwiftUI._EnvironmentKeyWritingModifier` [O, FASE5 §1]).
public struct _EnvironmentKeyWritingModifier<Value>: ViewModifier {
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var value: Value

    public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, value: Value) {
        self.keyPath = keyPath
        self.value = value
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_EnvironmentKeyWritingModifier<Value>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let parentEnv = inputs.base.environment
        let modifierAttr = modifier.value

        let childEnvAttr = graph.makeRule(
            ChildEnvironment(parent: parentEnv) { env in
                let mod = modifierAttr.value
                env[keyPath: mod.keyPath] = mod.value
            },
            comparison: .comparison(.equatableUnlessPOD)
        )

        var childInputs = inputs
        childInputs.base = GraphInputs(
            time: inputs.base.time,
            environment: childEnvAttr,
            transaction: inputs.base.transaction,
            host: inputs.base.host
        )
        return body(_Graph(), childInputs)
    }
}

/// A modifier that sets a preference value (`SwiftUI._PreferenceWritingModifier` [O, FASE6 §1]).
public struct _PreferenceWritingModifier<K: PreferenceKey>: ViewModifier {
    public var key: K.Type
    public var value: K.Value

    public init(key: K.Type, value: K.Value) {
        self.key = key
        self.value = value
    }

    public func body(content: Content) -> some View {
        content
    }
}

/// A modifier that applies an animation to the child view (`SwiftUI._AnimationModifier` [O, FASE9 §1]).
public struct _AnimationModifier: ViewModifier, Equatable, Sendable {
    public var animation: Animation?

    public init(animation: Animation?) {
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - View Extension

extension View {
    /// Positions this view within an invisible frame with the specified size (`SwiftUI.View.frame(width:height:alignment:)`).
    @inlinable nonisolated public func frame(
        width: Double? = nil,
        height: Double? = nil,
        alignment: Alignment = .center
    ) -> ModifiedContent<Self, _FrameLayout> {
        modifier(_FrameLayout(width: width, height: height, alignment: alignment))
    }

    /// Positions this view within an invisible frame with flexible constraints (`SwiftUI.View.frame(minWidth:maxWidth:...)`).
    @inlinable nonisolated public func frame(
        minWidth: Double? = nil,
        idealWidth: Double? = nil,
        maxWidth: Double? = nil,
        minHeight: Double? = nil,
        idealHeight: Double? = nil,
        maxHeight: Double? = nil,
        alignment: Alignment = .center
    ) -> ModifiedContent<Self, _FlexFrameLayout> {
        modifier(_FlexFrameLayout(
            minWidth: minWidth,
            idealWidth: idealWidth,
            maxWidth: maxWidth,
            minHeight: minHeight,
            idealHeight: idealHeight,
            maxHeight: maxHeight,
            alignment: alignment
        ))
    }

    /// Pads this view using the specified edge insets (`SwiftUI.View.padding(_:)`).
    @inlinable nonisolated public func padding(_ insets: EdgeInsets) -> ModifiedContent<Self, _PaddingLayout> {
        modifier(_PaddingLayout(edges: .all, insets: insets))
    }

    /// Pads this view along the specified edges by the specified amount (`SwiftUI.View.padding(_:_:)`).
    @inlinable nonisolated public func padding(
        _ edges: Edge.Set = .all,
        _ length: Double? = nil
    ) -> ModifiedContent<Self, _PaddingLayout> {
        let defaultPadding = 16.0
        let len = length ?? defaultPadding
        let insets = EdgeInsets(
            top: edges.contains(.top) ? len : 0,
            leading: edges.contains(.leading) ? len : 0,
            bottom: edges.contains(.bottom) ? len : 0,
            trailing: edges.contains(.trailing) ? len : 0
        )
        return modifier(_PaddingLayout(edges: edges, insets: insets))
    }

    /// Pads this view by the specified amount on all edges (`SwiftUI.View.padding(_:)`).
    @inlinable nonisolated public func padding(_ length: Double) -> ModifiedContent<Self, _PaddingLayout> {
        padding(.all, length)
    }

    /// Sets the environment value of the specified key path to the given value (`SwiftUI.View.environment(_:_:)`).
    @inlinable nonisolated public func environment<V>(
        _ keyPath: WritableKeyPath<EnvironmentValues, V>,
        _ value: V
    ) -> ModifiedContent<Self, _EnvironmentKeyWritingModifier<V>> {
        modifier(_EnvironmentKeyWritingModifier(keyPath: keyPath, value: value))
    }

    /// Sets a value for the given preference key (`SwiftUI.View.preference(key:value:)`).
    @inlinable nonisolated public func preference<K: PreferenceKey>(
        key: K.Type,
        value: K.Value
    ) -> ModifiedContent<Self, _PreferenceWritingModifier<K>> {
        modifier(_PreferenceWritingModifier(key: key, value: value))
    }

    /// Applies the given animation to this view (`SwiftUI.View.animation(_:)`).
    @inlinable nonisolated public func animation(_ animation: Animation?) -> ModifiedContent<Self, _AnimationModifier> {
        modifier(_AnimationModifier(animation: animation))
    }

    /// Sets the transparency of this view (`SwiftUI.View.opacity(_:)`).
    @inlinable nonisolated public func opacity(_ opacity: Double) -> ModifiedContent<Self, _OpacityEffect> {
        modifier(_OpacityEffect(opacity: opacity))
    }

    /// Hides this view conditionally (`SwiftUI.View.hidden(_:)`).
    @inlinable nonisolated public func hidden(_ isHidden: Bool = true) -> ModifiedContent<Self, _HiddenModifier> {
        modifier(_HiddenModifier(isHidden: isHidden))
    }

    /// Offsets this view by the specified horizontal and vertical amounts (`SwiftUI.View.offset(x:y:)`).
    @inlinable nonisolated public func offset(x: Double = 0, y: Double = 0) -> ModifiedContent<Self, _OffsetEffect> {
        modifier(_OffsetEffect(offset: LayoutSize(width: x, height: y)))
    }

    /// Offsets this view by the specified size amount (`SwiftUI.View.offset(_:)`).
    @inlinable nonisolated public func offset(_ offset: LayoutSize) -> ModifiedContent<Self, _OffsetEffect> {
        modifier(_OffsetEffect(offset: offset))
    }
}

/// A modifier that applies an opacity transformation (`SwiftUI._OpacityModifier`).
public typealias _OpacityModifier = _OpacityEffect

/// A modifier that hides a view (`SwiftUI._HiddenModifier`).
public struct _HiddenModifier: ViewModifier, Equatable, Sendable {
    public var isHidden: Bool

    public init(isHidden: Bool = true) {
        self.isHidden = isHidden
    }

    public func body(content: Content) -> some View {
        content
    }
}

/// A modifier that offsets a view (`SwiftUI._OffsetEffect`).
public struct _OffsetEffect: ViewModifier, Equatable, Sendable {
    public var offset: LayoutSize

    public init(offset: LayoutSize) {
        self.offset = offset
    }

    public func body(content: Content) -> some View {
        content
    }
}
