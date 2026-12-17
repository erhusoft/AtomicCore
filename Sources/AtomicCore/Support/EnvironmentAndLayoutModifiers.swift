import Foundation

// MARK: - _EnvironmentKeyTransformModifier

/// An internal view modifier transforming an environment value via key path.
public struct _EnvironmentKeyTransformModifier<KeyPath, Value>: ViewModifier {
    public var keyPath: KeyPath
    public var transform: @Sendable (Value) -> Value

    public init(keyPath: KeyPath, transform: @escaping @Sendable (Value) -> Value) {
        self.keyPath = keyPath
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _EnvironmentKeyTransformModifier: @unchecked Sendable {}

// MARK: - _EnvironmentBackgroundStyleModifier

/// An internal view modifier applying background styling from environment values.
public struct _EnvironmentBackgroundStyleModifier: ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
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
