import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("AnimatableValueTests")
@MainActor
struct AnimatableValueTests {
    /// C9 step 1 (DISENO-C9-ANIMACION D4): without animation the value jumps to its target in the same cycle and keeps
    /// no intermediate state.
    @Test
    func step1WithoutAnimationTheValueJumpsInTheSameCycle() {
        let graph = Graph()
        let (source, animated) = graph.rootSubgraph.apply {
            let source = Attribute(value: 1.0)
            let animated = Attribute(AnimatableValueRule(source: source))
            return (source, animated)
        }

        #expect(animated.value == 1.0)

        source.value = 5.0
        #expect(animated.value == 5.0)

        source.value = 2.0
        #expect(animated.value == 2.0)
        withExtendedLifetime(graph) {}
    }
}

@Suite("AnimatableTransactionReadTests")
@MainActor
struct AnimatableTransactionReadTests {
    final class Runs { var count = 0 }

    /// C9 step 2 (DISENO-C9-ANIMACION D1): reading the transaction creates no edge, so changing only the transaction
    /// does not run the rule again.
    @Test
    func step2ChangingOnlyTheTransactionDoesNotRerunTheRule() {
        let graph = Graph()
        let runs = Runs()
        let (source, transaction, animated) = graph.rootSubgraph.apply {
            let source = Attribute(value: 1.0)
            let transaction = Attribute(value: Transaction())
            let animated = Attribute(
                AnimatableValueRule(source: source, transaction: transaction, onUpdate: { runs.count += 1 })
            )
            return (source, transaction, animated)
        }

        #expect(animated.value == 1.0)
        #expect(runs.count == 1)

        transaction.value = Transaction(id: 7)
        #expect(animated.value == 1.0)
        #expect(runs.count == 1)

        source.value = 3.0
        #expect(animated.value == 3.0)
        #expect(runs.count == 2)
        withExtendedLifetime(graph) {}
    }
}

@Suite("AnimatableLinearTests")
@MainActor
struct AnimatableLinearTests {
    /// C9 step 3 (DISENO-C9-ANIMACION D3, D5): with a fixed-duration animation in the transaction, the value moves
    /// linearly from its previous value to the target, with time supplied by the host.
    @Test
    func step3LinearFixedDurationAnimationInterpolatesWithHostTime() {
        let graph = Graph()
        let (source, time, animated) = graph.rootSubgraph.apply {
            let source = Attribute(value: 0.0)
            let time = Attribute(value: 0.0)
            let transaction = Attribute(value: Transaction(animationDuration: 1.0))
            let animated = Attribute(
                AnimatableValueRule(source: source, transaction: transaction, time: time)
            )
            return (source, time, animated)
        }

        #expect(animated.value == 0.0)

        source.value = 10.0
        #expect(animated.value == 0.0)

        time.value = 0.5
        #expect(animated.value == 5.0)

        time.value = 1.0
        #expect(animated.value == 10.0)

        time.value = 2.0
        #expect(animated.value == 10.0)
        withExtendedLifetime(graph) {}
    }
}

@Suite("AnimatableCompletionTests")
@MainActor
struct AnimatableCompletionTests {
    final class Runs { var count = 0 }

    /// C9 step 4 (DISENO-C9-ANIMACION §6.4): once the animation is finished the rule stops depending on the host time,
    /// and the final value is the target.
    @Test
    func step4AfterCompletionTheRuleStopsRequestingUpdatesFromTime() {
        let graph = Graph()
        let runs = Runs()
        let (source, time, animated) = graph.rootSubgraph.apply {
            let source = Attribute(value: 0.0)
            let time = Attribute(value: 0.0)
            let transaction = Attribute(value: Transaction(animationDuration: 1.0))
            let animated = Attribute(
                AnimatableValueRule(source: source, transaction: transaction, time: time, onUpdate: { runs.count += 1 })
            )
            return (source, time, animated)
        }

        _ = animated.value
        source.value = 10.0
        #expect(animated.value == 0.0)
        time.value = 1.0
        #expect(animated.value == 10.0)

        // The run that finishes the animation may still read time; one more change of time then re-runs the rule
        // once to drop that dependency.
        time.value = 2.0
        #expect(animated.value == 10.0)
        let afterSettling = runs.count

        time.value = 3.0
        #expect(animated.value == 10.0)
        #expect(runs.count == afterSettling)
        withExtendedLifetime(graph) {}
    }
}

@Suite("AnimatableIsolationTests")
@MainActor
struct AnimatableIsolationTests {
    /// C9 step 5 (DISENO-C9-ANIMACION D2): two animations in the same graph keep their own state.
    @Test
    func step5TwoAnimationsDoNotShareState() {
        let graph = Graph()
        let (sourceA, sourceB, time, animatedA, plainB) = graph.rootSubgraph.apply {
            let sourceA = Attribute(value: 0.0)
            let sourceB = Attribute(value: 0.0)
            let time = Attribute(value: 0.0)
            let animatedTransaction = Attribute(value: Transaction(animationDuration: 1.0))
            let plainTransaction = Attribute(value: Transaction())
            let animatedA = Attribute(
                AnimatableValueRule(source: sourceA, transaction: animatedTransaction, time: time)
            )
            let plainB = Attribute(
                AnimatableValueRule(source: sourceB, transaction: plainTransaction, time: time)
            )
            return (sourceA, sourceB, time, animatedA, plainB)
        }

        _ = animatedA.value
        _ = plainB.value

        sourceA.value = 10.0
        sourceB.value = 10.0
        #expect(animatedA.value == 0.0)
        #expect(plainB.value == 10.0)

        time.value = 0.5
        #expect(animatedA.value == 5.0)
        #expect(plainB.value == 10.0)
        withExtendedLifetime(graph) {}
    }
}

@Suite("AnimatableDepthTests")
@MainActor
struct AnimatableDepthTests {
    /// C9 step 6 (DISENO-C9-ANIMACION §6.6): many independent animations, without recursion.
    @Test
    func step6TwentyThousandAnimationsResolveWithoutRecursion() {
        let graph = Graph()
        var rules: [Attribute<Double>] = []
        rules.reserveCapacity(20_000)
        var sources: [Attribute<Double>] = []
        sources.reserveCapacity(20_000)
        let time: Attribute<Double> = graph.rootSubgraph.apply {
            let time = Attribute(value: 0.0)
            let transaction = Attribute(value: Transaction(animationDuration: 1.0))
            for _ in 0..<20_000 {
                let source = Attribute(value: 0.0)
                sources.append(source)
                rules.append(Attribute(
                    AnimatableValueRule(source: source, transaction: transaction, time: time)
                ))
            }
            return time
        }
        for rule in rules { _ = rule.value }
        for source in sources { source.value = 10.0 }
        for rule in rules { _ = rule.value }

        time.value = 1.0
        #expect(rules[19_999].value == 10.0)
        withExtendedLifetime(graph) {}
    }
}
