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
            let measured = child.size(ProposedLayoutSize(width: width ?? proposal.width,
                                                         height: height ?? proposal.height))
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
                width: resolve(measured.width, proposed: proposal.width, minimum: minWidth, maximum: maxWidth),
                height: resolve(measured.height, proposed: proposal.height, minimum: minHeight, maximum: maxHeight)
            )
        }
    }

    /// A dimension with a maximum takes what is proposed, up to that maximum and never below the minimum, or below the
    /// child when there is no minimum. Otherwise the child's size is clamped.
    private static func resolve(_ measured: Double, proposed: Double?, minimum: Double?, maximum: Double?) -> Double {
        guard let maximum, let proposed else {
            return clamp(measured, minimum: minimum, maximum: maximum)
        }
        return min(maximum, max(proposed, minimum ?? measured))
    }

    /// A node with fixed dimensions that aligns its child inside them.
    static func node(child: LayoutEngineBox, width: Double?, height: Double?, alignment: Alignment) -> LayoutEngineBox {
        let sized = engine(child: child, width: width, height: height)
        func region(_ frame: LayoutRect) -> LayoutRect {
            let measured = child.size(ProposedLayoutSize(width: width ?? frame.width, height: height ?? frame.height))
            return LayoutRect(
                x: frame.origin.x + (frame.width - measured.width) * alignment.horizontal.factor,
                y: frame.origin.y + (frame.height - measured.height) * alignment.vertical.factor,
                width: measured.width,
                height: measured.height)
        }
        let node = LayoutEngineBox(priority: child.priority, measure: { sized.size($0) }, draw: { frame in
            child.items(in: region(frame))
        })
        node.blocksStandardGuides = true
        node.forwardGuides(of: child) { region(LayoutRect(size: $0)) }
        return node
    }

    /// A node with minimum and maximum dimensions.
    static func node(child: LayoutEngineBox, constraints: _FlexFrameLayout) -> LayoutEngineBox {
        let sized = constrained(child: child, minWidth: constraints.minWidth, maxWidth: constraints.maxWidth,
                                minHeight: constraints.minHeight, maxHeight: constraints.maxHeight)
        let alignment = constraints.alignment
        func region(_ frame: LayoutRect) -> LayoutRect {
            let measured = child.size(ProposedLayoutSize(width: cap(frame.width, maximum: constraints.maxWidth),
                                                         height: cap(frame.height, maximum: constraints.maxHeight)))
            return LayoutRect(
                x: frame.origin.x + (frame.width - measured.width) * alignment.horizontal.factor,
                y: frame.origin.y + (frame.height - measured.height) * alignment.vertical.factor,
                width: measured.width,
                height: measured.height)
        }
        let node = LayoutEngineBox(priority: child.priority, measure: { sized.size($0) }, draw: { frame in
            child.items(in: region(frame))
        })
        node.blocksStandardGuides = true
        node.forwardGuides(of: child) { region(LayoutRect(size: $0)) }
        return node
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
