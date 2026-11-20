import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

extension GraphHostTests {
    @Suite(.serialized) struct EnvironmentTests {
        private enum ScaleKey: EnvironmentKey {
            static let defaultValue: Int = 1
        }

        private enum LabelKey: EnvironmentKey {
            static let defaultValue: String = "default"
        }

        private struct IgnoredTagValue: Equatable {
            var primary: Int
            var tag: Int
            static func == (lhs: IgnoredTagValue, rhs: IgnoredTagValue) -> Bool {
                lhs.primary == rhs.primary
            }
        }

        private enum CustomEqKey: EnvironmentKey {
            static let defaultValue = IgnoredTagValue(primary: 0, tag: 0)
        }

        @Test func step1EnvironmentKeyPropertyListEnvironmentValuesAndChildEnvironment() {
            let sharedGraph = Graph()
            let host = GraphHost(sharedGraph: sharedGraph)

            var childRuns = 0
            let childEnv: Attribute<EnvironmentValues> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                sharedGraph.makeRule(
                    ChildEnvironment(parent: host.data.environment) { env in
                        childRuns += 1
                        env[LabelKey.self] = "child"
                    },
                    comparison: .equatableUnlessPOD
                )
            }

            var consumerRuns = 0
            let consumer: Attribute<String> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                sharedGraph.makeRule({
                    consumerRuns += 1
                    let env = childEnv.value
                    return "\(env[ScaleKey.self]):\(env[LabelKey.self])"
                }, comparison: .equatableUnlessPOD)
            }

            // Initial read: default ScaleKey (1) + overridden LabelKey ("child").
            #expect(sharedGraph.value(of: consumer) == "1:child")
            #expect(childRuns == 1)
            #expect(consumerRuns == 1)

            // Writing an equal EnvironmentValues (same content) cuts at the input.
            let sameRoot = EnvironmentValues()
            host.setEnvironment(sameRoot)
            #expect(sharedGraph.value(of: consumer) == "1:child")
            #expect(childRuns == 1, "equal content must cut at root environment")
            #expect(consumerRuns == 1)

            // Writing a different ScaleKey propagates through ChildEnvironment to consumer.
            var updatedRoot = EnvironmentValues()
            updatedRoot[ScaleKey.self] = 3
            host.setEnvironment(updatedRoot)
            #expect(sharedGraph.value(of: consumer) == "3:child")
            #expect(childRuns == 2)
            #expect(consumerRuns == 2)

            // Writing a new EnvironmentValues with the same ScaleKey = 3 cuts at the input.
            var equalUpdatedRoot = EnvironmentValues()
            equalUpdatedRoot[ScaleKey.self] = 3
            host.setEnvironment(equalUpdatedRoot)
            #expect(sharedGraph.value(of: consumer) == "3:child")
            #expect(childRuns == 2)
            #expect(consumerRuns == 2)

            // EnvironmentKey._valuesEqual uses == for Equatable (mode 0x103 / Comparison.equatableAlways).
            #expect(CustomEqKey._valuesEqual(IgnoredTagValue(primary: 5, tag: 1), IgnoredTagValue(primary: 5, tag: 99)))
            #expect(!CustomEqKey._valuesEqual(IgnoredTagValue(primary: 5, tag: 1), IgnoredTagValue(primary: 6, tag: 1)))

            // PropertyList contentEquals and isIdentical.
            var listA = PropertyList()
            listA[ScaleKey.self] = 10
            let listB = listA
            #expect(listA.isIdentical(to: listB))
            #expect(listA.contentEquals(listB))

            var listC = PropertyList()
            listC[ScaleKey.self] = 10
            #expect(!listA.isIdentical(to: listC))
            #expect(listA.contentEquals(listC))
        }
    }
}
