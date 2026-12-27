import Foundation
import AtomicGraph

/// A view that represents a flexible space along the axis of its containing stack (`SwiftUI.Spacer` [O, DISENO-FRONTERA §1.4]).
public struct Spacer: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public typealias Body = Never

    /// The minimum length of this spacer along the stack's axis, or nil for default.
    public var minLength: CGFloat?

    public init(minLength: CGFloat? = nil) {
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
        // Anywhere but in a stack it takes what is proposed in both axes.
        let horizontal = (inputs.arrangement.map(\.axis) ?? inputs.lonelyAxis).map { $0 == .horizontal }
        let spacer = view.value
        return makeNodeOutputs(in: inputs.owner) {
            let length = spacer.value.minLength ?? 8
            // The other children of the stack get the room they want before it does.
            let node = LayoutEngineBox(priority: -.infinity, measure: { proposal in
                guard let horizontal else {
                    return LayoutSize(width: max(length, proposal.width ?? length),
                                      height: max(length, proposal.height ?? length))
                }
                let taken = max(length, (horizontal ? proposal.width : proposal.height) ?? length)
                return LayoutSize(width: horizontal ? taken : 0, height: horizontal ? 0 : taken)
            }, draw: { _ in [] })
            node.spacingSource = .made {
                // There is none along it, and the one of any view at its sides.
                switch horizontal {
                case nil: .zero
                case true?: NodeSpacing(top: .side, bottom: .side, leading: 0, trailing: 0)
                case false?: NodeSpacing(top: .none, bottom: .none)
                }
            }
            return node
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Spacer>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// A 1-point separator line oriented across the axis of its containing stack: vertical inside a horizontal stack
/// (`HStack`), horizontal everywhere else. Matches macOS `NSColor.separatorColor` in light and dark appearances.
@_spi(Host) public struct _AxisDivider: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public typealias Body = Never

    @_spi(Host) public init() {}

    public var body: Never {
        fatalError("_AxisDivider.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<_AxisDivider>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let vertical = inputs.arrangement?.axis == .horizontal && !inputs.isInLazyStack
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let dark = environment.value.colorScheme == .dark
            let shade = dark ? 1.0 : 0.0
            let identity = displayIdentity(source.id)
            return LayoutEngineBox(
                measure: { proposal in
                    if vertical {
                        LayoutSize(width: 1, height: proposal.height ?? 10)
                    } else {
                        LayoutSize(width: proposal.width ?? 10, height: 1)
                    }
                },
                draw: { frame in
                    [DisplayListItem(
                        frame: frame.origin, size: frame.size,
                        version: DisplayVersion(value: 1), identity: identity, payload: 1,
                        content: .fillRect(colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: 0.10))]
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_AxisDivider>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
