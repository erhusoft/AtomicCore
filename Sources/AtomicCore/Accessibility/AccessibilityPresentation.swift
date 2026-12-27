import AtomicGraph

/// What becomes of the elements within a view.
@_spi(Host) public enum _AccessibilityChildren: Sendable {
    /// What is said goes to each of them, or to an element for the view when there are none.
    case separate
    /// They make one element, which says what they all say and does what they do.
    case combined
    /// The view is one element that says only what it is told to.
    case replaced
    /// They are inside one of their own.
    case contained
}

/// Something said of a view to assistive technologies. In a display list it goes before the items of the view, which an
/// `accessibilityEnd` closes: nothing is worked out until it is asked for.
public final class _AccessibilityScope: Equatable, @unchecked Sendable {
    enum Label {
        case text(String)
        /// Made from the one the element has.
        case made((_ own: String) -> String)
    }

    let identity: UInt32
    let label: Label?
    let isHidden: Bool
    let details: _AccessibilityDetails
    let children: _AccessibilityChildren
    /// More things to ask of it, found when they are needed.
    var moreActions: (() -> [_AccessibilityAction])?
    /// What another view, that is not seen, draws in the frame of this one: its elements take the place of those within,
    /// or are inside the one they make.
    var others: ((LayoutRect) -> [DisplayListItem])?

    init(identity: UInt32, label: Label? = nil, isHidden: Bool = false, details: _AccessibilityDetails = .init(),
         children: _AccessibilityChildren = .separate) {
        self.identity = identity
        self.label = label
        self.isHidden = isHidden
        self.details = details
        self.children = children
    }

    public static func == (one: _AccessibilityScope, other: _AccessibilityScope) -> Bool { one === other }

    /// Whether it changes nothing.
    var isEmpty: Bool {
        label == nil && !isHidden && children == .separate && moreActions == nil && others == nil && details.isEmpty
    }

    /// The scope of something that is pressed, whose content is its label.
    static func press(_ region: HitRegion, as role: _AccessibilityRole = .button, isEnabled: Bool) -> _AccessibilityScope {
        var details = _AccessibilityDetails()
        details.role = role
        // One that is disabled still tells what it would do.
        details.actions = [_AccessibilityAction(.press) { _ = region._activateFromAccessibility() }]
        if !isEnabled { details.isDisabled = true }
        return _AccessibilityScope(identity: displayIdentity(region.id), details: details, children: .combined)
    }
}

extension [DisplayListItem] {
    /// These items with what `scope` says of them.
    func described(by scope: _AccessibilityScope, in frame: LayoutRect) -> [DisplayListItem] {
        if scope.isEmpty { return self }
        func marker(_ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1),
                            identity: scope.identity, payload: 4, content: content)
        }
        return [marker(.accessibility(scope))] + self + [marker(.accessibilityEnd)]
    }
}

private struct _AccessibilityPresentationModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let label: String?
    let hidden: Bool
    let details: _AccessibilityDetails?
    let children: _AccessibilityChildren
    /// Whether it goes on each of several views, which the container around places one by one.
    var isOnEach = false

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        func described(_ child: LayoutEngineBox) -> LayoutEngineBox {
            let value = source.value
            let scope = _AccessibilityScope(identity: displayIdentity(source.id), label: value.label.map { .text($0) },
                                            isHidden: value.hidden, details: value.details ?? .init(), children: value.children)
            return child.redrawing { child.items(in: $0).described(by: scope, in: $0) }
        }
        if source.value.isOnEach {
            wrapNode(&outputs, inputs: inputs) { child, _ in described(child) }
        } else {
            wrapNode(&outputs, in: inputs, described)
        }
        return outputs
    }
}

/// Says of a view what another one, that is not seen, says or does.
private struct _AccessibilityContentModifier<Other: View>: _RemoveGlobalActorIsolation, ViewModifier {
    enum Use {
        /// Its texts are the label. A `_ownAccessibilityLabel` in them stands for the one of the view.
        case label
        /// Its buttons are things to ask the view to do.
        case actions
        /// Its texts name something to ask the view to do.
        case action(() -> Void)
        /// Its elements are in the place of those of the view.
        case representation
        /// Its elements are inside the one of the view.
        case children
    }

    let use: Use
    let other: Other

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        let other = Other._makeView(view: modifier[\.other], inputs: inputs.arranged(nil))[LayoutOutputKey.self]
        wrapNode(&outputs, in: inputs) { child in
            let hidden = childEngine(other)
            func nodes() -> [_AccessibilityNode] {
                _AccessibilityTree(hidden.items(in: LayoutRect(size: hidden.size(.unspecified)))).nodes
            }
            func text(_ own: String = "") -> String {
                // The images beside its texts are not read.
                let nodes = nodes(), texts = nodes.filter { $0.role != .image }
                return (texts.isEmpty ? nodes : texts).map { $0.spoken.replacing(_ownAccessibilityLabel, with: own) }.filter { !$0.isEmpty }.joined(separator: ", ")
            }
            let identity = displayIdentity(source.id)
            let scope: _AccessibilityScope
            switch source.value.use {
            case .label:
                scope = _AccessibilityScope(identity: identity, label: .made(text))
            case .actions:
                scope = _AccessibilityScope(identity: identity)
                scope.moreActions = {
                    nodes().flatMap(\.withDescendants).compactMap { node in
                        node.details.actions.last { $0.kind == .press }.map { _AccessibilityAction(name: node.spoken, handler: $0.handler) }
                    }
                }
            case let .action(handler):
                scope = _AccessibilityScope(identity: identity)
                scope.moreActions = { [_AccessibilityAction(name: text(), handler: handler)] }
            case .representation, .children:
                if case .children = source.value.use {
                    scope = _AccessibilityScope(identity: identity, children: .contained)
                } else {
                    scope = _AccessibilityScope(identity: identity)
                }
                scope.others = { frame in
                    // Its texts are read whole, however small the view it is for is.
                    let ideal = hidden.size(.unspecified)
                    let size = hidden.size(ProposedLayoutSize(width: max(frame.width, ideal.width),
                                                              height: max(frame.height, ideal.height)))
                    return hidden.items(in: LayoutRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                                                       width: size.width, height: size.height))
                }
            }
            return child.redrawing { child.items(in: $0).described(by: scope, in: $0) }
        }
        return outputs
    }
}

/// A text that, in the label a view gives another, stands for the one it has.
@_spi(Host) public let _ownAccessibilityLabel = "\u{F0A7A}"

nonisolated extension View {
    /// Adds metadata for the platform accessibility tree.
    @_spi(Host) nonisolated public func _accessibilityPresentation(
        label: String?, hidden: Bool, details: _AccessibilityDetails? = nil, children: _AccessibilityChildren = .separate
    ) -> some View {
        modifier(_AccessibilityPresentationModifier(label: label, hidden: hidden, details: details, children: children))
    }

    /// Says what the view is, and what `change` adds.
    @_spi(Host) nonisolated public func _accessibility(
        _ role: _AccessibilityRole? = nil, label: String? = nil, children: _AccessibilityChildren = .separate,
        _ change: (inout _AccessibilityDetails) -> Void = { _ in }
    ) -> some View {
        var details = _AccessibilityDetails()
        details.role = role
        change(&details)
        return _accessibilityPresentation(label: label, hidden: false, details: details, children: children)
    }

    /// Says what each of these views is, when there are several, as a section's header says it is one.
    @_spi(Host) nonisolated public func _accessibilityOfEach(_ role: _AccessibilityRole) -> some View {
        var details = _AccessibilityDetails()
        details.role = role
        return modifier(_AccessibilityPresentationModifier(label: nil, hidden: false, details: details, children: .separate,
                                                           isOnEach: true))
    }

    /// Takes the label of the view from the texts of another one.
    @_spi(Host) nonisolated public func _accessibilityLabel<V: View>(from other: V) -> some View {
        modifier(_AccessibilityContentModifier(use: .label, other: other))
    }

    /// Offers what the buttons of another view do.
    @_spi(Host) nonisolated public func _accessibilityActions<V: View>(from other: V) -> some View {
        modifier(_AccessibilityContentModifier(use: .actions, other: other))
    }

    /// Offers something named by the texts of another view.
    @_spi(Host) nonisolated public func _accessibilityAction<V: View>(named other: V, _ handler: @escaping () -> Void) -> some View {
        modifier(_AccessibilityContentModifier(use: .action(handler), other: other))
    }

    /// Presents the elements of another view instead of the ones of this one.
    @_spi(Host) nonisolated public func _accessibilityRepresentation<V: View>(_ other: V) -> some View {
        modifier(_AccessibilityContentModifier(use: .representation, other: other))
    }

    /// Puts the elements of another view inside the one of this one.
    @_spi(Host) nonisolated public func _accessibilityChildren<V: View>(_ other: V) -> some View {
        modifier(_AccessibilityContentModifier(use: .children, other: other))
    }
}

extension HitRegion {
    /// Runs the same action as a press through the graph's update transaction.
    @_spi(Host) public func _activateFromAccessibility() -> Bool {
        guard kind == .press || kind == .option else { return false }
        Update.begin()
        action()
        Update.end()
        return true
    }
}
