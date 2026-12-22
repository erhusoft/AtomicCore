import AtomicGraph
import Foundation

// MARK: - CustomAnimation

/// A custom animation that calculates value and velocity progression over time.
public protocol CustomAnimation: Hashable, Sendable {
    /// Calculates the animated value at a given elapsed time.
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V?

    /// Calculates the current velocity vector at a given elapsed time.
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V?

    /// Determines whether this animation can be merged with a previous in-flight animation.
    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool
}

extension CustomAnimation {
    public func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        nil
    }

    public func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        false
    }
}

// MARK: - InsettableShape

/// A shape type that can be inset by a specific metric inset amount.
public protocol InsettableShape: Shape {
    /// The shape type produced when insetting this shape.
    associatedtype InsetShape: InsettableShape

    /// Insets this shape by the given amount.
    func inset(by amount: CGFloat) -> Self.InsetShape
}

/// An inset shape wrapping any base shape with an inset distance.
public struct InsetShape<S: Shape>: InsettableShape, Sendable, Equatable where S: Sendable, S: Equatable {
    public var shape: S
    private var insetAmount: Double

    public var amount: CGFloat {
        get { CGFloat(insetAmount) }
        set { insetAmount = Double(newValue) }
    }

    public init(shape: S, amount: CGFloat) {
        self.shape = shape
        insetAmount = Double(amount)
    }

    public func path(in rect: LayoutRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        return ((shape as? any _RoundedByRadius)?._inset(by: insetAmount) as? S ?? shape).path(in: insetRect)
    }

    public var animatableData: AnimatablePair<S.AnimatableData, Double> {
        get { AnimatablePair(first: shape.animatableData, second: insetAmount) }
        set { (shape.animatableData, insetAmount) = (newValue.first, newValue.second) }
    }

    public func inset(by amount: CGFloat) -> InsetShape<S> {
        var result = self
        result.insetAmount += Double(amount)
        return result
    }
}

extension InsettableShape {
    /// Renders a bordered stroke along the inside edge of this insettable shape.
    public func strokeBorder<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Self, S, EmptyView> {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: style)
    }

    /// Renders a bordered stroke of the given style along the inside edge.
    public func strokeBorder(style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Self, ForegroundStyle, EmptyView> {
        StrokeBorderShapeView(shape: self, style: ForegroundStyle(), strokeStyle: style)
    }

    /// Renders a border of the foreground style along the inside edge.
    public func strokeBorder(lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeBorderShapeView<Self, ForegroundStyle, EmptyView> {
        strokeBorder(style: StrokeStyle(lineWidth: Double(lineWidth)), antialiased: antialiased)
    }

    /// Renders a bordered stroke with a given line width and content along the inside edge.
    public func strokeBorder<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeBorderShapeView<Self, S, EmptyView> {
        strokeBorder(content, style: StrokeStyle(lineWidth: Double(lineWidth)), antialiased: antialiased)
    }
}

extension Rectangle: InsettableShape {
    public func inset(by amount: CGFloat) -> InsetShape<Rectangle> {
        InsetShape(shape: self, amount: amount)
    }
}

/// A shape with corners of a given radius, smaller the more it is inset.
protocol _RoundedByRadius {
    func _inset(by amount: Double) -> Self
}

extension RoundedRectangle: InsettableShape, _RoundedByRadius {
    public func inset(by amount: CGFloat) -> InsetShape<RoundedRectangle> {
        InsetShape(shape: self, amount: amount)
    }

    func _inset(by amount: Double) -> Self {
        RoundedRectangle(cornerSize: LayoutSize(width: max(0, cornerSize.width - amount),
                                                height: max(0, cornerSize.height - amount)), style: style)
    }
}

extension UnevenRoundedRectangle: InsettableShape, _RoundedByRadius {
    public func inset(by amount: CGFloat) -> InsetShape<UnevenRoundedRectangle> {
        InsetShape(shape: self, amount: amount)
    }

    func _inset(by amount: Double) -> Self {
        func smaller(_ radius: CGFloat) -> CGFloat { max(0, radius - CGFloat(amount)) }
        return UnevenRoundedRectangle(
            topLeadingRadius: smaller(topLeadingRadius), bottomLeadingRadius: smaller(bottomLeadingRadius),
            bottomTrailingRadius: smaller(bottomTrailingRadius), topTrailingRadius: smaller(topTrailingRadius), style: style)
    }
}

extension Capsule: InsettableShape {
    public func inset(by amount: CGFloat) -> InsetShape<Capsule> {
        InsetShape(shape: self, amount: amount)
    }
}

extension Ellipse: InsettableShape {
    public func inset(by amount: CGFloat) -> InsetShape<Ellipse> {
        InsetShape(shape: self, amount: amount)
    }
}

extension ContainerRelativeShape: InsettableShape {
    public func inset(by amount: CGFloat) -> InsetShape<ContainerRelativeShape> {
        InsetShape(shape: self, amount: amount)
    }
}

extension Circle: InsettableShape {
    public func inset(by amount: CGFloat) -> InsetShape<Circle> {
        InsetShape(shape: self, amount: amount)
    }
}

// MARK: - DynamicViewContent

/// A view that generates dynamic subviews from an underlying collection of data.
public protocol DynamicViewContent: View {
    /// The collection of data backing this view.
    associatedtype Data: Collection

    /// The collection of data items.
    var data: Self.Data { get }
}

extension ForEach: DynamicViewContent where Content: View {
    // ForEach inherently provides `data: Data`
}

extension ModifiedContent: DynamicViewContent where Content: DynamicViewContent, Modifier: ViewModifier {
    public typealias Data = Content.Data

    public var data: Content.Data {
        content.data
    }
}

// MARK: - EnvironmentalModifier

/// A view modifier that resolves its effective modifier from the current environment values.
public protocol EnvironmentalModifier: ViewModifier where Self.Body == Never {
    /// The concrete modifier type created after resolving environment values.
    associatedtype ResolvedModifier: ViewModifier

    /// Resolves this modifier into a concrete modifier instance in the given environment.
    func resolve(in environment: EnvironmentValues) -> Self.ResolvedModifier

    /// Whether this modifier requires main thread execution.
    static var _requiresMainThread: Bool { get }

    /// Whether this modifier tracks fine-grained environment dependencies.
    static var _tracksEnvironmentDependencies: Bool { get }
}

extension EnvironmentalModifier {
    public static var _requiresMainThread: Bool { true }
    public static var _tracksEnvironmentDependencies: Bool { true }

    /// Applies the modifier this one resolves to in the environment, again whenever the environment changes.
    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let resolved = inputs.owner.apply {
            Attribute(ResolvedEnvironmentalModifier(modifier: modifier.value, environment: inputs.base.environment))
        }
        return ResolvedModifier._makeView(modifier: _GraphValue(value: resolved), inputs: inputs, body: body)
    }
}

private struct ResolvedEnvironmentalModifier<Modifier: EnvironmentalModifier>: Rule {
    let modifier: Attribute<Modifier>
    let environment: Attribute<EnvironmentValues>

    var value: Modifier.ResolvedModifier {
        modifier.value.resolve(in: environment.value)
    }
}

// MARK: - AnimationStateKey

/// A key for storing and retrieving typed animation state during an ongoing animation.
public protocol AnimationStateKey {
    /// The value type associated with this animation state key.
    associatedtype Value

    /// The default value returned when no value is currently stored.
    static var defaultValue: Self.Value { get }
}

extension AnimationState {
    /// Accesses custom animation state by key.
    public subscript<K: AnimationStateKey>(key: K.Type) -> K.Value {
        get { stored[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set { stored[ObjectIdentifier(key)] = newValue }
    }
}
