import AtomicGraph

public typealias AGGraph = Graph

/// Internal protocol for types that can unpack their child views and aggregate their graph outputs.
public protocol _TupleViewElementProtocol {
    /// The number of views in the tuple.
    var _elementCount: Int { get }

    /// Builds every element, reading the current tuple through `source` so that elements follow its changes.
    /// - Parameter horizontalSpacing: The gap between elements laid out side by side, or `nil` to stack them.
    func _makeElementViewOutputs(
        source: @escaping () -> Any,
        horizontalSpacing: (() -> Double)?,
        inputs: _ViewInputs
    ) -> _ViewOutputs
}

/// A view created from a tuple of view values (`SwiftUI.TupleView` in Apple's SwiftUICore).
@frozen public struct TupleView<T>: View {
    public var value: T

    @inlinable public init(_ value: T) {
        self.value = value
    }

    public typealias Body = Never

    public var body: Never {
        fatalError("TupleView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<TupleView<T>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        if let elementUnpacker = view.value.value as? _TupleViewElementProtocol {
            let source = view.value
            return elementUnpacker._makeElementViewOutputs(
                source: { source.value }, horizontalSpacing: nil, inputs: inputs)
        }
        return _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<TupleView<T>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

// MARK: - Tuple Conformances for View Pairs, Triples, etc.

/// One element of a tuple, read from the tuple's current value.
private struct TupleElementRule<Element>: Rule {
    let element: () -> Element

    var value: Element { element() }
}

private func _makeElement<V: View>(_ inputs: _ViewInputs, _ element: @escaping () -> V) -> _ViewOutputs {
    let input = inputs.owner.apply { Attribute(TupleElementRule(element: element)) }
    return V._makeView(view: _GraphValue(value: input), inputs: inputs)
}

private func _makeElement<V: View>(
    like _: V,
    at index: Int,
    of source: @escaping () -> Any,
    inputs: _ViewInputs
) -> _ViewOutputs {
    _makeElement(inputs) { () -> V in
        guard let view = tupleElements(of: source())[index] as? V else {
            preconditionFailure("the type of a tuple element cannot change")
        }
        return view
    }
}

private func tupleElements(of tupleView: Any) -> [Any] {
    guard let tuple = Mirror(reflecting: tupleView).children.first?.value else { return [] }
    return Mirror(reflecting: tuple).children.map(\.value)
}

extension TupleView: PartProducingTuple {
    func partOutputs(source: @escaping () -> Any, inputs: _ViewInputs) -> [_ViewOutputs] {
        tupleElements(of: self).enumerated().compactMap { index, element in
            (element as? any View).map { _makeElement(like: $0, at: index, of: source, inputs: inputs) }
        }
    }
}

extension TupleView: _TupleViewElementProtocol {
    public var _elementCount: Int { tupleElements(of: self).count }

    public func _makeElementViewOutputs(
        source: @escaping () -> Any,
        horizontalSpacing: (() -> Double)?,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        var combined: _ViewOutputs?
        for out in partOutputs(source: source, inputs: inputs) {
            guard let previous = combined else {
                combined = out
                continue
            }
            if let horizontalSpacing {
                combined = inputs.owner.apply {
                    _combineHorizontalViewOutputs(previous, out, spacing: horizontalSpacing, graph: inputs.owner.graph)
                }
            } else {
                combined = _combineViewOutputs(previous, out, owner: inputs.owner)
            }
        }
        return combined ?? _ViewOutputs()
    }
}

private func _combineViewOutputs(_ o1: _ViewOutputs, _ o2: _ViewOutputs, owner: Subgraph) -> _ViewOutputs {
    var combined = o1

    // Combine DisplayList outputs if both present
    if let dlAttr1 = o1[DisplayListOutputKey.self], let dlAttr2 = o2[DisplayListOutputKey.self] {
        combined[DisplayListOutputKey.self] = makeDisplayListOutput(in: owner) {
            dlAttr1.value.items + dlAttr2.value.items
        }
    } else if let dlAttr2 = o2[DisplayListOutputKey.self] {
        combined[DisplayListOutputKey.self] = dlAttr2
    }

    // Combine LayoutEngine if both present
    if let lAttr1 = o1[LayoutOutputKey.self], let lAttr2 = o2[LayoutOutputKey.self] {
        combined[LayoutOutputKey.self] = makeLayoutOutput(in: owner) {
            StackLayout.vertical(children: [lAttr1.value.engine, lAttr2.value.engine], spacing: 0.0)
        }
    } else if let lAttr2 = o2[LayoutOutputKey.self] {
        combined[LayoutOutputKey.self] = lAttr2
    }

    combined[PreferenceOutputKey.self] = combinePreferences([o1, o2], in: owner)

    return combined
}

/// Combines two horizontal sibling view outputs by offsetting the second sibling's display list by the first sibling's width.
public func _combineHorizontalViewOutputs(
    _ o1: _ViewOutputs,
    _ o2: _ViewOutputs,
    spacing: @escaping () -> Double,
    graph: Graph
) -> _ViewOutputs {
    var combined = o1
    let owner = Subgraph.current ?? graph.rootSubgraph
    let dl1 = o1[DisplayListOutputKey.self]
    let dl2 = o2[DisplayListOutputKey.self]
    let layout1 = o1[LayoutOutputKey.self]
    let layout2 = o2[LayoutOutputKey.self]

    combined[DisplayListOutputKey.self] = makeDisplayListOutput(in: owner) {
        var merged = dl1?.value.items ?? []
        // Width of the first sibling, from the bounding box of its items or its layout engine
        var width = merged.reduce(0) { max($0, $1.frame.x + max($1.size.width, 0)) }
        if let engine = layout1?.value.engine {
            width = max(width, engine.size(ProposedLayoutSize.unspecified).width)
        }
        let offset = width + spacing()
        for var item in dl2?.value.items ?? [] {
            item.frame.x += offset
            merged.append(item)
        }
        return merged
    }

    if let layout1, let layout2 {
        combined[LayoutOutputKey.self] = makeLayoutOutput(in: owner) {
            StackLayout.horizontal(children: [layout1.value.engine, layout2.value.engine], spacing: spacing())
        }
    } else if let layout2 {
        combined[LayoutOutputKey.self] = layout2
    }

    combined[PreferenceOutputKey.self] = combinePreferences([o1, o2], in: owner)

    return combined
}

extension TupleView {
    nonisolated public static func _makeView<C0: View, C1: View>(
        view: _GraphValue<TupleView<(C0, C1)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1) {
        let source = view.value
        return _makeTupleOutputs(
            { source.value.value.0 },
            { source.value.value.1 },
            inputs: inputs)
    }

    nonisolated public static func _makeView<C0: View, C1: View, C2: View>(
        view: _GraphValue<TupleView<(C0, C1, C2)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1, C2) {
        let source = view.value
        return _makeTupleOutputs(
            { source.value.value.0 },
            { source.value.value.1 },
            { source.value.value.2 },
            inputs: inputs)
    }

    nonisolated public static func _makeView<C0: View, C1: View, C2: View, C3: View>(
        view: _GraphValue<TupleView<(C0, C1, C2, C3)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1, C2, C3) {
        let source = view.value
        return _makeTupleOutputs(
            { source.value.value.0 },
            { source.value.value.1 },
            { source.value.value.2 },
            { source.value.value.3 },
            inputs: inputs)
    }

    nonisolated public static func _makeView<C0: View, C1: View, C2: View, C3: View, C4: View>(
        view: _GraphValue<TupleView<(C0, C1, C2, C3, C4)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1, C2, C3, C4) {
        let source = view.value
        return _makeTupleOutputs(
            { source.value.value.0 },
            { source.value.value.1 },
            { source.value.value.2 },
            { source.value.value.3 },
            { source.value.value.4 },
            inputs: inputs)
    }
}

extension TupleView {
    public static func _makeTupleOutputs<C0: View, C1: View, C2: View, C3: View, C4: View>(
        _ v0: @escaping () -> C0,
        _ v1: @escaping () -> C1,
        _ v2: @escaping () -> C2,
        _ v3: @escaping () -> C3,
        _ v4: @escaping () -> C4,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let out0123 = _makeTupleOutputs(v0, v1, v2, v3, inputs: inputs)
        return _combineViewOutputs(out0123, _makeElement(inputs, v4), owner: inputs.owner)
    }

    public static func _makeTupleOutputs<C0: View, C1: View>(
        _ v0: @escaping () -> C0,
        _ v1: @escaping () -> C1,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _combineViewOutputs(_makeElement(inputs, v0), _makeElement(inputs, v1), owner: inputs.owner)
    }

    public static func _makeTupleOutputs<C0: View, C1: View, C2: View>(
        _ v0: @escaping () -> C0,
        _ v1: @escaping () -> C1,
        _ v2: @escaping () -> C2,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let out0 = _makeElement(inputs, v0)
        let out1 = _makeElement(inputs, v1)
        let out01 = inputs.owner.apply { _combineHorizontalViewOutputs(out0, out1, spacing: { 0 }, graph: graph) }
        let out2 = _makeElement(inputs, v2)
        return inputs.owner.apply { _combineHorizontalViewOutputs(out01, out2, spacing: { 0 }, graph: graph) }
    }

    public static func _makeTupleOutputs<C0: View, C1: View, C2: View, C3: View>(
        _ v0: @escaping () -> C0,
        _ v1: @escaping () -> C1,
        _ v2: @escaping () -> C2,
        _ v3: @escaping () -> C3,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let out012 = _makeTupleOutputs(v0, v1, v2, inputs: inputs)
        return _combineViewOutputs(out012, _makeElement(inputs, v3), owner: inputs.owner)
    }
}
