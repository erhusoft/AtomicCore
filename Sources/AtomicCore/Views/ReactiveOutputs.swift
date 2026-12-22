import AtomicGraph

/// Publishes a display list that is rebuilt when what `items` read changes.
///
/// Items compare only their identity and version, so an item that draws something different from the previous
/// evaluation gets a new version; otherwise the change would be cut off before reaching its readers.
private struct DisplayListOutputRule: StatefulRule {
    typealias Value = DisplayList

    let items: () -> [DisplayListItem]
    var lastVersion = 1

    mutating func updateValue() {
        var next = items()
        if hasValue {
            let items = value.items
            // Most changes leave the items in the same order.
            lazy var previous = Dictionary(items.map { ($0.identity, $0) }, uniquingKeysWith: { first, _ in first })
            for index in next.indices {
                let identity = next[index].identity
                let old = items.indices.contains(index) && items[index].identity == identity
                    ? items[index] : previous[identity]
                if let old, old.drawsTheSame(as: next[index]) {
                    next[index].version = old.version
                } else {
                    lastVersion += 1
                    next[index].version = DisplayVersion(value: lastVersion)
                }
            }
        }
        value = DisplayList(items: next)
    }
}

private extension DisplayListItem {
    func drawsTheSame(as other: DisplayListItem) -> Bool {
        frame == other.frame && size == other.size && payload == other.payload && hasSameContent(as: other)
    }
}

/// Publishes a layout computer with a new engine each time what `engine` reads changes.
private struct LayoutOutputRule: Rule {
    let engine: () -> LayoutEngineBox

    var value: LayoutComputer {
        LayoutComputer(engine: engine(), generation: 1)
    }
}

/// The display list output of a view, following the attributes that `items` reads.
func makeDisplayListOutput(in owner: Subgraph, items: @escaping () -> [DisplayListItem]) -> Attribute<DisplayList> {
    owner.apply { Attribute(DisplayListOutputRule(items: items)) }
}

/// The layout output of a view, following the attributes that `engine` reads. The returned engine must capture the
/// values it measures with rather than read attributes while measuring.
func makeLayoutOutput(in owner: Subgraph, engine: @escaping () -> LayoutEngineBox) -> Attribute<LayoutComputer> {
    owner.apply { Attribute(LayoutOutputRule(engine: engine)) }
}

/// The child's current engine, or one of zero size when there is no child.
func childEngine(_ computer: Attribute<LayoutComputer>?) -> LayoutEngineBox {
    computer?.value.engine ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
}
