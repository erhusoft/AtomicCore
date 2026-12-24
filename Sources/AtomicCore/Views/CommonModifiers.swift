import AtomicGraph
import Foundation

// MARK: - Styles as layers

nonisolated extension View {
    /// Fills the area over this view with `style` (`SwiftUI.View.overlay(_:ignoresSafeAreaEdges:)`).
    @_disfavoredOverload
    nonisolated public func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        overlay(Rectangle().fill(style).ignoresSafeArea(edges: edges))
    }

    /// Fills `shape` behind this view with the background style (`SwiftUI.View.background(in:fillStyle:)`).
    nonisolated public func background<S: Shape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        background(shape.fill(BackgroundStyle(), style: fillStyle))
    }

    /// Hides this view, which keeps its place and answers to nothing (`SwiftUI.View.hidden()`).
    nonisolated public func hidden() -> ModifiedContent<Self, _HiddenModifier> {
        hidden(true)
    }

    /// Draws this view through a projective transform (`SwiftUI.View.projectionEffect(_:)`).
    nonisolated public func projectionEffect(_ transform: ProjectionTransform) -> some View {
        modifier(_ProjectionEffect(transform: transform))
    }

    /// Draws this view mirrored where the language goes from right to left
    /// (`SwiftUI.View.flipsForRightToLeftLayoutDirection(_:)`).
    nonisolated public func flipsForRightToLeftLayoutDirection(_ enabled: Bool) -> some View {
        modifier(_FlipForRTLEffect(isEnabled: enabled))
    }

    /// Marks this view as one whose content may be out of date while the system redraws it. A window always shows what
    /// it has (`SwiftUI.View.invalidatableContent(_:)`).
    nonisolated public func invalidatableContent(_ invalidatable: Bool = true) -> some View { self }

    /// Names what the user does in this view for the system's activity logs, which this framework does not write
    /// (`SwiftUI.View.interactionActivityTrackingTag(_:)`).
    nonisolated public func interactionActivityTrackingTag(_ tag: String) -> some View { self }
}

nonisolated extension View where Self: Equatable {
    /// Does not make the body of this view again while it is equal to the last one (`SwiftUI.View.equatable()`).
    nonisolated public func equatable() -> EquatableView<Self> { EquatableView(content: self) }
}

/// A view that is not made again while its content is equal to the last one (`SwiftUI.EquatableView`).
public struct EquatableView<Content: Equatable & View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var content: Content

    public init(content: Content) {
        self.content = content
    }

    public var body: Never {
        fatalError("EquatableView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        let source = view.value
        let content = inputs.owner.apply { Attribute(EqualContentRule(source: source)) }
        return Content._makeView(view: _GraphValue(value: content), inputs: inputs)
    }

    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// Keeps the last content while the new one is equal to it.
private struct EqualContentRule<Content: Equatable & View>: StatefulRule {
    typealias Value = Content

    let source: Attribute<EquatableView<Content>>
    var last: Content?

    mutating func updateValue() {
        let next = source.value.content
        if let last, last == next { return }
        last = next
        value = next
    }
}

private struct _FlipForRTLEffect: _RemoveGlobalActorIsolation, ViewModifier {
    let isEnabled: Bool
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        content.scaleEffect(x: isEnabled && direction == .rightToLeft ? -1 : 1, y: 1)
    }
}

/// Draws a view through a transform given as a whole (`SwiftUI._ProjectionEffect`).
@frozen public struct _ProjectionEffect: GeometryEffect, Equatable {
    public var transform: ProjectionTransform

    @inlinable public init(transform: ProjectionTransform) {
        self.transform = transform
    }

    public func effectValue(size: CGSize) -> ProjectionTransform { transform }

    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }
}

// MARK: - Gestures

nonisolated extension View {
    /// Attaches `gesture`, heard only while `isEnabled` (`SwiftUI.View.gesture(_:isEnabled:)`).
    nonisolated public func gesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View {
        modifier(AddGestureModifier(gesture: gesture, mask: isEnabled ? .all : .subviews))
    }

    /// Attaches `gesture` with a name for the ones that look for it (`SwiftUI.View.gesture(_:name:isEnabled:)`).
    nonisolated public func gesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        self.gesture(gesture, isEnabled: isEnabled)
    }

    /// Attaches a gesture that wins over the ones inside, heard only while `isEnabled`
    /// (`SwiftUI.View.highPriorityGesture(_:isEnabled:)`).
    nonisolated public func highPriorityGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View {
        modifier(AddGestureModifier(gesture: gesture, mask: isEnabled ? .all : .subviews, priority: .high))
    }

    /// (`SwiftUI.View.highPriorityGesture(_:name:isEnabled:)`)
    nonisolated public func highPriorityGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        highPriorityGesture(gesture, isEnabled: isEnabled)
    }

    /// Attaches a gesture recognized together with the ones inside, heard only while `isEnabled`
    /// (`SwiftUI.View.simultaneousGesture(_:isEnabled:)`).
    nonisolated public func simultaneousGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View {
        modifier(AddGestureModifier(gesture: gesture, mask: isEnabled ? .all : .subviews, priority: .simultaneous))
    }

    /// (`SwiftUI.View.simultaneousGesture(_:name:isEnabled:)`)
    nonisolated public func simultaneousGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        simultaneousGesture(gesture, isEnabled: isEnabled)
    }
}

// MARK: - Animations and transactions

nonisolated extension View {
    /// Changes the transaction of the changes to this view that come with another `value`
    /// (`SwiftUI.View.transaction(value:_:)`).
    nonisolated public func transaction<V: Equatable>(
        value: V, _ transform: @escaping (inout Transaction) -> Void
    ) -> some View {
        modifier(_ValueTransactionScopeModifier(value: value, transform: transform))
    }

    /// Changes the transaction of what `body` puts on this view, and not that of the view
    /// (`SwiftUI.View.transaction(_:body:)`).
    nonisolated public func transaction<V: View>(
        _ transform: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V
    ) -> some View {
        body(PlaceholderContentView(modifier(_ScopedTransactionModifier(transform: nil)), as: Self.self))
            .modifier(_ScopedTransactionModifier(transform: transform))
    }

    /// Animates what `body` puts on this view with `animation` (`SwiftUI.View.animation(_:body:)`).
    nonisolated public func animation<V: View>(
        _ animation: Animation?, @ViewBuilder body: (PlaceholderContentView<Self>) -> V
    ) -> some View {
        transaction({ $0.animation = animation }, body: body)
    }
}
