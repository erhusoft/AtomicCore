import Foundation
/// A frame. A fixed `width` or `height` replaces the child's size in that dimension and proposes that value to the
/// child [O, FASE7 §1 `_FrameLayout`, measured: `frame(width: 50)` gives 50 and proposes 50].
///
/// Min and max constraints cap the child's proposal at the maximum, and clamp the result to `[min, max]`. Measured in
/// SwiftUI: `frame(maxWidth: 50)` with proposal 200 gives the child 50 and the frame 50; `frame(minWidth: 50)` with no
/// proposal gives the frame 50 when the child is 10 [O, frames probe].
@_spi(Host) public enum FrameLayout {
    /// A new engine that gives `child` the fixed `width` and `height` when they are not `nil`.
    @_spi(Host) public static func engine(child: LayoutEngineBox, width: CGFloat?, height: CGFloat?) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let measured = child.size(ProposedLayoutSize(width: width ?? proposal.width,
                                                         height: height ?? proposal.height))
            return LayoutSize(width: width ?? measured.width, height: height ?? measured.height)
        }
    }

    /// A new engine with min, ideal and max constraints per axis.
    @_spi(Host) public static func constrained(child: LayoutEngineBox, minWidth: CGFloat?, idealWidth: CGFloat? = nil,
                                               maxWidth: CGFloat?, minHeight: CGFloat?, idealHeight: CGFloat? = nil,
                                               maxHeight: CGFloat?) -> LayoutEngineBox {
        let across = Flex(minimum: minWidth, ideal: idealWidth, maximum: maxWidth)
        let down = Flex(minimum: minHeight, ideal: idealHeight, maximum: maxHeight)
        return LayoutEngineBox { proposal in
            let measured = child.size(ProposedLayoutSize(width: across.offered(proposal.width),
                                                         height: down.offered(proposal.height)))
            return LayoutSize(width: across.length(measured.width, proposed: proposal.width),
                              height: down.length(measured.height, proposed: proposal.height))
        }
    }

    /// The constraints of a flexible frame along one axis, as measured in SwiftUI for every combination of them.
    private struct Flex {
        let minimum, ideal, maximum: CGFloat?

        /// What the child is proposed: what the frame is, or its ideal length, within the limits.
        func offered(_ proposed: CGFloat?) -> CGFloat? {
            (proposed ?? ideal).map(clamped)
        }

        /// The length of the frame around a child that measured `child`.
        func length(_ child: CGFloat, proposed: CGFloat?) -> CGFloat {
            guard let proposed else { return clamped(ideal ?? child) }
            // It takes what is proposed between its limits; the child stands in for the one that is missing.
            let highest = maximum ?? max(child, minimum ?? child)
            let lowest = min(minimum ?? child, highest)
            return min(max(proposed, lowest), highest)
        }

        private func clamped(_ value: CGFloat) -> CGFloat {
            var result = value
            if let maximum { result = min(result, maximum) }
            if let minimum { result = max(result, minimum) }
            return result
        }
    }

    /// A node with fixed dimensions that aligns its child inside them.
    static func node(child: LayoutEngineBox, width: CGFloat?, height: CGFloat?, alignment: Alignment) -> LayoutEngineBox {
        let sized = engine(child: child, width: width, height: height)
        func region(_ frame: LayoutRect, _ proposal: ProposedLayoutSize) -> LayoutRect {
            let measured = child.size(ProposedLayoutSize(width: width ?? proposal.width, height: height ?? proposal.height))
            return LayoutRect(
                x: frame.origin.x + (frame.width - measured.width) * alignment.horizontal.factor,
                y: frame.origin.y + (frame.height - measured.height) * alignment.vertical.factor,
                width: measured.width,
                height: measured.height)
        }
        let node = LayoutEngineBox(priority: child.priority, measure: { sized.size($0) }, place: { frame, proposal in
            child.items(in: region(frame, proposal))
        })
        node.blocksStandardGuides = true
        node.forwardGuides(of: child) { [weak node] in
            region(LayoutRect(size: $0), node?.proposal(for: $0) ?? ProposedLayoutSize($0))
        }
        // A spacer in a frame is still only space.
        node.spacingSource = .node(child, keeping: height == nil || child.spacing.isZero ? .all : .horizontal)
        return node
    }

    /// A node with minimum and maximum dimensions.
    static func node(child: LayoutEngineBox, constraints: _FlexFrameLayout) -> LayoutEngineBox {
        let sized = constrained(child: child, minWidth: constraints.minWidth, idealWidth: constraints.idealWidth,
                                maxWidth: constraints.maxWidth, minHeight: constraints.minHeight,
                                idealHeight: constraints.idealHeight, maxHeight: constraints.maxHeight)
        let across = Flex(minimum: constraints.minWidth, ideal: nil, maximum: constraints.maxWidth)
        let down = Flex(minimum: constraints.minHeight, ideal: nil, maximum: constraints.maxHeight)
        let alignment = constraints.alignment
        func region(_ frame: LayoutRect, _ proposal: ProposedLayoutSize) -> LayoutRect {
            // A side with nothing on offer and nothing that sets it stays so; the others are what the frame came to be.
            let width = proposal.width == nil && constraints.minWidth == nil && constraints.idealWidth == nil
                ? nil : across.offered(frame.width)
            let height = proposal.height == nil && constraints.minHeight == nil && constraints.idealHeight == nil
                ? nil : down.offered(frame.height)
            let measured = child.size(ProposedLayoutSize(width: width, height: height))
            return LayoutRect(
                x: frame.origin.x + (frame.width - measured.width) * alignment.horizontal.factor,
                y: frame.origin.y + (frame.height - measured.height) * alignment.vertical.factor,
                width: measured.width,
                height: measured.height)
        }
        let node = LayoutEngineBox(priority: child.priority, measure: { sized.size($0) }, place: { frame, proposal in
            child.items(in: region(frame, proposal))
        })
        node.blocksStandardGuides = true
        node.forwardGuides(of: child) { [weak node] in
            region(LayoutRect(size: $0), node?.proposal(for: $0) ?? ProposedLayoutSize($0))
        }
        node.spacingSource = .node(child, keeping: constraints.minHeight == nil && constraints.maxHeight == nil
                                   || child.spacing.isZero ? .all : .horizontal)
        return node
    }
}
