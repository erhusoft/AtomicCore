import Foundation
import struct AtomicGraphics.CGSize
import AtomicGraph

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

/// The values of a transaction kept under `TransactionKey`s, compared as their keys say.
struct TransactionValues: Equatable, @unchecked Sendable {
    struct Entry {
        let value: Any
        let isEqual: (Any) -> Bool
    }

    var entries: [ObjectIdentifier: Entry] = [:]

    static func == (lhs: TransactionValues, rhs: TransactionValues) -> Bool {
        lhs.entries.count == rhs.entries.count && lhs.entries.allSatisfy { key, entry in
            rhs.entries[key].map { entry.isEqual($0.value) } ?? false
        }
    }
}

extension Transaction {
    /// The value under `key`, or its default (`SwiftUI.Transaction.subscript(_:)`).
    public subscript<K: TransactionKey>(key: K.Type) -> K.Value {
        get { values.entries[ObjectIdentifier(key)]?.value as? K.Value ?? K.defaultValue }
        set {
            values.entries[ObjectIdentifier(key)] = TransactionValues.Entry(value: newValue) { other in
                (other as? K.Value).map { K._valuesEqual(newValue, $0) } ?? false
            }
        }
    }
}

/// Runs `body` in the current transaction with `value` at `keyPath` (`SwiftUI.withTransaction(_:_:_:)`).
public func withTransaction<V, Result>(
    _ keyPath: WritableKeyPath<Transaction, V>, _ value: V, _ body: () throws -> Result
) rethrows -> Result {
    var transaction = _currentTransaction
    transaction[keyPath: keyPath] = value
    return try withTransaction(transaction, body)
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
@MainActor @preconcurrency public protocol Transition {
    associatedtype Body: View

    typealias Content = PlaceholderContentView<Self>

    @ViewBuilder @MainActor func body(content: Self.Content, phase: TransitionPhase) -> Self.Body

    @MainActor static var properties: TransitionProperties { get }

    @MainActor func _makeContentTransition(transition: inout _Transition_ContentTransition)
}

nonisolated extension Transition {
    @MainActor @preconcurrency public static var properties: TransitionProperties {
        TransitionProperties()
    }

    @MainActor @preconcurrency public func _makeContentTransition(transition: inout _Transition_ContentTransition) {}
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

/// One step of a visual effect, applied in order.
enum _VisualEffectStep: Sendable, Equatable {
    case offset(AtomicGraphics.CGSize)
    case opacity(Double)
    case scale(AtomicGraphics.CGSize, UnitPoint)
    case rotation(Double, UnitPoint)
    case blur(Double, opaque: Bool)
    case content(DisplayListContent)
    case rotation3D(_Rotation3DEffect)
    case transform(ProjectionTransform)
    case shader(_ShaderFilterEffect)
}

/// The steps a visual effect takes.
protocol _VisualEffectSteps {
    var _steps: [_VisualEffectStep] { get }
}

extension EmptyVisualEffect: _VisualEffectSteps {
    var _steps: [_VisualEffectStep] { [] }
}

/// The visual effect that the methods of `VisualEffect` build: the steps before, and one more.
public struct _VisualEffectChain: VisualEffect, _VisualEffectSteps, Equatable {
    let _steps: [_VisualEffectStep]
}

extension VisualEffect {
    func adding(_ step: _VisualEffectStep) -> _VisualEffectChain {
        _VisualEffectChain(_steps: ((self as? any _VisualEffectSteps)?._steps ?? []) + [step])
    }

    /// Moves what is drawn by `offset` (`SwiftUI.VisualEffect.offset(_:)`).
    public func offset(_ offset: AtomicGraphics.CGSize.PlatformValue) -> _VisualEffectChain {
        adding(.offset(.init(platformValue: offset)))
    }

    /// Moves what is drawn by `x` and `y` (`SwiftUI.VisualEffect.offset(x:y:)`).
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> _VisualEffectChain {
        adding(.offset(.init(width: Double(x), height: Double(y))))
    }

    /// Draws with `opacity` (`SwiftUI.VisualEffect.opacity(_:)`).
    public func opacity(_ opacity: Double) -> _VisualEffectChain {
        adding(.opacity(min(max(opacity, 0), 1)))
    }

    /// Scales what is drawn about `anchor` (`SwiftUI.VisualEffect.scaleEffect(_:anchor:)`).
    public func scaleEffect(_ scale: AtomicGraphics.CGSize.PlatformValue, anchor: UnitPoint = .center) -> _VisualEffectChain {
        adding(.scale(.init(platformValue: scale), anchor))
    }

    /// Scales what is drawn by `scale` about `anchor`.
    public func scaleEffect(_ scale: CGFloat, anchor: UnitPoint = .center) -> _VisualEffectChain {
        adding(.scale(.init(width: Double(scale), height: Double(scale)), anchor))
    }

    /// Scales what is drawn by `x` and `y` about `anchor`.
    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> _VisualEffectChain {
        adding(.scale(.init(width: Double(x), height: Double(y)), anchor))
    }

    /// Turns what is drawn by `angle` about `anchor` (`SwiftUI.VisualEffect.rotationEffect(_:anchor:)`).
    public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> _VisualEffectChain {
        adding(.rotation(angle.radians, anchor))
    }

    /// Blurs what is drawn (`SwiftUI.VisualEffect.blur(radius:opaque:)`).
    public func blur(radius: CGFloat, opaque: Bool = false) -> _VisualEffectChain {
        adding(.blur(Double(radius), opaque: opaque))
    }

    /// Brightens what is drawn by `amount` (`SwiftUI.VisualEffect.brightness(_:)`).
    public func brightness(_ amount: Double) -> _VisualEffectChain { adding(.content(.beginColorMatrix(.brightness(amount)))) }

    /// Spreads the colors of what is drawn away from the middle gray.
    public func contrast(_ amount: Double) -> _VisualEffectChain { adding(.content(.beginColorMatrix(.contrast(amount)))) }

    /// Takes color away from what is drawn.
    public func grayscale(_ amount: Double) -> _VisualEffectChain { adding(.content(.beginColorMatrix(.grayscale(amount)))) }

    /// Sets how colorful what is drawn is.
    public func saturation(_ amount: Double) -> _VisualEffectChain { adding(.content(.beginColorMatrix(.saturation(amount)))) }

    /// Turns the hues of what is drawn.
    public func hueRotation(_ angle: Angle) -> _VisualEffectChain {
        adding(.content(.beginColorMatrix(.hueRotation(angle.radians))))
    }

    /// Mixes what is drawn with what is behind it by `blendMode`.
    public func blendMode(_ blendMode: BlendMode) -> _VisualEffectChain { adding(.content(.beginBlend(blendMode.rendered))) }

    /// Turns what is drawn in space (`SwiftUI.VisualEffect.rotation3DEffect(_:axis:anchor:anchorZ:perspective:)`).
    public func rotation3DEffect(
        _ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center,
        anchorZ: CGFloat = 0, perspective: CGFloat = 1
    ) -> _VisualEffectChain {
        adding(.rotation3D(_Rotation3DEffect(angle: angle, axis: axis, anchor: anchor, anchorZ: anchorZ, perspective: perspective)))
    }

    /// Transforms what is drawn, in the coordinates of the view (`SwiftUI.VisualEffect.transformEffect(_:)`).
    public func transformEffect(_ transform: ProjectionTransform) -> _VisualEffectChain { adding(.transform(transform)) }
}

nonisolated extension View {
    /// Applies the effect that `effect` makes from where and how big the view is drawn
    /// (`SwiftUI.View.visualEffect(_:)`). It changes what is drawn, not the layout.
    nonisolated public func visualEffect(
        _ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect
    ) -> some View {
        modifier(_VisualEffectModifier(effect: effect))
    }
}

struct _VisualEffectModifier<Effect: VisualEffect>: _RemoveGlobalActorIsolation, ViewModifier {
    let effect: @Sendable (EmptyVisualEffect, GeometryProxy) -> Effect

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value, environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            let identity = displayIdentity(value.id)
            let make = value.value.effect
            return child.redrawing { frame in
                let proxy = GeometryProxy(placement: GeometryPlacement(drawing: frame))
                let steps = (make(EmptyVisualEffect(), proxy) as? any _VisualEffectSteps)?._steps ?? []
                return Self.apply(steps, to: child.drawingEverything(), in: frame, identity: identity,
                                  environment: environment)
            }
        }
        return outputs
    }

    /// The items of `child` drawn in `frame` with `steps`, the first step outermost.
    static func apply(_ steps: [_VisualEffectStep], to child: LayoutEngineBox, in frame: LayoutRect,
                              identity: UInt32, environment: Attribute<EnvironmentValues>) -> [DisplayListItem] {
        var area = frame
        var opening: [DisplayListContent] = []
        for step in steps {
            switch step {
            case .offset(let offset):
                area = LayoutRect(x: area.origin.x + offset.width, y: area.origin.y + offset.height,
                                  width: area.width, height: area.height)
            case .opacity(let opacity):
                opening.append(.beginOpacity(opacity))
            case let .scale(scale, anchor):
                var transform = _ViewTransform()
                (transform.scaleX, transform.scaleY) = (scale.width, scale.height)
                (transform.anchorX, transform.anchorY) = (anchor.x, anchor.y)
                opening.append(.beginTransform(transform))
            case let .rotation(angle, anchor):
                var transform = _ViewTransform()
                transform.angle = angle
                (transform.anchorX, transform.anchorY) = (anchor.x, anchor.y)
                opening.append(.beginTransform(transform))
            case let .blur(radius, opaque):
                opening.append(.beginBlur(radius: radius, isOpaque: opaque))
            case .content(let content):
                opening.append(content)
            case .shader:
                if let content = step.shaderContent(in: environment.value) { opening.append(content) }
            case .rotation3D(let rotation):
                var transform = _ViewTransform()
                transform.projective = rotation.effectValue(size: .init(width: area.width, height: area.height))
                opening.append(.beginTransform(transform))
            case .transform(let matrix):
                var transform = _ViewTransform()
                transform.projective = matrix
                opening.append(.beginTransform(transform))
            }
        }
        func marker(_ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(frame: area.origin, size: area.size, version: DisplayVersion(value: 1), identity: identity,
                            payload: 7, content: content)
        }
        return opening.map(marker) + child.items(in: area) + opening.map { _ in marker(.endEffect) }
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
    public struct Tree<Root: _VariadicView_Root, Content>: _RemoveGlobalActorIsolation, View {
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
@MainActor @preconcurrency public protocol _VariadicView_ViewRoot: _VariadicView_Root {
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

nonisolated extension _VariadicView_ViewRoot {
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

nonisolated extension _VariadicView_ViewRoot where Self.Body == Never {
    @MainActor @preconcurrency
    public func body(children: _VariadicView.Children) -> Never {
        fatalError("Primitive _VariadicView_ViewRoot cannot evaluate body directly")
    }
}

/// A unary variadic view root.
public protocol _VariadicView_UnaryViewRoot: _VariadicView_ViewRoot {}

/// A multi-child variadic view root.
public protocol _VariadicView_MultiViewRoot: _VariadicView_ViewRoot {}

/// A collection representing the children of a variadic view container.
public struct _VariadicView_Children: _RemoveGlobalActorIsolation, RandomAccessCollection, View {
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
