import Foundation
import AtomicGraph

/// A modifier that positions this view within an invisible frame with the specified size (`SwiftUI._FrameLayout` [O, FASE7 §1]).
public struct _FrameLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?
    public var alignment: Alignment

    public init(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) {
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
        let frameModifier = modifier.value
        wrapNode(&contentOutputs, inputs: inputs) { child, _ in
            let fixed = frameModifier.value
            return FrameLayout.node(child: child, width: fixed.width, height: fixed.height, alignment: fixed.alignment)
        }
        return contentOutputs
    }
}

/// A modifier that positions this view within an invisible frame with constraints (`SwiftUI._FlexFrameLayout` [O, FASE7 §1]).
public struct _FlexFrameLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var minWidth: CGFloat?
    public var idealWidth: CGFloat?
    public var maxWidth: CGFloat?
    public var minHeight: CGFloat?
    public var idealHeight: CGFloat?
    public var maxHeight: CGFloat?
    public var alignment: Alignment

    public init(
        minWidth: CGFloat? = nil,
        idealWidth: CGFloat? = nil,
        maxWidth: CGFloat? = nil,
        minHeight: CGFloat? = nil,
        idealHeight: CGFloat? = nil,
        maxHeight: CGFloat? = nil,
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
        let constraints = modifier.value
        wrapNode(&contentOutputs, inputs: inputs) { child, _ in
            FrameLayout.node(child: child, constraints: constraints.value)
        }
        return contentOutputs
    }
}

/// A modifier that pads this view using the specified edge insets (`SwiftUI._PaddingLayout` [O, FASE7 §1]).
public struct _PaddingLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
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
        let insetsValue = modifier[\.insets].value
        wrapNode(&contentOutputs, inputs: inputs) { child, _ in
            let insets = insetsValue.value ?? EdgeInsets()
            return PaddingLayout.node(child: child, insets: LayoutInsets(
                top: insets.top,
                leading: insets.leading,
                bottom: insets.bottom,
                trailing: insets.trailing
            ))
        }
        return contentOutputs
    }
}

/// A modifier that sets an environment value for a key path (`SwiftUI._EnvironmentKeyWritingModifier` [O, FASE5 §1]).
public struct _EnvironmentKeyWritingModifier<Value>: _RemoveGlobalActorIsolation, ViewModifier {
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
        let parentEnv = inputs.base.environment
        let modifierAttr = modifier.value

        let childEnvAttr = inputs.owner.apply {
            Attribute(
                ChildEnvironment(parent: parentEnv) { env in
                    let mod = modifierAttr.value
                    env[keyPath: mod.keyPath] = mod.value
                }
            )
        }

        var childInputs = inputs
        childInputs.base = GraphInputs(
            time: inputs.base.time,
            environment: childEnvAttr,
            transaction: inputs.base.transaction,
            host: inputs.base.host
        )
        var outputs = body(_Graph(), childInputs)
        if Value.self == ContentTransition.self {
            markContentTransition(&outputs, inputs: inputs) {
                let modifier = modifierAttr.value
                return modifier.keyPath == \EnvironmentValues.contentTransition ? modifier.value as? ContentTransition : nil
            }
        }
        return outputs
    }
}

/// A modifier that sets a preference value (`SwiftUI._PreferenceWritingModifier` [O, FASE6 §1]).
public struct _PreferenceWritingModifier<K: PreferenceKey>: _RemoveGlobalActorIsolation, ViewModifier {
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
public struct _AnimationModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var animation: Animation?

    public init(animation: Animation?) {
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - View Extension

nonisolated extension View {
    /// Positions this view within an invisible frame with the specified size (`SwiftUI.View.frame(width:height:alignment:)`).
    @inlinable nonisolated public func frame(
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        alignment: Alignment = .center
    ) -> ModifiedContent<Self, _FrameLayout> {
        modifier(_FrameLayout(width: width, height: height, alignment: alignment))
    }

    /// Positions this view within an invisible frame with flexible constraints (`SwiftUI.View.frame(minWidth:maxWidth:...)`).
    @inlinable nonisolated public func frame(
        minWidth: CGFloat? = nil,
        idealWidth: CGFloat? = nil,
        maxWidth: CGFloat? = nil,
        minHeight: CGFloat? = nil,
        idealHeight: CGFloat? = nil,
        maxHeight: CGFloat? = nil,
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
        _ length: CGFloat? = nil
    ) -> ModifiedContent<Self, _PaddingLayout> {
        let len = length ?? 16
        let insets = EdgeInsets(
            top: edges.contains(.top) ? len : 0,
            leading: edges.contains(.leading) ? len : 0,
            bottom: edges.contains(.bottom) ? len : 0,
            trailing: edges.contains(.trailing) ? len : 0
        )
        return modifier(_PaddingLayout(edges: edges, insets: insets))
    }

    /// Pads this view by the specified amount on all edges (`SwiftUI.View.padding(_:)`).
    @inlinable nonisolated public func padding(_ length: CGFloat) -> ModifiedContent<Self, _PaddingLayout> {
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

    /// Sets the priority by which a stack shares its space with this view (`SwiftUI.View.layoutPriority(_:)`).
    nonisolated public func layoutPriority(_ value: Double) -> ModifiedContent<Self, _LayoutPriorityModifier> {
        modifier(_LayoutPriorityModifier(priority: value))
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
    /// Fixes this view at its ideal size (`SwiftUI.View.fixedSize()`).
    nonisolated public func fixedSize() -> ModifiedContent<Self, _FixedSizeLayout> {
        modifier(_FixedSizeLayout(horizontal: true, vertical: true))
    }

    /// Fixes this view at its ideal size along the chosen axes (`SwiftUI.View.fixedSize(horizontal:vertical:)`).
    nonisolated public func fixedSize(horizontal: Bool, vertical: Bool) -> ModifiedContent<Self, _FixedSizeLayout> {
        modifier(_FixedSizeLayout(horizontal: horizontal, vertical: vertical))
    }

    /// Centers this view on a point of its parent's coordinate space, taking all the space offered
    /// (`SwiftUI.View.position(_:)`).
    nonisolated public func position(_ position: CGPoint) -> ModifiedContent<Self, _PositionLayout> {
        modifier(_PositionLayout(position: position))
    }

    /// Centers this view on the point `x`, `y` of its parent's coordinate space (`SwiftUI.View.position(x:y:)`).
    nonisolated public func position(x: CGFloat = 0, y: CGFloat = 0) -> ModifiedContent<Self, _PositionLayout> {
        modifier(_PositionLayout(position: CGPoint(x: x, y: y)))
    }

    /// Draws a border of the given width inside this view's frame (`SwiftUI.View.border(_:width:)`).
    nonisolated public func border<S: ShapeStyle>(_ content: S, width: CGFloat = 1) -> some View {
        overlay(Rectangle().strokeBorder(content, lineWidth: width))
    }

    @inlinable nonisolated public func offset(x: Double = 0, y: Double = 0) -> ModifiedContent<Self, _OffsetEffect> {
        modifier(_OffsetEffect(offset: LayoutSize(width: x, height: y)))
    }

    /// Offsets this view by the specified size amount (`SwiftUI.View.offset(_:)`).
    @inlinable nonisolated public func offset(_ offset: LayoutSize) -> ModifiedContent<Self, _OffsetEffect> {
        modifier(_OffsetEffect(offset: offset))
    }
}

/// The priority of a view among its siblings when a stack shares out its space.
public struct _LayoutPriorityModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var priority: Double

    public init(priority: Double) {
        self.priority = priority
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_LayoutPriorityModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            LayoutEngineBox(
                priority: value.value.priority,
                measure: { child.size($0) },
                draw: { child.items(in: $0) })
        }
        return outputs
    }
}

/// A modifier that applies an opacity transformation (`SwiftUI._OpacityModifier`).
public typealias _OpacityModifier = _OpacityEffect

/// A modifier that hides a view (`SwiftUI._HiddenModifier`).
public struct _HiddenModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var isHidden: Bool

    public init(isHidden: Bool = true) {
        self.isHidden = isHidden
    }

    public func body(content: Content) -> some View {
        content
    }

    /// Draws nothing while hidden; the view keeps its size.
    nonisolated public static func _makeView(
        modifier: _GraphValue<_HiddenModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let hidden = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let isHidden = hidden.value.isHidden
            return child.redrawing { frame in isHidden ? child.items(in: frame).filter(\.isLifecycleMarker) : child.items(in: frame) }
        }
        return outputs
    }
}

/// A modifier that offsets a view (`SwiftUI._OffsetEffect`).
public struct _OffsetEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var offset: LayoutSize

    public init(offset: LayoutSize) {
        self.offset = offset
    }

    public func body(content: Content) -> some View {
        content
    }

    /// The view is drawn, and thinks that it is, somewhere else than where layout puts it.
    nonisolated public static func _makeView(
        modifier: _GraphValue<_OffsetEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let effect = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let offset = effect.value.offset
            return child.redrawing { frame in
                child.items(in: LayoutRect(x: frame.minX + offset.width, y: frame.minY + offset.height,
                                           width: frame.width, height: frame.height))
            }
        }
        return outputs
    }
}
