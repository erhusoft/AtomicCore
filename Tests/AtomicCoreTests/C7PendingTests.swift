import Testing
@_spi(Host) import AtomicCore

@Suite("C7PendingTests")
@MainActor
struct C7PendingTests {
    final class Recorder { var proposals: [ProposedLayoutSize] = [] }

    private func child(width: Double, height: Double, recorder: Recorder) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            recorder.proposals.append(proposal)
            return LayoutSize(width: width, height: height)
        }
    }

    private func flexible(minimum: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            LayoutSize(width: max(minimum, proposal.width ?? 60), height: max(minimum, proposal.height ?? 60))
        }
    }

    @Test
    func maxWidthCapsTheChildProposalAndTheResult() {
        let recorder = Recorder()
        let framed = FrameLayout.constrained(child: child(width: 90, height: 5, recorder: recorder),
                                             minWidth: nil, maxWidth: 50, minHeight: nil, maxHeight: nil)
        #expect(framed.size(ProposedLayoutSize(width: 200, height: 40)) == LayoutSize(width: 50, height: 5))
        #expect(recorder.proposals.last?.width == 50)
    }

    @Test
    func minWidthRaisesTheResultToTheMinimumWhenTheChildIsSmaller() {
        let probe = LayoutEngineBox { proposal in LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10) }
        let framed = FrameLayout.constrained(child: probe, minWidth: 50, maxWidth: nil,
                                             minHeight: nil, maxHeight: nil)
        #expect(framed.size(ProposedLayoutSize(width: nil, height: nil)).width == 50)
        #expect(framed.size(ProposedLayoutSize(width: 200, height: nil)).width == 200)
    }

    @Test
    func verticalPriorityFollowsTheMeasuredSplit() {
        let resolved = PrioritizedStack.resolve(
            children: [PrioritizedChild(engine: flexible(minimum: 10), priority: 0),
                       PrioritizedChild(engine: flexible(minimum: 10), priority: 1)],
            spacing: 0, proposal: ProposedLayoutSize(width: nil, height: 80), axis: .vertical
        )
        #expect(resolved.widths == [10, 70])
    }

    @Test
    func verticalEqualPrioritySharesEqually() {
        let resolved = PrioritizedStack.resolve(
            children: [PrioritizedChild(engine: flexible(minimum: 10), priority: 0),
                       PrioritizedChild(engine: flexible(minimum: 10), priority: 0)],
            spacing: 0, proposal: ProposedLayoutSize(width: nil, height: 80), axis: .vertical
        )
        #expect(resolved.widths == [40, 40])
    }
}
