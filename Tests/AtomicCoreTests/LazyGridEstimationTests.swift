import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Verifies `LazyVGrid` size estimation against SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `lazy-grids`].
@Suite("LazyGridEstimationTests")
@MainActor
struct LazyGridEstimationTests {
    private struct TestSection<Header: View, Content: View, Footer: View>: View {
        let header: Header
        let content: Content
        let footer: Footer

        init(
            @ViewBuilder content: () -> Content,
            @ViewBuilder header: () -> Header,
            @ViewBuilder footer: () -> Footer
        ) {
            self.header = header()
            self.content = content()
            self.footer = footer()
        }

        init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) where Footer == EmptyView {
            self.init(content: content, header: header, footer: { EmptyView() })
        }

        init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) where Header == EmptyView {
            self.init(content: content, header: { EmptyView() }, footer: footer)
        }

        init(@ViewBuilder content: () -> Content) where Header == EmptyView, Footer == EmptyView {
            self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
        }

        var body: some View {
            TupleView((
                header.modifier(_SectionPartModifier.header),
                content,
                footer.modifier(_SectionPartModifier.footer)
            )).modifier(_SectionModifier())
        }
    }

    private struct Box: View {
        let w: CGFloat
        let h: CGFloat
        var body: some View { Color.red.frame(width: w, height: h) }
    }

    private static func settledLayout<V: View>(
        _ view: V, width: Double = 200, height: Double = 150, passes: Int = 5
    ) -> (size: LayoutSize, items: [DisplayListItem]) {
        let host = GraphHost(sharedGraph: Graph())
        host.setViewportSize(LayoutSize(width: width, height: height))
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        var lastSize = LayoutSize.zero
        var lastItems: [DisplayListItem] = []
        let proposal = ProposedLayoutSize(width: width, height: height)
        for step in 0..<passes {
            host.render(at: Time(seconds: Double(step) * 0.1)) { _ in
                lastSize = outputs?[LayoutOutputKey.self]?.value.engine.size(proposal) ?? .zero
                lastItems = outputs?[DisplayListOutputKey.self]?.value.items ?? []
            }
        }
        return (lastSize, lastItems)
    }

    /// Matches `sections and loose cells` in `native/lazy-grids.txt` (grid height 120.0 while placed children span
    /// 138.0 points so the final loose cell `z` extends past the grid's own frame).
    @Test func sectionsAndLooseCellsHeightAndPlacement() {
        let two = [GridItem(.fixed(60)), GridItem(.fixed(60))]
        let grid = LazyVGrid(columns: two) {
            Box(w: 10, h: 10)
            TestSection { Box(w: 30, h: 20) } header: { Box(w: 90, h: 10) }
            Box(w: 10, h: 10)
            TestSection { Box(w: 30, h: 20) } footer: { Box(w: 90, h: 10) }
            Box(w: 10, h: 10)
        }
        let result = Self.settledLayout(grid, width: 200, height: 150)
        #expect(result.size.width == 200)
        #expect(result.size.height == 120)

        let rects = result.items.compactMap { item -> LayoutRect? in
            if case .fillRect? = item.content { return LayoutRect(origin: item.frame, size: item.size) }
            return nil
        }
        // 7 placed cells: x(15..25), h(33..43), a0(51..71), y(79..89), b0(97..117), f(125..135), z(143..153).
        #expect(rects.map(\.minY) == [15, 33, 51, 79, 97, 125, 143])
        let gridBottom = (150.0 - result.size.height) / 2 + result.size.height
        #expect(rects.last!.minY > gridBottom)
    }

    /// Verifies 1, 2, and 3 columns on sections with headers/footers and loose cells at start/end, including cases
    /// where `estimatedCount` exceeds the flat measurement index and accumulates averages across passes.
    @Test func multiColumnSectionEstimationMatchesSwiftUI() {
        let one = [GridItem(.fixed(60))]
        let two = [GridItem(.fixed(60)), GridItem(.fixed(60))]
        let three = [GridItem(.fixed(40)), GridItem(.fixed(40)), GridItem(.fixed(40))]

        // Same structure as `sections and loose cells` across 1, 2, and 3 columns.
        func mixed(_ cols: [GridItem]) -> Double {
            Self.settledLayout(LazyVGrid(columns: cols) {
                Box(w: 10, h: 10)
                TestSection { Box(w: 30, h: 20) } header: { Box(w: 90, h: 10) }
                Box(w: 10, h: 10)
                TestSection { Box(w: 30, h: 20) } footer: { Box(w: 90, h: 10) }
                Box(w: 10, h: 10)
            }, width: 200, height: 300).size.height
        }
        #expect(mixed(one) == 138)
        #expect(mixed(two) == 120)
        #expect(mixed(three) == 92)

        // Loose cell + section + loose cell across 1, 2, and 3 columns.
        func looseSecLoose(_ cols: [GridItem]) -> Double {
            Self.settledLayout(LazyVGrid(columns: cols) {
                Box(w: 10, h: 10)
                TestSection { Box(w: 30, h: 20) }
                Box(w: 10, h: 10)
            }, width: 200, height: 300).size.height
        }
        #expect(looseSecLoose(one) == 56)
        #expect(looseSecLoose(two) == 38)
        #expect(looseSecLoose(three) == 43)

        // Two bare sections whose content merges during flat measurement, leaving 1 estimated remaining row.
        #expect(Self.settledLayout(LazyVGrid(columns: two) {
            TestSection { Box(w: 30, h: 20) }
            TestSection { Box(w: 30, h: 10) }
        }, width: 200, height: 300).size.height == 44)

        // Two-cell section followed by a loose cell in 3 columns.
        #expect(Self.settledLayout(LazyVGrid(columns: three) {
            TestSection { Box(w: 30, h: 20); Box(w: 30, h: 20) }
            Box(w: 10, h: 10)
        }, width: 200, height: 300).size.height == 44)

        // Loose cell followed by a section with footer vs header in 2 columns.
        #expect(Self.settledLayout(LazyVGrid(columns: two) {
            Box(w: 10, h: 10)
            TestSection { Box(w: 30, h: 20) } footer: { Box(w: 90, h: 12) }
        }, width: 200, height: 300).size.height == 63)

        #expect(Self.settledLayout(LazyVGrid(columns: two) {
            Box(w: 10, h: 10)
            TestSection { Box(w: 30, h: 20) } header: { Box(w: 90, h: 12) }
        }, width: 200, height: 300).size.height == 58)
    }
}
