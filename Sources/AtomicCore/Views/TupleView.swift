import AtomicGraph

public typealias AGGraph = Graph

/// Internal protocol for types that can unpack their child views and aggregate their graph outputs.
public protocol _TupleViewElementProtocol {
    /// Builds every element, reading the current tuple through `source` so that elements follow its changes.
    func _makeElementViewOutputs(source: @escaping () -> Any, inputs: _ViewInputs) -> _ViewOutputs
}

/// A view created from a tuple of view values (`SwiftUI.TupleView` in Apple's SwiftUICore).
@frozen public struct TupleView<T>: _RemoveGlobalActorIsolation, View {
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
        let source = view.value
        return source.value.makeElements(source: { source.value }, inputs: inputs)
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<TupleView<T>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

// MARK: - Elements

/// One element of a tuple, read from the tuple's current value.
private struct TupleElementRule<Element>: Rule {
    let element: () -> Element

    var value: Element { element() }
}

private func _makeElement<V: View>(_ inputs: _ViewInputs, _ element: @escaping () -> V) -> _ViewOutputs {
    let input = inputs.owner.apply { Attribute(TupleElementRule(element: element)) }
    return V._makeView(view: _GraphValue(value: input), inputs: inputs)
}

private func _makeElement<V: View, T>(
    like _: V,
    at index: Int,
    field: StoredField?,
    of source: @escaping () -> TupleView<T>,
    inputs: _ViewInputs
) -> _ViewOutputs {
    if let field, field.type == V.self {
        // Read in place: the elements are read each time that the tuple changes.
        return _makeElement(inputs) { () -> V in
            withUnsafePointer(to: source().value) { tuple in
                (UnsafeRawPointer(tuple) + field.offset).assumingMemoryBound(to: V.self).pointee
            }
        }
    }
    return _makeElement(inputs) { () -> V in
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

extension TupleView: _TupleViewElementProtocol {
    public func _makeElementViewOutputs(source: @escaping () -> Any, inputs: _ViewInputs) -> _ViewOutputs {
        makeElements(source: {
            guard let tuple = source() as? TupleView<T> else {
                preconditionFailure("the type of a tuple cannot change")
            }
            return tuple
        }, inputs: inputs)
    }

    fileprivate func makeElements(source: @escaping () -> TupleView<T>, inputs: _ViewInputs) -> _ViewOutputs {
        let elements = tupleElements(of: self)
        let fields = storedFields(of: T.self) ?? []
        // Several views where one goes are in a column, and a spacer among them knows it.
        var inputs = inputs.arrangement == nil && elements.count > 1
            ? inputs.arranged(.column(spacing: { nil }, alignment: { .center })) : inputs
        if elements.count > 1 {
            inputs = inputs.listed()
            inputs.branch = nil
        }
        // Where any of the views may come and go, contiguous static views share one removal slot and varying views
        // reserve placeholders so branch sources precede items [O: AtomicUI/Probes, `closing`].
        let varies = elements.contains { ($0 as? any View).map { _viewVaries(type(of: $0)) } ?? false }
        let removalGroup = varies ? inputs.ensureRemovalGroup() : nil
        let parentBox = inputs.initialVaryingBox
        if parentBox == nil { removalGroup?.beginTupleMount() }
        var staticRunInputs: ViewInputs?
        let parts = elements.enumerated().compactMap { index, element in
            (element as? any View).map { view in
                let elementVaries = _viewVaries(type(of: view))
                let elementInputs: ViewInputs
                if varies {
                    if elementVaries {
                        staticRunInputs = nil
                        var varyingInputs = inputs
                        if let removalGroup {
                            varyingInputs.initialVaryingBox = removalGroup.reserveInitialVarying(in: parentBox)
                        }
                        elementInputs = varyingInputs
                    } else if let existing = staticRunInputs {
                        elementInputs = existing
                    } else {
                        let slot = removalGroup != nil ? RemovalSlot() : nil
                        if let slot { removalGroup?.addInitialStatic(slot, in: parentBox) }
                        let fresh = inputs.asElement(removalSlot: slot)
                        staticRunInputs = fresh
                        elementInputs = fresh
                    }
                } else {
                    elementInputs = inputs
                }
                if !elementVaries { elementInputs.noteElement() }
                return _makeElement(like: view, at: index, field: fields.count == elements.count ? fields[index] : nil,
                                    of: source, inputs: elementInputs)
            }
        }
        return arrangeOutputs({ parts }, as: inputs.arrangement, inputs: inputs, areFixed: true)
    }
}
