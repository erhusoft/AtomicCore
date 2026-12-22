import AtomicGraph

/// The explicit accessibility name attached to a drawing subtree.
@_spi(Host) public struct _AccessibilityName: Equatable {
    public let identity: UInt32
    public let label: String
}

/// What becomes of the elements within a view.
@_spi(Host) public enum _AccessibilityChildren {
    case separate
    /// They make one element, which says what they all say.
    case combined
    /// The view is one element that says only what it is told to.
    case replaced
}

private struct _AccessibilityPresentationModifier: ViewModifier {
    let label: String?
    let hidden: Bool
    let details: _AccessibilityDetails?
    let children: _AccessibilityChildren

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
            let identity = displayIdentity(source.id)
            return child.redrawing { frame in
                let items = child.items(in: frame)
                let label = value.label ?? (value.children == .separate ? nil : value.children == .replaced ? ""
                    : combinedLabel(of: items))
                let name = label.map { _AccessibilityName(identity: identity, label: $0) }
                return items.map { item in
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

/// What the elements among `items` say, one after another.
private func combinedLabel(of items: [DisplayListItem]) -> String {
    var labels: [String] = []
    var names: Set<UInt32> = []
    for item in items where !item.isHiddenFromAccessibility {
        if let name = item.accessibilityName {
            if names.insert(name.identity).inserted, !name.label.isEmpty { labels.append(name.label) }
        } else if case .text(let text, _, _, _, _, _, _, _, _)? = item.content, !text.isEmpty {
            labels.append(text)
        }
    }
    return labels.joined(separator: ", ")
}

extension View {
    /// Adds metadata for the platform accessibility tree.
    @_spi(Host) nonisolated public func _accessibilityPresentation(
        label: String?, hidden: Bool, details: _AccessibilityDetails? = nil, children: _AccessibilityChildren = .separate
    ) -> some View {
        modifier(_AccessibilityPresentationModifier(label: label, hidden: hidden, details: details, children: children))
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
