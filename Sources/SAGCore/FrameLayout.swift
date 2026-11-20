/// A frame. A fixed `width` or `height` replaces the child's size in that dimension and proposes that value to the
/// child [O, FASE7 §1 `_FrameLayout`, measured: `frame(width: 50)` gives 50 and proposes 50].
///
/// Min and max constraints cap the child's proposal at the maximum, and clamp the result to `[min, max]`. Measured in
/// SwiftUI: `frame(maxWidth: 50)` with proposal 200 gives the child 50 and the frame 50; `frame(minWidth: 50)` with no
/// proposal gives the frame 50 when the child is 10 [O, frames probe].
@_spi(Host) public enum FrameLayout {
    /// A new engine that gives `child` the fixed `width` and `height` when they are not `nil`.
    @_spi(Host) public static func engine(child: LayoutEngineBox, width: Double?, height: Double?) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let measured = child.size(proposal)
            return LayoutSize(width: width ?? measured.width, height: height ?? measured.height)
        }
    }

    /// A new engine with min and max constraints per axis.
    @_spi(Host) public static func constrained(child: LayoutEngineBox, minWidth: Double?, maxWidth: Double?,
                                               minHeight: Double?, maxHeight: Double?) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let childProposal = ProposedLayoutSize(
                width: cap(proposal.width, maximum: maxWidth),
                height: cap(proposal.height, maximum: maxHeight)
            )
            let measured = child.size(childProposal)
            return LayoutSize(
                width: clamp(measured.width, minimum: minWidth, maximum: maxWidth),
                height: clamp(measured.height, minimum: minHeight, maximum: maxHeight)
            )
        }
    }

    private static func cap(_ proposed: Double?, maximum: Double?) -> Double? {
        guard let proposed else { return nil }
        guard let maximum else { return proposed }
        return min(proposed, maximum)
    }

    private static func clamp(_ value: Double, minimum: Double?, maximum: Double?) -> Double {
        var result = value
        if let maximum { result = min(result, maximum) }
        if let minimum { result = max(result, minimum) }
        return result
    }
}
