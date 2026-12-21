import Testing
import Foundation
@testable import AtomicCore

@Suite("RedactionAndSafeAreaRegionsTests")
@MainActor
struct RedactionAndSafeAreaRegionsTests {
    @Test
    func testRedactionReasons() {
        let reasons: RedactionReasons = [.placeholder, .privacy]
        #expect(reasons.contains(.placeholder))
        #expect(reasons.contains(.privacy))

        var env = EnvironmentValues()
        #expect(env.redactionReasons.isEmpty)

        env.redactionReasons = .placeholder
        #expect(env.redactionReasons == .placeholder)
    }

    @Test
    func testRotatedShape() {
        let rect = Rectangle()
        let rotated = rect.rotation(.degrees(45))
        let path = rotated.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
    }

    @Test
    func testRoundedRectangularShapeCornersAndSafeAreaRegions() {
        let corners: RoundedRectangularShapeCorners = [.topLeading, .bottomTrailing]
        #expect(corners.contains(.topLeading))
        #expect(!corners.contains(.topTrailing))
        #expect(RoundedRectangularShapeCorners.allCorners.contains(.topTrailing))

        let regions: SafeAreaRegions = .all
        #expect(regions.contains(.container))
        #expect(regions.contains(.keyboard))
    }

    @Test
    func testScrollContentOffsetAdjustmentBehavior() {
        #expect(ScrollContentOffsetAdjustmentBehavior.automatic != ScrollContentOffsetAdjustmentBehavior.disabled)
    }

    @Test
    func testViewRedactionModifiers() {
        let view = Text("Secret Info")
            .redacted(reason: .privacy)
            .unredacted()

        let _ = view
    }
}
