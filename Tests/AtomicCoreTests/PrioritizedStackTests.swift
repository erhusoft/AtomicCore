import Testing
@_spi(Host) import AtomicCore

@Suite("PrioritizedStackTests")
@MainActor
struct PrioritizedStackTests {
    /// A child that takes what it is offered but never less than `minimum`, like `frame(minWidth:idealWidth:)` with
    /// no maximum (the measured `Color.clear` case).
    private func flexible(minimum: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            LayoutSize(width: max(minimum, proposal.width ?? 60), height: 1)
        }
    }

    @Test
    func lowerPriorityKeepsItsMinimumAndHigherPriorityTakesTheRest() {
        let stack = PrioritizedStack.horizontal(
            children: [PrioritizedChild(engine: flexible(minimum: 10), priority: 0),
                       PrioritizedChild(engine: flexible(minimum: 10), priority: 1)],
            spacing: 0
        )
        #expect(stack.size(ProposedLayoutSize(width: 80, height: nil)) == LayoutSize(width: 80, height: 1))
    }

    @Test
    func measuredSplitMatchesApple() {
        for width in [80.0, 100.0, 120.0, 200.0] {
            let low = flexible(minimum: 10)
            let high = flexible(minimum: 10)
            let stack = PrioritizedStack.horizontal(
                children: [PrioritizedChild(engine: low, priority: 0), PrioritizedChild(engine: high, priority: 1)],
                spacing: 0
            )
            #expect(stack.size(ProposedLayoutSize(width: width, height: nil)).width == CGFloat(width))
            #expect(high.size(ProposedLayoutSize(width: nil, height: nil)).width == 60)
        }
    }
}

@Suite("PrioritizedPlacementTests")
@MainActor
struct PrioritizedPlacementTests {
    private func flexible(minimum: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            LayoutSize(width: max(minimum, proposal.width ?? 60), height: 1)
        }
    }

    @Test
    func placementFollowsTheMeasuredPrioritySplitNotAnEqualShare() {
        let origins = PrioritizedStack.placements(
            children: [PrioritizedChild(engine: flexible(minimum: 10), priority: 0),
                       PrioritizedChild(engine: flexible(minimum: 10), priority: 1)],
            spacing: 0,
            proposal: ProposedLayoutSize(width: 80, height: nil)
        )
        #expect(origins == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 10, y: 0)])
    }
}

@Suite("EqualPriorityTests")
@MainActor
struct EqualPriorityTests {
    private func flexible(minimum: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            LayoutSize(width: max(minimum, proposal.width ?? 60), height: 1)
        }
    }

    @Test
    func siblingsWithEqualPriorityShareTheSpaceEqually() {
        for (width, share) in [(80.0, 40.0), (200.0, 100.0)] {
            let first = flexible(minimum: 10)
            let second = flexible(minimum: 10)
            let stack = PrioritizedStack.horizontal(
                children: [PrioritizedChild(engine: first, priority: 0), PrioritizedChild(engine: second, priority: 0)],
                spacing: 0
            )
            let resolved = PrioritizedStack.resolve(
                children: [PrioritizedChild(engine: first, priority: 0), PrioritizedChild(engine: second, priority: 0)],
                spacing: 0, proposal: ProposedLayoutSize(width: width, height: nil)
            )
            #expect(resolved.widths == [share, share])
            #expect(stack.size(ProposedLayoutSize(width: width, height: nil)).width == CGFloat(width))
        }
    }
}
