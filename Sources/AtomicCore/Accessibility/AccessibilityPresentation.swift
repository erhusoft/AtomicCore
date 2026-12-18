import AtomicGraph

/// The explicit accessibility name attached to a drawing subtree.
@_spi(Host) public struct _AccessibilityName: Equatable {
    public let identity: UInt32
    public let label: String
}

private struct _AccessibilityPresentationModifier: ViewModifier {
    let label: String?
    let hidden: Bool
    let details: _AccessibilityDetails?

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let value = source.value
            let name = value.label.map { _AccessibilityName(identity: displayIdentity(source.id), label: $0) }
            return child.redrawing { frame in
                child.items(in: frame).map { item in
                    var accessible = item
                    if let name { accessible.accessibilityName = name }
                    if let details = value.details, !details.isEmpty {
                        accessible.accessibilityDetails = details.applied(over: item.accessibilityDetails)
                    }
                    accessible.isHiddenFromAccessibility = value.hidden || item.isHiddenFromAccessibility
                    return accessible
                }
            }
        }
        return outputs
    }
}

extension View {
    /// Adds metadata for the platform accessibility tree.
    @_spi(Host) nonisolated public func _accessibilityPresentation(
        label: String?, hidden: Bool, details: _AccessibilityDetails? = nil
    ) -> some View {
        modifier(_AccessibilityPresentationModifier(label: label, hidden: hidden, details: details))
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
