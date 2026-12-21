import Testing
@_spi(Host) import AtomicCore

@Suite("LayoutAlgorithmTests")
@MainActor
struct LayoutAlgorithmTests {
    final class Recorder { var proposals: [ProposedLayoutSize] = [] }

    private func child(width: Double, height: Double, recorder: Recorder) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            recorder.proposals.append(proposal)
            return LayoutSize(width: width, height: height)
        }
    }

    @Test
    func paddingAddsInsetsToTheChildAndShrinksTheChildProposal() {
        let recorder = Recorder()
        let inner = child(width: 10, height: 20, recorder: recorder)
        let padded = PaddingLayout.engine(child: inner, insets: LayoutInsets(top: 1, leading: 2, bottom: 3, trailing: 4))

        let unspecified = padded.size(ProposedLayoutSize(width: nil, height: nil))
        #expect(unspecified == LayoutSize(width: 16, height: 24))
        #expect(recorder.proposals.last == ProposedLayoutSize(width: nil, height: nil))

        _ = padded.size(ProposedLayoutSize(width: 100, height: 100))
        #expect(recorder.proposals.last == ProposedLayoutSize(width: 94, height: 96))
    }

    @Test
    func fixedFrameReplacesOnlyTheSpecifiedDimensions() {
        let recorder = Recorder()
        let inner = child(width: 10, height: 20, recorder: recorder)
        let framed = FrameLayout.engine(child: inner, width: 50, height: nil)

        #expect(framed.size(ProposedLayoutSize(width: nil, height: nil)) == LayoutSize(width: 50, height: 20))
    }

    @Test
    func frameWithNoDimensionsKeepsTheChildSize() {
        let recorder = Recorder()
        let inner = child(width: 7, height: 9, recorder: recorder)
        let framed = FrameLayout.engine(child: inner, width: nil, height: nil)

        #expect(framed.size(ProposedLayoutSize(width: 1, height: 1)) == LayoutSize(width: 7, height: 9))
    }
}

@Suite("StackLayoutTests")
@MainActor
struct StackLayoutTests {
    final class Recorder { var proposals: [ProposedLayoutSize] = [] }

    private func child(width: Double, height: Double, recorder: Recorder) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            recorder.proposals.append(proposal)
            return LayoutSize(width: width, height: height)
        }
    }

    @Test
    func horizontalStackSumsWidthsWithSpacingAndTakesTheTallestHeight() {
        let recorder = Recorder()
        let stack = StackLayout.horizontal(
            children: [child(width: 10, height: 20, recorder: recorder), child(width: 30, height: 5, recorder: recorder)],
            spacing: 4
        )
        #expect(stack.size(ProposedLayoutSize(width: nil, height: nil)) == LayoutSize(width: 44, height: 20))
    }

    @Test
    func horizontalStackSharesAProposedWidthEqually() {
        let recorder = Recorder()
        let stack = StackLayout.horizontal(
            children: [child(width: 10, height: 1, recorder: recorder), child(width: 10, height: 1, recorder: recorder)],
            spacing: 4
        )
        _ = stack.size(ProposedLayoutSize(width: 100, height: nil))
        #expect(recorder.proposals.map(\.width) == [48, 48])
    }

    @Test
    func emptyStackIsZeroSized() {
        let stack = StackLayout.horizontal(children: [], spacing: 4)
        #expect(stack.size(ProposedLayoutSize(width: nil, height: nil)) == LayoutSize(width: 0, height: 0))
    }
}

@Suite("VerticalStackLayoutTests")
@MainActor
struct VerticalStackLayoutTests {
    final class Recorder { var proposals: [ProposedLayoutSize] = [] }

    private func child(width: Double, height: Double, recorder: Recorder) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            recorder.proposals.append(proposal)
            return LayoutSize(width: width, height: height)
        }
    }

    @Test
    func verticalStackSumsHeightsWithSpacingAndTakesTheWidestWidth() {
        let recorder = Recorder()
        let stack = StackLayout.vertical(
            children: [child(width: 10, height: 20, recorder: recorder), child(width: 30, height: 5, recorder: recorder)],
            spacing: 4
        )
        #expect(stack.size(ProposedLayoutSize(width: nil, height: nil)) == LayoutSize(width: 30, height: 29))
    }

    @Test
    func verticalStackSharesAProposedHeightEqually() {
        let recorder = Recorder()
        let stack = StackLayout.vertical(
            children: [child(width: 1, height: 10, recorder: recorder), child(width: 1, height: 10, recorder: recorder)],
            spacing: 4
        )
        _ = stack.size(ProposedLayoutSize(width: nil, height: 100))
        #expect(recorder.proposals.map(\.height) == [48, 48])
    }
}

@Suite("StackPlacementTests")
@MainActor
struct StackPlacementTests {
    private func child(width: Double, height: Double) -> LayoutEngineBox {
        LayoutEngineBox { _ in LayoutSize(width: width, height: height) }
    }

    @Test
    func horizontalPlacementAdvancesByWidthAndSpacingAndCentersAcrossTheHeight() {
        let origins = StackPlacement.horizontal(
            children: [child(width: 10, height: 20), child(width: 30, height: 5)],
            spacing: 4,
            proposal: ProposedLayoutSize(width: nil, height: nil)
        )
        #expect(origins == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 14, y: 7.5)])
    }

    @Test
    func verticalPlacementAdvancesByHeightAndSpacingAndCentersAcrossTheWidth() {
        let origins = StackPlacement.vertical(
            children: [child(width: 10, height: 20), child(width: 30, height: 5)],
            spacing: 4,
            proposal: ProposedLayoutSize(width: nil, height: nil)
        )
        #expect(origins == [LayoutPoint(x: 10, y: 0), LayoutPoint(x: 0, y: 24)])
    }

    @Test
    func emptyStackHasNoPlacements() {
        let origins = StackPlacement.horizontal(children: [], spacing: 4, proposal: ProposedLayoutSize(width: nil, height: nil))
        #expect(origins.isEmpty)
    }
}
