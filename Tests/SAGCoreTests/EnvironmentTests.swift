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
                    comparison: .comparison(.equatableUnlessPOD)
                )
            }

            var consumerRuns = 0
            let consumer: Attribute<String> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                sharedGraph.makeRule({
                    consumerRuns += 1
                    let env = childEnv.value
                    return "\(env[ScaleKey.self]):\(env[LabelKey.self])"
                }, comparison: .comparison(.equatableUnlessPOD))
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

            // Writing a new EnvironmentValues instance with the same ScaleKey = 3 propagates at the root input
            // (re-evaluating ChildEnvironment), while the downstream consumer still cuts unchanged content.
            var equalUpdatedRoot = EnvironmentValues()
            equalUpdatedRoot[ScaleKey.self] = 3
            host.setEnvironment(equalUpdatedRoot)
            #expect(sharedGraph.value(of: consumer) == "3:child")
            #expect(childRuns == 3)
            #expect(consumerRuns == 2)

            // EnvironmentKey._valuesEqual uses == for Equatable (mode 0x103 / ValuePolicy.comparison(.equatableAlways)).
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

        private enum SchemeKey: EnvironmentKey {
            static let defaultValue: Int = 0
        }

        private enum NameKey: EnvironmentKey {
            static let defaultValue: String = "a"
        }

        @Test func step2PropertyListTrackerEnvironmentWrapperAndCachedEnvironmentCutByKey() {
            let sharedGraph = Graph()
            let host = GraphHost(sharedGraph: sharedGraph)

            final class Counts { var rule = 0, body = 0, consumer = 0 }

            func makeTrackedReader<K: EnvironmentKey>(
                _ key: K.Type,
                _ counts: Counts,
                transform: @escaping (K.Value) -> Int
            ) -> Attribute<Int> {
                let tracker = PropertyListTracker()
                var cachedResult = 0
                var hasCached = false
                return GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                    let reader = sharedGraph.makeRule({ () -> Int in
                        counts.rule += 1
                        let env = host.data.environment.value.withTracker(tracker)
                        if !hasCached || tracker.hasDifferentUsedValues(env.propertyList) {
                            tracker.reset()
                            let trackedEnv = env.withTracker(tracker)
                            let val = trackedEnv[key]
                            cachedResult = transform(val)
                            hasCached = true
                        }
                        return cachedResult
                    }, comparison: .comparison(.equatableUnlessPOD))
                    return sharedGraph.makeRule({
                        counts.consumer += 1
                        return reader.value + 1
                    }, comparison: .comparison(.equatableUnlessPOD))
                }
            }

            let cScale = Counts(), cScheme = Counts(), cName = Counts()
            let rScale = makeTrackedReader(ScaleKey.self, cScale) { cScale.body += 1; return $0 * 10 }
            let rScheme = makeTrackedReader(SchemeKey.self, cScheme) { cScheme.body += 1; return $0 + 100 }
            let rName = makeTrackedReader(NameKey.self, cName) { cName.body += 1; return $0.count }

            func readAll() {
                _ = sharedGraph.value(of: rScale)
                _ = sharedGraph.value(of: rScheme)
                _ = sharedGraph.value(of: rName)
            }
            func snapshot() -> [Int] {
                [cScale, cScheme, cName].flatMap { [$0.rule, $0.body, $0.consumer] }
            }

            readAll()
            #expect(snapshot() == [1, 1, 1, 1, 1, 1, 1, 1, 1])

            // Changing ScaleKey re-runs the cheap check on all 3 readers, but only ScaleKey's body & consumer run.
            var env1 = EnvironmentValues()
            env1[ScaleKey.self] = 2
            host.setEnvironment(env1)
            readAll()
            #expect(snapshot() == [2, 2, 2, 2, 1, 1, 2, 1, 1])

            // Changing NameKey only runs NameKey's body & consumer.
            var env2 = env1
            env2[NameKey.self] = "abc"
            host.setEnvironment(env2)
            readAll()
            #expect(snapshot() == [3, 2, 2, 3, 1, 1, 3, 2, 2])

            // CachedEnvironment reuses the same Map attribute for the same ID and cuts downstream when projection A is equal.
            let cache = CachedEnvironment(environment: host.data.environment)
            let mapID = ObjectIdentifier(ScaleKey.self)
            let mapped1: Attribute<Int> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                cache.attribute(id: mapID) { $0[ScaleKey.self] }
            }
            let mapped2: Attribute<Int> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                cache.attribute(id: mapID) { $0[ScaleKey.self] }
            }
            #expect(mapped1 == mapped2)
            #expect(sharedGraph.value(of: mapped1) == 2)

            // Environment<Value> property wrapper reads from EnvironmentValues via KeyPath.
            let envWrapper = Environment<Double>(\.displayScale)
            #expect(envWrapper.wrappedValue == 1.0)
        }
    }
}
