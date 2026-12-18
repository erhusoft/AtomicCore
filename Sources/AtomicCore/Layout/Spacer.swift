import AtomicGraph

/// A view that represents a flexible space along the axis of its containing stack (`SwiftUI.Spacer` [O, DISENO-FRONTERA §1.4]).
public struct Spacer: View, Equatable, Sendable {
    public typealias Body = Never

    /// The minimum length of this spacer along the stack's axis, or nil for default.
    public var minLength: Double?

    public init(minLength: Double? = nil) {
        self.minLength = minLength
    }

    public var body: Never {
        fatalError("Spacer.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Spacer>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        // It takes what the stack proposes along its axis, and never less than its minimum length.
        let horizontal: Bool?
        switch inputs.arrangement {
        case .row: horizontal = true
        case .column: horizontal = false
        // In a custom layout it takes what is proposed in both axes.
        case .custom(let adapter): horizontal = adapter.axis.map { $0 == .horizontal }
        case .gridRow, .grid, .layers, .cells, nil: return _ViewOutputs()
        }
        let spacer = view.value
        return makeNodeOutputs(in: inputs.owner) {
            let length = spacer.value.minLength ?? 8
            return LayoutEngineBox { proposal in
                guard let horizontal else {
                    return LayoutSize(width: max(length, proposal.width ?? length),
                                      height: max(length, proposal.height ?? length))
                }
                let taken = max(length, (horizontal ? proposal.width : proposal.height) ?? length)
                return LayoutSize(width: horizontal ? taken : 0, height: horizontal ? 0 : taken)
            }
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Spacer>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
