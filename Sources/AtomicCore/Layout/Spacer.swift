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
        // It takes its minimum length along the stack. Growing into free space needs a proposed size, which stacks do
        // not pass down yet.
        let horizontal: Bool
        switch inputs.arrangement {
        case .row: horizontal = true
        case .column: horizontal = false
        case .layers, nil: return _ViewOutputs()
        }
        let spacer = view.value
        var outputs = _ViewOutputs()
        outputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            let length = spacer.value.minLength ?? 8
            return LayoutEngineBox { _ in
                LayoutSize(width: horizontal ? length : 0, height: horizontal ? 0 : length)
            }
        }
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Spacer>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
