import SwiftAttributeGraph

public typealias AGGraph = Graph

/// Internal protocol for types that can unpack their child views and aggregate their graph outputs.
public protocol _TupleViewElementProtocol {
    func _makeElementViewOutputs(inputs: _ViewInputs) -> _ViewOutputs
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
        let tupleVal = inputs.owner.graph.value(of: view.value)
        if let elementUnpacker = tupleVal as? _TupleViewElementProtocol {
            return elementUnpacker._makeElementViewOutputs(inputs: inputs)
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

extension TupleView {
    public func _unpackOutputs(inputs: _ViewInputs) -> _ViewOutputs {
        let mirror = Mirror(reflecting: value)
        let views = mirror.children.compactMap { $0.value as? any View }
        guard !views.isEmpty else { return _ViewOutputs() }

        var currentOutputs: _ViewOutputs?
        let graph = inputs.owner.graph

        for v in views {
            let out = _makeDynamicView(v, inputs: inputs)
            if let prev = currentOutputs {
                currentOutputs = _combineViewOutputs(prev, out, graph: graph)
            } else {
                currentOutputs = out
            }
        }
        return currentOutputs ?? _ViewOutputs()
    }
}

private func _makeDynamicView<V: View>(_ view: V, inputs: _ViewInputs) -> _ViewOutputs {
    let graph = inputs.owner.graph
    let input = graph.makeInput(view, comparison: .comparison(.equatableUnlessPOD))
    return V._makeView(view: _GraphValue(value: input), inputs: inputs)
}

extension TupleView: _TupleViewElementProtocol {
    public func _makeElementViewOutputs(inputs: _ViewInputs) -> _ViewOutputs {
        _unpackOutputs(inputs: inputs)
    }
}

private func _combineViewOutputs(_ o1: _ViewOutputs, _ o2: _ViewOutputs, graph: Graph) -> _ViewOutputs {
    var combined = o1

    // Combine DisplayList outputs if both present
    if let dlAttr1 = o1[DisplayListOutputKey.self], let dlAttr2 = o2[DisplayListOutputKey.self] {
        let dl1: DisplayList = graph.value(of: dlAttr1)
        let dl2: DisplayList = graph.value(of: dlAttr2)
        var mergedItems = dl1.items
        mergedItems.append(contentsOf: dl2.items)
        combined[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: mergedItems))
    } else if let dlAttr2 = o2[DisplayListOutputKey.self] {
        combined[DisplayListOutputKey.self] = dlAttr2
    }

    // Combine LayoutEngine if both present
    if let lAttr1 = o1[LayoutOutputKey.self], let lAttr2 = o2[LayoutOutputKey.self] {
        let engine1 = graph.value(of: lAttr1).engine
        let engine2 = graph.value(of: lAttr2).engine
        let combinedEngine = StackLayout.vertical(children: [engine1, engine2], spacing: 0.0)
        combined[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: combinedEngine, generation: 1))
    } else if let lAttr2 = o2[LayoutOutputKey.self] {
        combined[LayoutOutputKey.self] = lAttr2
    }

    return combined
}

/// Combines two horizontal sibling view outputs by offsetting the second sibling's display list by the first sibling's width.
public func _combineHorizontalViewOutputs(_ o1: _ViewOutputs, _ o2: _ViewOutputs, spacing: Double, graph: Graph) -> _ViewOutputs {
    var combined = o1
    let dl1: DisplayList? = o1[DisplayListOutputKey.self].map { graph.value(of: $0) }
    let dl2: DisplayList? = o2[DisplayListOutputKey.self].map { graph.value(of: $0) }
    
    // Calculate width of the first sibling by bounding box of its items or layout engine
    var width1: Double = 0
    if let dl1 {
        for item in dl1.items {
            let itemEnd = item.frame.x + max(item.size.width, 0)
            width1 = max(width1, itemEnd)
        }
    }
    if let engine1 = o1[LayoutOutputKey.self].map({ graph.value(of: $0).engine }) {
        let sz = engine1.size(ProposedLayoutSize.unspecified)
        width1 = max(width1, sz.width)
    }

    let offsetX = width1 + spacing
    var mergedItems: [DisplayListItem] = dl1?.items ?? []
    if let dl2 {
        for var item in dl2.items {
            item.frame.x += offsetX
            mergedItems.append(item)
        }
    }
    combined[DisplayListOutputKey.self] = graph.makeInput(DisplayList(items: mergedItems))

    if let lAttr1 = o1[LayoutOutputKey.self], let lAttr2 = o2[LayoutOutputKey.self] {
        let engine1 = graph.value(of: lAttr1).engine
        let engine2 = graph.value(of: lAttr2).engine
        let combinedEngine = StackLayout.horizontal(children: [engine1, engine2], spacing: spacing)
        combined[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: combinedEngine, generation: 1))
    } else if let lAttr2 = o2[LayoutOutputKey.self] {
        combined[LayoutOutputKey.self] = lAttr2
    }

    return combined
}

extension TupleView {
    nonisolated public static func _makeView<C0: View, C1: View>(
        view: _GraphValue<TupleView<(C0, C1)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1) {
        let tupleVal = inputs.owner.graph.value(of: view.value)
        return _makeTupleOutputs(tupleVal.value.0, tupleVal.value.1, inputs: inputs)
    }

    nonisolated public static func _makeView<C0: View, C1: View, C2: View>(
        view: _GraphValue<TupleView<(C0, C1, C2)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1, C2) {
        let tupleVal = inputs.owner.graph.value(of: view.value)
        return _makeTupleOutputs(tupleVal.value.0, tupleVal.value.1, tupleVal.value.2, inputs: inputs)
    }

    nonisolated public static func _makeView<C0: View, C1: View, C2: View, C3: View>(
        view: _GraphValue<TupleView<(C0, C1, C2, C3)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1, C2, C3) {
        let tupleVal = inputs.owner.graph.value(of: view.value)
        return _makeTupleOutputs(tupleVal.value.0, tupleVal.value.1, tupleVal.value.2, tupleVal.value.3, inputs: inputs)
    }

    nonisolated public static func _makeView<C0: View, C1: View, C2: View, C3: View, C4: View>(
        view: _GraphValue<TupleView<(C0, C1, C2, C3, C4)>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where T == (C0, C1, C2, C3, C4) {
        let tupleVal = inputs.owner.graph.value(of: view.value)
        return _makeTupleOutputs(tupleVal.value.0, tupleVal.value.1, tupleVal.value.2, tupleVal.value.3, tupleVal.value.4, inputs: inputs)
    }
}

extension TupleView {
    public static func _makeTupleOutputs<C0: View, C1: View, C2: View, C3: View, C4: View>(
        _ v0: C0,
        _ v1: C1,
        _ v2: C2,
        _ v3: C3,
        _ v4: C4,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let out0123 = _makeTupleOutputs(v0, v1, v2, v3, inputs: inputs)

        let in4 = graph.makeInput(v4, comparison: .comparison(.equatableUnlessPOD))
        let out4 = C4._makeView(view: _GraphValue(value: in4), inputs: inputs)

        return _combineViewOutputs(out0123, out4, graph: graph)
    }
    public static func _makeTupleOutputs<C0: View, C1: View>(
        _ v0: C0,
        _ v1: C1,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let in0 = graph.makeInput(v0, comparison: .comparison(.equatableUnlessPOD))
        let out0 = C0._makeView(view: _GraphValue(value: in0), inputs: inputs)

        let in1 = graph.makeInput(v1, comparison: .comparison(.equatableUnlessPOD))
        let out1 = C1._makeView(view: _GraphValue(value: in1), inputs: inputs)

        return _combineViewOutputs(out0, out1, graph: graph)
    }

    public static func _makeTupleOutputs<C0: View, C1: View, C2: View>(
        _ v0: C0,
        _ v1: C1,
        _ v2: C2,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let in0 = graph.makeInput(v0, comparison: .comparison(.equatableUnlessPOD))
        let out0 = C0._makeView(view: _GraphValue(value: in0), inputs: inputs)

        let in1 = graph.makeInput(v1, comparison: .comparison(.equatableUnlessPOD))
        let out1 = C1._makeView(view: _GraphValue(value: in1), inputs: inputs)
        let out01 = _combineHorizontalViewOutputs(out0, out1, spacing: 0.0, graph: graph)

        let in2 = graph.makeInput(v2, comparison: .comparison(.equatableUnlessPOD))
        let out2 = C2._makeView(view: _GraphValue(value: in2), inputs: inputs)

        return _combineHorizontalViewOutputs(out01, out2, spacing: 0.0, graph: graph)
    }

    public static func _makeTupleOutputs<C0: View, C1: View, C2: View, C3: View>(
        _ v0: C0,
        _ v1: C1,
        _ v2: C2,
        _ v3: C3,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let out012 = _makeTupleOutputs(v0, v1, v2, inputs: inputs)

        let in3 = graph.makeInput(v3, comparison: .comparison(.equatableUnlessPOD))
        let out3 = C3._makeView(view: _GraphValue(value: in3), inputs: inputs)

        return _combineViewOutputs(out012, out3, graph: graph)
    }
}
