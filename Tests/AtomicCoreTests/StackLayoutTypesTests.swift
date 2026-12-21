import Testing
@_spi(Host) @testable import AtomicCore

@Suite("StackLayoutTypesTests")
@MainActor
struct StackLayoutTypesTests {
    @Test
    func testHStackLayoutCalculations() {
        let hLayout = HStackLayout(alignment: .center, spacing: 10)
        var cache = hLayout.makeCache(subviews: LayoutSubviews(subviews: []))

        let subview1 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 40, height: 20) })
        let subview2 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 60, height: 30) })
        let subviews = LayoutSubviews(subviews: [subview1, subview2])

        let size = hLayout.sizeThatFits(proposal: ProposedLayoutSize.unspecified, subviews: subviews, cache: &cache)
        #expect(size.width == 110) // 40 + 10 + 60
        #expect(size.height == 30)
    }

    @Test
    func testVStackLayoutCalculations() {
        let vLayout = VStackLayout(alignment: .leading, spacing: 5)
        var cache = vLayout.makeCache(subviews: LayoutSubviews(subviews: []))

        let subview1 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 50, height: 25) })
        let subview2 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 70, height: 15) })
        let subviews = LayoutSubviews(subviews: [subview1, subview2])

        let size = vLayout.sizeThatFits(proposal: ProposedLayoutSize.unspecified, subviews: subviews, cache: &cache)
        #expect(size.width == 70)
        #expect(size.height == 45) // 25 + 5 + 15
    }

    @Test
    func testZStackLayoutCalculations() {
        let zLayout = ZStackLayout(alignment: .center)
        var cache: Void = ()

        let subview1 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 100, height: 50) })
        let subview2 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 40, height: 80) })
        let subviews = LayoutSubviews(subviews: [subview1, subview2])

        let size = zLayout.sizeThatFits(proposal: ProposedLayoutSize.unspecified, subviews: subviews, cache: &cache)
        #expect(size.width == 100)
        #expect(size.height == 80)
    }

    @Test
    func testAnyLayoutDynamicSwitchingWithStackLayouts() {
        let anyH = AnyLayout(HStackLayout(spacing: 12))
        let anyV = AnyLayout(VStackLayout(spacing: 8))

        let subview1 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 20, height: 20) })
        let subview2 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 30, height: 30) })
        let subviews = LayoutSubviews(subviews: [subview1, subview2])

        var cacheH = anyH.makeCache(subviews: subviews)
        let sizeH = anyH.sizeThatFits(proposal: ProposedLayoutSize.unspecified, subviews: subviews, cache: &cacheH)
        #expect(sizeH.width == 62) // 20 + 12 + 30
        #expect(sizeH.height == 30)

        var cacheV = anyV.makeCache(subviews: subviews)
        let sizeV = anyV.sizeThatFits(proposal: ProposedLayoutSize.unspecified, subviews: subviews, cache: &cacheV)
        #expect(sizeV.width == 30)
        #expect(sizeV.height == 58) // 20 + 8 + 30
    }
}
