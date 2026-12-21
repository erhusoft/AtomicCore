import Testing
import Foundation
@testable import AtomicCore

@Suite("ProposedViewSizeAndCornerRadiiTests")
@MainActor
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
    func platformGeometryPreservesDimensionsAndSupportsNestedMutation() {
        let proposed = ProposedViewSize(size: CGSize(width: 48.5, height: .infinity))
        #expect(proposed == ProposedViewSize(width: 48.5, height: .infinity))

        var layout = AnchoredLayout(anchorPoint: CGPoint(x: 2, y: 3))
        layout.anchorPoint.x = -4.5
        #expect(layout.anchorPoint == CGPoint(x: -4.5, y: 3))

        var line = Line(start: layout.anchorPoint, end: CGPoint(x: 12, y: 10))
        line.end.y += 0.5
        #expect(line == Line(start: CGPoint(x: -4.5, y: 3), end: CGPoint(x: 12, y: 10.5)))

        let rect = AtomicCore.CGRect(x: 2, y: 3, width: -8, height: 12)
        var rounded = FixedRoundedRect(rect: rect, cornerRadius: 2)
        rounded.rect.origin.y += 3
        #expect(rounded.rect.origin.y == 6)
        #expect(rounded.rect.size.width == -8)
        #if canImport(CoreGraphics)
        #expect(rounded == FixedRoundedRect(rect: rounded.rect.standardized, cornerRadius: 2))
        #endif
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
