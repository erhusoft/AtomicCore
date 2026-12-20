import Foundation
import AtomicGraph

// MARK: - _EnvironmentKeyTransformModifier

/// A modifier that changes an environment value from the one set further out
/// (`SwiftUI._EnvironmentKeyTransformModifier`).
public struct _EnvironmentKeyTransformModifier<Value>: ViewModifier {
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var transform: (inout Value) -> Void

    public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, transform: @escaping (inout Value) -> Void) {
        self.keyPath = keyPath
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_EnvironmentKeyTransformModifier<Value>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let parentEnv = inputs.base.environment
        let modifierAttr = modifier.value
        let childEnvAttr = inputs.owner.apply {
            Attribute(
                ChildEnvironment(parent: parentEnv) { env in
                    let mod = modifierAttr.value
                    mod.transform(&env[keyPath: mod.keyPath])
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
        return body(_Graph(), childInputs)
    }
}

extension _EnvironmentKeyTransformModifier: @unchecked Sendable {}

extension View {
    /// Changes the environment value of `keyPath` that this view and its descendants read, starting from the value set
    /// further out (`SwiftUI.View.transformEnvironment(_:transform:)`).
    nonisolated public func transformEnvironment<V>(
        _ keyPath: WritableKeyPath<EnvironmentValues, V>,
        transform: @escaping (inout V) -> Void
    ) -> some View {
        modifier(_EnvironmentKeyTransformModifier(keyPath: keyPath, transform: transform))
    }
}

// MARK: - _EnvironmentBackgroundStyleModifier

/// An internal view modifier applying background styling from environment values: it draws the environment's
/// background style behind the content, or the window's color when there is none.
public struct _EnvironmentBackgroundStyleModifier: ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content.modifier(BackgroundFromEnvironment())
    }
}

/// Reads the background style where the background is drawn.
private struct BackgroundFromEnvironment: ViewModifier {
    @Environment(\.backgroundStyle) private var style
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        // Only plain colors can be drawn by shapes for now; another style falls back to the window's color.
        let window = scheme == .dark ? Color(white: 0.196) : Color(white: 0.925)
        return content.background(Rectangle().fill(style?.color ?? window))
    }
}

private struct BackgroundStyleKey: EnvironmentKey {
    static let defaultValue: AnyShapeStyle? = nil
}

extension EnvironmentValues {
    /// The style `background()` draws, set with `backgroundStyle(_:)` (`SwiftUI.EnvironmentValues.backgroundStyle`).
    public var backgroundStyle: AnyShapeStyle? {
        get { self[BackgroundStyleKey.self] }
        set { self[BackgroundStyleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style that `background()` draws for the views inside (`SwiftUI.View.backgroundStyle(_:)`).
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        environment(\.backgroundStyle, AnyShapeStyle(style))
    }

    /// Fills the area behind this view with `style` (`SwiftUI.View.background(_:ignoresSafeAreaEdges:)`).
    @_disfavoredOverload
    nonisolated public func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        background(Rectangle().fill(style).ignoresSafeArea(edges: edges))
    }

    /// Draws the environment's background style behind this view (`SwiftUI.View.background(ignoresSafeAreaEdges:)`).
    nonisolated public func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(_EnvironmentBackgroundStyleModifier())
    }
}

// MARK: - _FixedSizeLayout

/// An internal view modifier giving content its ideal size along specified dimensions.
public struct _FixedSizeLayout: ViewModifier, Equatable, Sendable {
    public var horizontal: Bool
    public var vertical: Bool

    public init(horizontal: Bool = true, vertical: Bool = true) {
        self.horizontal = horizontal
        self.vertical = vertical
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_FixedSizeLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let axes = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let fixed = axes.value
            // Along a fixed axis the child is asked for its ideal size, whatever its parent proposes.
            return LayoutEngineBox(priority: child.priority, measure: { proposal in
                child.size(ProposedLayoutSize(
                    width: fixed.horizontal ? nil : proposal.width,
                    height: fixed.vertical ? nil : proposal.height))
            }, draw: { frame in child.items(in: frame) })
        }
        return outputs
    }
}

// MARK: - _ForegroundColorModifier

/// An internal view modifier assigning foreground color styling.
public struct _ForegroundColorModifier: ViewModifier, Equatable, Sendable {
    public var color: Color?

    public init(color: Color?) {
        self.color = color
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ForegroundLayerColorMatrixEffect

/// An internal view modifier applying a color matrix to foreground layers.
public struct _ForegroundLayerColorMatrixEffect: ViewModifier, Equatable, Sendable {
    public var matrix: _ColorMatrix

    public init(matrix: _ColorMatrix) {
        self.matrix = matrix
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _EventDebugTriggers

/// An internal structure tracking event dispatch debug trigger options.
public struct _EventDebugTriggers: Equatable, Hashable, Sendable {
    public var flags: UInt32 = 0

    public init() {}

    public var enableHover: Bool {
        get { (flags & (1 << 0)) != 0 }
        set {
            if newValue {
                flags |= (1 << 0)
            } else {
                flags &= ~(1 << 0)
            }
        }
    }

    public var enableKeyboard: Bool {
        get { (flags & (1 << 1)) != 0 }
        set {
            if newValue {
                flags |= (1 << 1)
            } else {
                flags &= ~(1 << 1)
            }
        }
    }
}
