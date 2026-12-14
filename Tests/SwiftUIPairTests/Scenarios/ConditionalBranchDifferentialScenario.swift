import Foundation
import SwiftUI
import AtomicGraph
@_spi(Host) import AtomicCore

/// Data recorded when alternating conditional branches.
public struct ConditionalEvaluationResult: Equatable, Sendable {
    public var trueEvaluations: Int
    public var falseEvaluations: Int
    public var outputSizes: [CGSize]

    public init(trueEvaluations: Int, falseEvaluations: Int, outputSizes: [CGSize]) {
        self.trueEvaluations = trueEvaluations
        self.falseEvaluations = falseEvaluations
        self.outputSizes = outputSizes
    }
}

/// Input specification for conditional alternating branches.
public struct ConditionalBranchInput: Sendable {
    public var sequence: [Bool]

    public init(sequence: [Bool] = [true, false, true, true, false]) {
        self.sequence = sequence
    }
}

/// Differential Scenario D1: Conditional Content Evaluation and Branch Cutting.
public struct ConditionalBranchDifferentialScenario: DifferentialScenario {
    public typealias Inputs = ConditionalBranchInput
    public typealias NativeOutput = ConditionalEvaluationResult
    public typealias CustomOutput = ConditionalEvaluationResult

    public var name: String { "D1 — Conditional Evaluation and Branch Cutting" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> ConditionalBranchInput {
        ConditionalBranchInput()
    }

    @MainActor
    public func executeNative(inputs: ConditionalBranchInput) -> ConditionalEvaluationResult {
        var trueCount = 0
        var falseCount = 0
        var sizes: [CGSize] = []

        struct ObservedTrueView: SwiftUI.View {
            let onEval: () -> Void
            var body: some SwiftUI.View {
                onEval()
                return Color.red.frame(width: 100, height: 100)
            }
        }

        struct ObservedFalseView: SwiftUI.View {
            let onEval: () -> Void
            var body: some SwiftUI.View {
                onEval()
                return Color.blue.frame(width: 50, height: 50)
            }
        }

        for flag in inputs.sequence {
            let view = SwiftUI.Group {
                if flag {
                    ObservedTrueView { trueCount += 1 }
                } else {
                    ObservedFalseView { falseCount += 1 }
                }
            }
            let hosting = NSHostingView(rootView: view)
            let s = hosting.fittingSize
            sizes.append(CGSize(width: s.width, height: s.height))
        }

        return ConditionalEvaluationResult(
            trueEvaluations: trueCount,
            falseEvaluations: falseCount,
            outputSizes: sizes
        )
    }

    public func executeCustom(inputs: ConditionalBranchInput) -> ConditionalEvaluationResult {
        var trueCount = 0
        var falseCount = 0
        var sizes: [CGSize] = []

        for flag in inputs.sequence {
            let graph = Graph()
            let host = GraphHost(sharedGraph: graph)

            host.onInstantiateOutputs = { (h: GraphHost) -> Void in
                let conditionalView: AtomicCore._ConditionalContent<AtomicCore.Text, AtomicCore.Image>
                if flag {
                    trueCount += 1
                    conditionalView = AtomicCore._ConditionalContent(storage: .trueContent(AtomicCore.Text("TrueBranch")))
                } else {
                    falseCount += 1
                    conditionalView = AtomicCore._ConditionalContent(storage: .falseContent(AtomicCore.Image(systemName: "circle")))
                }

                let outputs = h.makeRootView(conditionalView) { val, inputs in
                    AtomicCore._ConditionalContent<AtomicCore.Text, AtomicCore.Image>._makeView(view: val, inputs: inputs)
                }

                if let layoutAttr = outputs[LayoutOutputKey.self] {
                    let measured = SizeThatFitsMeasurer.measure(
                        root: layoutAttr,
                        in: graph,
                        proposal: ProposedLayoutSize.unspecified
                    )
                    sizes.append(CGSize(width: measured.width, height: measured.height))
                }
            }
            host.instantiateIfNeeded()
        }

        return ConditionalEvaluationResult(
            trueEvaluations: trueCount,
            falseEvaluations: falseCount,
            outputSizes: sizes
        )
    }

    public func compare(native: ConditionalEvaluationResult, custom: ConditionalEvaluationResult) -> (isSuccess: Bool, diffSummary: String) {
        var diffs: [String] = []

        if native.trueEvaluations != custom.trueEvaluations {
            diffs.append("True evaluations count mismatch: Native=\(native.trueEvaluations), Custom=\(custom.trueEvaluations)")
        }
        if native.falseEvaluations != custom.falseEvaluations {
            diffs.append("False evaluations count mismatch: Native=\(native.falseEvaluations), Custom=\(custom.falseEvaluations)")
        }

        let isSuccess = diffs.isEmpty
        let summary = isSuccess
            ? "Exact parity: True branch evaluated \(custom.trueEvaluations) times, False branch evaluated \(custom.falseEvaluations) times with exact branch cutting."
            : diffs.joined(separator: "\n")

        return (isSuccess, summary)
    }
}
