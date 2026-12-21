import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

extension GraphHostTests {
    @Suite(.serialized) @MainActor
 struct EnvironmentTests {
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

        private final class Counter {
            var value = 0
        }

        private struct EnvConsumerRule: Rule {
            let childEnv: Attribute<EnvironmentValues>
            let runs: Counter
            var value: String {
                runs.value += 1
                let env = childEnv.value
                return "\(env[ScaleKey.self]):\(env[LabelKey.self])"
            }
        }

        private final class TrackedCounts {
            var rule = 0, body = 0, consumer = 0
        }

        private final class TrackedCache {
            let tracker = PropertyListTracker()
            var result = 0
            var hasCached = false
        }

        private struct TrackedReaderRule<K: EnvironmentKey>: Rule {
            let environment: Attribute<EnvironmentValues>
            let key: K.Type
            let counts: TrackedCounts
            let cache: TrackedCache
            let transform: (K.Value) -> Int

            var value: Int {
                counts.rule += 1
                let env = environment.value.withTracker(cache.tracker)
                if !cache.hasCached || cache.tracker.hasDifferentUsedValues(env.propertyList) {
                    cache.tracker.reset()
                    let trackedEnv = env.withTracker(cache.tracker)
                    let val = trackedEnv[key]
                    cache.result = transform(val)
                    cache.hasCached = true
                }
                return cache.result
            }
        }

        private struct TrackedConsumerRule: Rule {
            let reader: Attribute<Int>
            let counts: TrackedCounts

            var value: Int {
                counts.consumer += 1
                return reader.value + 1
            }
        }

        @Test func step1EnvironmentKeyPropertyListEnvironmentValuesAndChildEnvironment() {
            let sharedGraph = Graph()
            let host = GraphHost(sharedGraph: sharedGraph)
            defer { withExtendedLifetime((sharedGraph, host)) {} }

            var childRuns = 0
            let childEnv: Attribute<EnvironmentValues> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                Attribute(
                    ChildEnvironment(parent: host.data.environment) { env in
                        childRuns += 1
                        env[LabelKey.self] = "child"
                    }
                )
            }

            let consumerRuns = Counter()
            let consumer: Attribute<String> = GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                Attribute(EnvConsumerRule(childEnv: childEnv, runs: consumerRuns))
            }

            // Initial read: default ScaleKey (1) + overridden LabelKey ("child").
            #expect(consumer.value == "1:child")
            #expect(childRuns == 1)
            #expect(consumerRuns.value == 1)

            // Writing an equal EnvironmentValues (same content) cuts at the input.
            let sameRoot = EnvironmentValues()
            host.setEnvironment(sameRoot)
            #expect(consumer.value == "1:child")
            #expect(childRuns == 1, "equal content must cut at root environment")
            #expect(consumerRuns.value == 1)

            // Writing a different ScaleKey propagates through ChildEnvironment to consumer.
            var updatedRoot = EnvironmentValues()
            updatedRoot[ScaleKey.self] = 3
            host.setEnvironment(updatedRoot)
            #expect(consumer.value == "3:child")
            #expect(childRuns == 2)
            #expect(consumerRuns.value == 2)

            // Writing a new EnvironmentValues instance with the same ScaleKey = 3 propagates at the root input
            // (re-evaluating ChildEnvironment), while the downstream consumer still cuts unchanged content.
            var equalUpdatedRoot = EnvironmentValues()
            equalUpdatedRoot[ScaleKey.self] = 3
            host.setEnvironment(equalUpdatedRoot)
            #expect(consumer.value == "3:child")
            #expect(childRuns == 3)
            #expect(consumerRuns.value == 2)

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
            defer { withExtendedLifetime((sharedGraph, host)) {} }

            func makeTrackedReader<K: EnvironmentKey>(
                _ key: K.Type,
                _ counts: TrackedCounts,
                transform: @escaping (K.Value) -> Int
            ) -> Attribute<Int> {
                let cache = TrackedCache()
                return GraphHost.inScope(of: host.data.rootSubgraph, in: sharedGraph) {
                    let reader = Attribute(
                        TrackedReaderRule(
                            environment: host.data.environment,
                            key: key,
                            counts: counts,
                            cache: cache,
                            transform: transform
                        )
                    )
                    return Attribute(TrackedConsumerRule(reader: reader, counts: counts))
                }
            }

            let cScale = TrackedCounts(), cScheme = TrackedCounts(), cName = TrackedCounts()
            let rScale = makeTrackedReader(ScaleKey.self, cScale) { cScale.body += 1; return $0 * 10 }
            let rScheme = makeTrackedReader(SchemeKey.self, cScheme) { cScheme.body += 1; return $0 + 100 }
            let rName = makeTrackedReader(NameKey.self, cName) { cName.body += 1; return $0.count }

            func readAll() {
                _ = rScale.value
                _ = rScheme.value
                _ = rName.value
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
            #expect(mapped1.value == 2)

            // Environment<Value> property wrapper reads from EnvironmentValues via KeyPath.
            let envWrapper = Environment<Double>(\.displayScale)
            #expect(envWrapper.wrappedValue == 1.0)
        }
    }
}
