import AtomicGraph
import Testing
@_spi(Host) @testable import AtomicCore

/// Verifies that freshly constructed views holding `@ObservedObject`, `@Environment`, `@EnvironmentObject`, or `@State`
/// compare equal on their first (cold) comparison when their inputs did not change, matching SwiftUI macOS 15.8.3
/// [O: AtomicUI/Probes, `restaurant-app`, native/restaurant-app.txt:8-9].
@MainActor @Suite("ColdPropertyComparisonTests") struct ColdPropertyComparisonTests {
    private final class Model: ObservableObject {
        @Published var tick = 0
    }

    private final class Tally {
        var parentRuns = 0
        var childRuns = 0
        var redrawParent: (() -> Void)?
    }

    private struct ObservedChild: View {
        @ObservedObject var model: Model
        let tally: Tally

        var body: some View {
            tally.childRuns += 1
            return Text("child")
        }
    }

    private struct ObservedParent: View {
        @State var count = 0
        let model: Model
        let tally: Tally

        var body: some View {
            let _ = count
            tally.parentRuns += 1
            tally.redrawParent = { count += 1 }
            return ObservedChild(model: model, tally: tally)
                .onAppear { _ = count }
        }
    }

    private struct EnvironmentChild: View {
        @Environment(\.isEnabled) var isEnabled
        let tally: Tally

        var body: some View {
            tally.childRuns += 1
            return Text("\(isEnabled)")
        }
    }

    private struct EnvironmentParent: View {
        @State var count = 0
        let tally: Tally

        var body: some View {
            let _ = count
            tally.parentRuns += 1
            tally.redrawParent = { count += 1 }
            return EnvironmentChild(tally: tally)
                .disabled(false)
                .onAppear { _ = count }
        }
    }

    /// Matches `parent of the listener redrawn` in `native/restaurant-app.txt` (line 8): the very first redraw of the
    /// parent must not re-evaluate an unchanged `@ObservedObject` child wrapped in `ModifiedContent`.
    @Test func unchangedObservedObjectChildSkipsFirstParentRedraw() {
        let model = Model()
        let tally = Tally()

        let host = GraphHost()
        host.onInstantiateOutputs = { h in
            h.makeRootView(ObservedParent(model: model, tally: tally)) { ObservedParent._makeView(view: $0, inputs: $1) }
        }
        host.instantiateIfNeeded()
        host.setViewportSize(LayoutSize(width: 200, height: 200))
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(tally.parentRuns == 1)
        #expect(tally.childRuns == 1)

        tally.redrawParent?()
        host.render(at: Time(seconds: 1)) { _ in }
        #expect(tally.parentRuns == 2)
        #expect(tally.childRuns == 1)
    }

    /// Matches `loading ends, still empty` in `native/restaurant-app.txt` (line 9): the very first redraw of the
    /// parent must not re-evaluate an unchanged `@Environment` child wrapped in `ModifiedContent`.
    @Test func unchangedEnvironmentChildSkipsFirstParentRedraw() {
        let tally = Tally()

        let host = GraphHost()
        host.onInstantiateOutputs = { h in
            h.makeRootView(EnvironmentParent(tally: tally)) { EnvironmentParent._makeView(view: $0, inputs: $1) }
        }
        host.instantiateIfNeeded()
        host.setViewportSize(LayoutSize(width: 200, height: 200))
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(tally.parentRuns == 1)
        #expect(tally.childRuns == 1)

        tally.redrawParent?()
        host.render(at: Time(seconds: 1)) { _ in }
        #expect(tally.parentRuns == 2)
        #expect(tally.childRuns == 1)
    }
}
