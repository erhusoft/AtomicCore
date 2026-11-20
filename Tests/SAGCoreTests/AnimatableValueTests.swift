import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("AnimatableValueTests")
struct AnimatableValueTests {
    /// C9 step 1 (DISENO-C9-ANIMACION D4): without animation the value jumps to its target in the same cycle and keeps
    /// no intermediate state.
    @Test
    func step1WithoutAnimationTheValueJumpsInTheSameCycle() {
        let graph = Graph()
        let source = graph.makeInput(1.0)
        let animated = graph.makeStatefulRule(AnimatableValueRule(source: source))

        #expect(graph.value(of: animated) == 1.0)

        graph.setValue(5.0, for: source)
        #expect(graph.value(of: animated) == 5.0)

        graph.setValue(2.0, for: source)
        #expect(graph.value(of: animated) == 2.0)
    }
}

@Suite("AnimatableTransactionReadTests")
struct AnimatableTransactionReadTests {
    final class Runs { var count = 0 }

    /// C9 step 2 (DISENO-C9-ANIMACION D1): reading the transaction creates no edge, so changing only the transaction
    /// does not run the rule again.
    @Test
    func step2ChangingOnlyTheTransactionDoesNotRerunTheRule() {
        let graph = Graph()
        let source = graph.makeInput(1.0)
        let transaction = graph.makeInput(Transaction())
        let runs = Runs()
        let animated = graph.makeStatefulRule(
            AnimatableValueRule(source: source, transaction: transaction, onUpdate: { runs.count += 1 })
        )

        #expect(graph.value(of: animated) == 1.0)
        #expect(runs.count == 1)

        graph.setValue(Transaction(id: 7), for: transaction)
        #expect(graph.value(of: animated) == 1.0)
        #expect(runs.count == 1)

        graph.setValue(3.0, for: source)
        #expect(graph.value(of: animated) == 3.0)
        #expect(runs.count == 2)
    }
}

@Suite("AnimatableLinearTests")
struct AnimatableLinearTests {
    /// C9 step 3 (DISENO-C9-ANIMACION D3, D5): with a fixed-duration animation in the transaction, the value moves
    /// linearly from its previous value to the target, with time supplied by the host.
    @Test
    func step3LinearFixedDurationAnimationInterpolatesWithHostTime() {
        let graph = Graph()
        let source = graph.makeInput(0.0)
        let time = graph.makeInput(0.0)
        let transaction = graph.makeInput(Transaction(animationDuration: 1.0))
        let animated = graph.makeStatefulRule(
            AnimatableValueRule(source: source, transaction: transaction, time: time)
        )

        #expect(graph.value(of: animated) == 0.0)

        graph.setValue(10.0, for: source)
        #expect(graph.value(of: animated) == 0.0)

        graph.setValue(0.5, for: time)
        #expect(graph.value(of: animated) == 5.0)

        graph.setValue(1.0, for: time)
        #expect(graph.value(of: animated) == 10.0)

        graph.setValue(2.0, for: time)
        #expect(graph.value(of: animated) == 10.0)
    }
}

@Suite("AnimatableCompletionTests")
struct AnimatableCompletionTests {
    final class Runs { var count = 0 }

    /// C9 step 4 (DISENO-C9-ANIMACION §6.4): once the animation is finished the rule stops depending on the host time,
    /// and the final value is the target.
    @Test
    func step4AfterCompletionTheRuleStopsRequestingUpdatesFromTime() {
        let graph = Graph()
        let source = graph.makeInput(0.0)
        let time = graph.makeInput(0.0)
        let transaction = graph.makeInput(Transaction(animationDuration: 1.0))
        let runs = Runs()
        let animated = graph.makeStatefulRule(
            AnimatableValueRule(source: source, transaction: transaction, time: time, onUpdate: { runs.count += 1 })
        )

        _ = graph.value(of: animated)
        graph.setValue(10.0, for: source)
        #expect(graph.value(of: animated) == 0.0)
        graph.setValue(1.0, for: time)
        #expect(graph.value(of: animated) == 10.0)

        // The run that finishes the animation may still read time; one more change of time then re-runs the rule
        // once to drop that dependency.
        graph.setValue(2.0, for: time)
        #expect(graph.value(of: animated) == 10.0)
        let afterSettling = runs.count

        graph.setValue(3.0, for: time)
        #expect(graph.value(of: animated) == 10.0)
        #expect(runs.count == afterSettling)
    }
}

@Suite("AnimatableIsolationTests")
struct AnimatableIsolationTests {
    /// C9 step 5 (DISENO-C9-ANIMACION D2): two animations in the same graph keep their own state.
    @Test
    func step5TwoAnimationsDoNotShareState() {
        let graph = Graph()
        let sourceA = graph.makeInput(0.0)
        let sourceB = graph.makeInput(0.0)
        let time = graph.makeInput(0.0)
        let animatedTransaction = graph.makeInput(Transaction(animationDuration: 1.0))
        let plainTransaction = graph.makeInput(Transaction())
        let animatedA = graph.makeStatefulRule(
            AnimatableValueRule(source: sourceA, transaction: animatedTransaction, time: time)
        )
        let plainB = graph.makeStatefulRule(
            AnimatableValueRule(source: sourceB, transaction: plainTransaction, time: time)
        )

        _ = graph.value(of: animatedA)
        _ = graph.value(of: plainB)

        graph.setValue(10.0, for: sourceA)
        graph.setValue(10.0, for: sourceB)
        #expect(graph.value(of: animatedA) == 0.0)
        #expect(graph.value(of: plainB) == 10.0)

        graph.setValue(0.5, for: time)
        #expect(graph.value(of: animatedA) == 5.0)
        #expect(graph.value(of: plainB) == 10.0)
    }
}

@Suite("AnimatableDepthTests")
struct AnimatableDepthTests {
    /// C9 step 6 (DISENO-C9-ANIMACION §6.6): many independent animations, without recursion.
    @Test
    func step6TwentyThousandAnimationsResolveWithoutRecursion() {
        let graph = Graph()
        let time = graph.makeInput(0.0)
        let transaction = graph.makeInput(Transaction(animationDuration: 1.0))
        var rules: [Attribute<Double>] = []
        rules.reserveCapacity(20_000)
        var sources: [Attribute<Double>] = []
        sources.reserveCapacity(20_000)
        for _ in 0..<20_000 {
            let source = graph.makeInput(0.0)
            sources.append(source)
            rules.append(graph.makeStatefulRule(
                AnimatableValueRule(source: source, transaction: transaction, time: time)
            ))
        }
        for rule in rules { _ = graph.value(of: rule) }
        for source in sources { graph.setValue(10.0, for: source) }
        for rule in rules { _ = graph.value(of: rule) }

        graph.setValue(1.0, for: time)
        #expect(graph.value(of: rules[19_999]) == 10.0)
    }
}
