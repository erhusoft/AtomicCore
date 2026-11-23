import SwiftAttributeGraph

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
        _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Spacer>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
