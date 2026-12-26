import Foundation
import AtomicGraph

// MARK: - _EnvironmentKeyTransformModifier

/// A modifier that changes an environment value from the one set further out
/// (`SwiftUI._EnvironmentKeyTransformModifier`).
public struct _EnvironmentKeyTransformModifier<Value>: _RemoveGlobalActorIsolation, ViewModifier {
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

nonisolated extension View {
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
public struct _EnvironmentBackgroundStyleModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var ignoresSafeAreaEdges: Edge.Set

    public init(ignoresSafeAreaEdges: Edge.Set = .all) {
        self.ignoresSafeAreaEdges = ignoresSafeAreaEdges
    }

    public func body(content: Content) -> some View {
        content.modifier(BackgroundFromEnvironment(edges: ignoresSafeAreaEdges))
    }
}

/// Reads the background style where the background is drawn.
private struct BackgroundFromEnvironment: _RemoveGlobalActorIsolation, ViewModifier {
    let edges: Edge.Set

    func body(content: Content) -> some View {
        content.background(Rectangle().fill(BackgroundStyle()).ignoresSafeArea(edges: edges))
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

nonisolated extension View {
    /// Sets the style that `background()` draws for the views inside (`SwiftUI.View.backgroundStyle(_:)`).
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        environment(\.backgroundStyle, AnyShapeStyle(style))
    }

    /// Fills the area behind this view with `style` (`SwiftUI.View.background(_:ignoresSafeAreaEdges:)`).
    @_disfavoredOverload
    nonisolated public func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(_BackgroundMaterialModifier(style: style))
            .background(Rectangle().fill(style).ignoresSafeArea(edges: edges))
    }

    /// Draws the environment's background style behind this view (`SwiftUI.View.background(ignoresSafeAreaEdges:)`).
    nonisolated public func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(_EnvironmentBackgroundStyleModifier(ignoresSafeAreaEdges: edges))
    }
}

// MARK: - _FixedSizeLayout

/// An internal view modifier giving content its ideal size along specified dimensions.
public struct _FixedSizeLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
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
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let fixed = axes.value
            // Along a fixed axis the child is asked for its ideal size, whatever its parent proposes.
            return LayoutEngineBox(measure: { proposal in
                child.size(ProposedLayoutSize(
                    width: fixed.horizontal ? nil : proposal.width,
                    height: fixed.vertical ? nil : proposal.height))
            }, draw: { frame in child.items(in: frame) })
        }
        return outputs
    }
}

// MARK: - _LabelHeightLayout

/// Offers the label of a control the height of the control, however much there is: its texts take one line.
@_spi(Host) public struct _LabelHeightLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    let height: Double

    public init(_ height: Double) { self.height = height }

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_LabelHeightLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let label = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let height = CGFloat(label.value.height)
            return LayoutEngineBox(priority: child.priority, measure: {
                child.size(ProposedLayoutSize(width: $0.width, height: height))
            }, draw: { child.items(in: $0) })
        }
        return outputs
    }
}

// MARK: - _PushButtonLabelLayout

/// Puts the label of a push button of the Mac in its bezel, and says how large the bezel is.
///
/// The bezel has one height for each size of controls, and the text of its label one place in it. It grows for a label
/// that does not fit, which goes then in the middle [O, measured with labels of texts, symbols, and shapes].
@_spi(Host) public struct _PushButtonLabelLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    /// The least height of the bezel.
    let height: CGFloat
    /// The room at the sides of the label, and above and below it.
    let padding: CGSize
    /// From the top of the bezel to the baseline of a text that fits in it.
    let baseline: CGFloat
    /// The room at the sides of a text that does not fit, and the least height of the bezel around it.
    let tallPadding: CGFloat, tallHeight: CGFloat

    public init(height: CGFloat, padding: CGSize, baseline: CGFloat, tallPadding: CGFloat, tallHeight: CGFloat) {
        self.height = height
        self.padding = padding
        self.baseline = baseline
        self.tallPadding = tallPadding
        self.tallHeight = tallHeight
    }

    public func body(content: Content) -> some View { content }

    nonisolated private func isTall(_ label: CGSize) -> Bool { label.height > height - 2 * padding.height }

    /// The size of the bezel around a label of `size`, whose text has its first baseline at `text`, and the place of
    /// the label's top.
    nonisolated private func arranged(_ size: CGSize, text: CGFloat?) -> (bezel: CGSize, y: CGFloat) {
        let isTall = isTall(size)
        var bezel = CGSize(width: size.width + 2 * (isTall && text != nil ? tallPadding : padding.width),
                           height: isTall ? size.height + 2 * padding.height : height)
        if isTall, text != nil { bezel.height = max(bezel.height, tallHeight) }
        if !isTall, let text { return (bezel, baseline - text) }
        let y = (bezel.height - size.height) / 2
        return (bezel, text == nil ? y : y.rounded(.down))
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PushButtonLabelLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let layout = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let rule = layout.value
            let first = VerticalAlignment.firstTextBaseline.guide, last = VerticalAlignment.lastTextBaseline.guide
            func text(_ size: CGSize, _ key: GuideKey) -> CGFloat? {
                child.dimensions(size).explicitValue(key).map { CGFloat($0) }
            }
            /// The size of the label in a bezel that may be `width` wide.
            func size(in width: CGFloat?) -> CGSize {
                func size(padding: CGFloat) -> CGSize {
                    child.size(ProposedLayoutSize(width: width.map { max(0, $0 - 2 * padding) },
                                                  height: rule.height - 2 * rule.padding.height))
                }
                let usual = size(padding: rule.padding.width)
                guard width != nil, rule.tallPadding != rule.padding.width, rule.isTall(usual),
                      text(usual, first) != nil else { return usual }
                return size(padding: rule.tallPadding)
            }
            /// The label in its bezel.
            func label(in bezel: CGSize) -> CGRect {
                let room = size(in: bezel.width)
                let y = rule.arranged(room, text: text(room, first)).y
                return CGRect(x: (bezel.width - room.width) / 2, y: y, width: room.width, height: room.height)
            }
            let node = LayoutEngineBox(priority: child.priority, measure: {
                let size = size(in: $0.width)
                return rule.arranged(size, text: text(size, first)).bezel
            }, draw: {
                let label = label(in: $0.size)
                return child.items(in: label.offsetBy(dx: $0.minX, dy: $0.minY))
            })
            for key in [first, last] {
                node.alignmentGuides[key] = { bezel in
                    let label = label(in: CGSize(width: bezel.width, height: bezel.height))
                    // Without a text, where the one of a button of that height would be.
                    guard let text = text(label.size, key) else {
                        return (bezel.height / 2 + rule.baseline - rule.height / 2).rounded(.down)
                    }
                    return label.minY + text
                }
            }
            return node
        }
        return outputs
    }
}

// MARK: - _ForegroundColorModifier

/// An internal view modifier assigning foreground color styling.
public struct _ForegroundColorModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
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
public struct _ForegroundLayerColorMatrixEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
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
