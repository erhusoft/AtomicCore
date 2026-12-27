import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Verifies `LazyVStack` and `LazyVGrid` backward-jump estimation and released-row averaging against SwiftUI
/// macOS 15.8.3 [O: AtomicUI/Probes, `lazy-grids`].
@Suite("LazyStackJumpTests")
@MainActor
struct LazyStackJumpTests {
    private final class ScrollDriver {
        var setY: ((Double) -> Void)?
    }

    private struct DrivenScroll<Content: View>: View {
        let driver: ScrollDriver
        let content: Content
        @State private var y: Double = 0

        var body: some View {
            driver.setY = { y = $0 }
            return content.modifier(_ScrollModifier(
                axes: .vertical,
                showsIndicators: false,
                offset: LayoutPoint(x: 0, y: y),
                onScroll: { _ in }
            ))
            .frame(width: 100, height: 100)
        }
    }

    private static func paintedRects(in items: [DisplayListItem]) -> [LayoutRect] {
        items.compactMap { item in
            if case .fillRect? = item.content { return LayoutRect(origin: item.frame, size: item.size) }
            return nil
        }
    }

    private static func runWithPosition<Content: View>(
        _ content: Content, offsets: [Double], passesPerStep: Int = 3
    ) -> [[LayoutRect]] {
        let driver = ScrollDriver()
        let host = GraphHost(sharedGraph: Graph())
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let view = DrivenScroll(driver: driver, content: content)
            outputs = h.makeRootView(view) { value, inputs in
                DrivenScroll<Content>._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        var stepTime = 0.0
        host.render(at: Time(seconds: stepTime)) { _ in }
        stepTime += 0.05

        var results: [[LayoutRect]] = []
        for target in offsets {
            driver.setY?(target)
            var lastItems: [DisplayListItem] = []
            for _ in 0..<passesPerStep {
                host.render(at: Time(seconds: stepTime)) { _ in
                    lastItems = outputs?[DisplayListOutputKey.self]?.value.items ?? []
                }
                stepTime += 0.05
            }
            results.append(paintedRects(in: lastItems))
        }
        return results
    }

    /// Matches `padded rows of a stack, at 45` in `native/lazy-grids.txt` (line 141): jumping `520 -> 45` skips rows
    /// `0` and `1` and starts row `2` (`0.2`) at `y = 14` (`56 + 3 - 45`), while a subsequent small step `45 -> 44`
    /// walks backward to fill the gap and `44 -> 0` snaps row `0` back to `3`.
    @Test func lazyVStackBackwardJumpMatchesSwiftUI() {
        let stack = LazyVStack(spacing: 2) {
            ForEach(0..<40, id: \.self) { _ in
                Color.red.frame(height: 20)
            }.padding(.vertical, 3)
        }
        let rectsByStep = Self.runWithPosition(stack, offsets: [0, 5, 60, 300, 520, 45, 44, 0])

        // At 45 (step 5): row 2 starts at y = 14 (gap 0..14 because row 1 is skipped).
        let at45 = rectsByStep[5].filter { $0.maxY > 0 && $0.minY < 100 }.sorted { $0.minY < $1.minY }
        #expect(at45.count >= 2)
        #expect(abs(at45[0].minY - 14) < 0.5)
        #expect(abs(at45[1].minY - 42) < 0.5)

        // At 44 (step 6): small backward step runs measureBackwards, filling row 1 above row 2.
        let at44 = rectsByStep[6].filter { $0.maxY > 0 && $0.minY < 100 }.sorted { $0.minY < $1.minY }
        #expect(at44.count >= 2)
        #expect(at44[0].minY < 0 && abs(at44[0].maxY - 7) < 0.5)
        #expect(abs(at44[1].minY - 15) < 0.5)

        // At 0 (step 7): reaches index 0 and snaps back to y = 3.
        let at0 = rectsByStep[7].filter { $0.maxY > 0 && $0.minY < 100 }.sorted { $0.minY < $1.minY }
        #expect(!at0.isEmpty)
        #expect(abs(at0[0].minY - 3) < 0.5)
    }

    /// Matches `padded cells of a grid, at 45` in `native/lazy-grids.txt` (line 171): jumping `520 -> 45` in a
    /// 2-column `LazyVGrid` starts line 2 at `y = 14` (skipping line 1).
    @Test func lazyVGridBackwardJumpMatchesSwiftUI() {
        let half = [GridItem(.fixed(35)), GridItem(.fixed(35))]
        let grid = LazyVGrid(columns: half, spacing: 2) {
            ForEach(0..<40, id: \.self) { _ in
                Color.red.frame(height: 20)
            }.padding(.vertical, 3)
        }
        let rectsByStep = Self.runWithPosition(grid, offsets: [0, 5, 60, 300, 520, 45])
        let at45 = rectsByStep[5].filter { $0.maxY > 0 && $0.minY < 100 }.sorted { $0.minY < $1.minY }
        #expect(!at45.isEmpty)
        #expect(abs(at45[0].minY - 14) < 0.5)
    }

    /// Matches `padded rows among others, at 45` in `native/lazy-grids.txt` (line 153): non-uniform rows use the
    /// accumulated estimation average on a backward jump `520 -> 45`, shifting row `0.1` to `~11` instead of `3`,
    /// whereas scrolling forward `0 -> 5 -> 45` places row `0.1` at exact `3`.
    @Test func nonUniformBackwardJumpUsesAccumulatedAverageWhileForwardStaysExact() {
        func makeStack() -> some View {
            LazyVStack(spacing: 2) {
                Color.blue.frame(height: 15)
                ForEach(0..<40, id: \.self) { _ in
                    Color.red.frame(height: 20)
                }.padding(.vertical, 3)
                Color.blue.frame(height: 15)
            }
        }
        let forward = Self.runWithPosition(makeStack(), offsets: [0, 5, 45])
        let forwardAt45 = forward[2].filter { $0.maxY > 0 && $0.minY < 100 }.sorted { $0.minY < $1.minY }
        #expect(!forwardAt45.isEmpty)
        #expect(abs(forwardAt45[0].minY - 3) < 0.5)

        let jumped = Self.runWithPosition(makeStack(), offsets: [0, 5, 60, 300, 520, 45])
        let jumpedAt45 = jumped[5].filter { $0.maxY > 0 && $0.minY < 100 }.sorted { $0.minY < $1.minY }
        #expect(!jumpedAt45.isEmpty)
        #expect(jumpedAt45[0].minY > 10.5 && jumpedAt45[0].minY < 11.6)
    }
}
