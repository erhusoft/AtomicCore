import Testing
import Foundation
@testable import AtomicCore

@Suite("ProposedViewSizeAndCornerRadiiTests")
struct ProposedViewSizeAndCornerRadiiTests {
    @Test
    func testProposedViewSize() {
        let zero = ProposedViewSize.zero
        #expect(zero.width == 0 && zero.height == 0)

        let inf = ProposedViewSize.infinity
        #expect(inf.width == .infinity && inf.height == .infinity)

        let unspec = ProposedViewSize.unspecified
        #expect(unspec.width == nil && unspec.height == nil)

        let custom = ProposedViewSize(width: 200, height: 100)
        #expect(custom.width == 200)
        #expect(custom.height == 100)
    }

    @Test
    func testRectangleCornerRadiiAndInsets() {
        let radii = RectangleCornerRadii(topLeading: 5, bottomLeading: 10, bottomTrailing: 15, topTrailing: 20)
        #expect(radii.topLeading == 5)
        #expect(radii.bottomLeading == 10)
        #expect(radii.bottomTrailing == 15)
        #expect(radii.topTrailing == 20)

        let insets = RectangleCornerInsets(topLeading: 2, bottomLeading: 4, bottomTrailing: 6, topTrailing: 8)
        #expect(insets.topLeading == 2)
        #expect(insets.bottomLeading == 4)
    }

    @Test
    func testPushTransitionAndPlaceholder() {
        let push = PushTransition(edge: .leading)
        #expect(push.edge == .leading)

        let placeholder = PlaceholderContentView<Text>()
        let _ = placeholder
    }
}
