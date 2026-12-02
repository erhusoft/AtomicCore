import Testing
@_spi(Host) @testable import SAGCore
import SwiftAttributeGraph

private struct ModifierTestKey: EnvironmentKey {
    static let defaultValue: Int = 0
}

private extension EnvironmentValues {
    var modifierTestKey: Int {
        get { self[ModifierTestKey.self] }
        set { self[ModifierTestKey.self] = newValue }
    }
}

@Suite("EnvironmentModifierDynamicTests", .serialized)
@MainActor
struct EnvironmentModifierDynamicTests {

    @Test
    func environmentModifierPropagatesInitialAndUpdatedParentStateToChild() {
        final class Counters {
            var parentBodyEvaluations = 0
            var childBodyEvaluations = 0
            var childObservedValue = -1
            var setCount: ((Int) -> Void)?
        }

        struct ChildView: View {
            @Environment(\.modifierTestKey) var value
            let counters: Counters

            var body: some View {
                counters.childBodyEvaluations += 1
                counters.childObservedValue = value
                return Color.clear
            }
        }

        struct ParentView: View {
            @State var count: Int = 10
            let counters: Counters

            var body: some View {
                counters.parentBodyEvaluations += 1
                counters.setCount = { newValue in
                    count = newValue
                }
                return ChildView(counters: counters)
                    .environment(\.modifierTestKey, count)
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = Counters()

        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(ParentView(counters: counters)) { value, inputs in
                ParentView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        // 1. Initial render: child must observe 10 from parent's .environment modifier.
        host.render(at: Time(seconds: 0.0)) { _ in }
        #expect(counters.parentBodyEvaluations == 1)
        #expect(counters.childBodyEvaluations == 1)
        #expect(counters.childObservedValue == 10, "child must observe initial environment modifier value 10")

        // 2. Update parent @State to 20: child must observe updated value 20.
        counters.setCount?(20)
        host.render(at: Time(seconds: 0.1)) { _ in }
        #expect(counters.parentBodyEvaluations == 2)
        #expect(counters.childBodyEvaluations == 2)
        #expect(counters.childObservedValue == 20, "child must observe updated environment modifier value 20")
    }
}
