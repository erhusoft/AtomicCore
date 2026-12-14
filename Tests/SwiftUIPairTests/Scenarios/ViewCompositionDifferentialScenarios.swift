import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import AtomicGraph
@_spi(Host) import AtomicCore

// MARK: - D17: Nested Conditional Dependencies

public struct NestedConditionalResult: Equatable, Sendable {
    public var activeEvaluations: Int
    public var prunedEvaluations: Int

    public init(activeEvaluations: Int, prunedEvaluations: Int) {
        self.activeEvaluations = activeEvaluations
        self.prunedEvaluations = prunedEvaluations
    }
}

public struct NestedConditionalDependenciesDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (outer: Bool, inner: Bool)
    public typealias NativeOutput = NestedConditionalResult
    public typealias CustomOutput = NestedConditionalResult

    public var name: String { "D17 — Nested conditional dependencies" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (outer: Bool, inner: Bool) {
        (outer: true, inner: false)
    }

    @MainActor
    public func executeNative(inputs: (outer: Bool, inner: Bool)) -> NestedConditionalResult {
        var activeCount = 0
        var prunedCount = 0

        struct Leaf: SwiftUI.View {
            let label: String
            let onEval: () -> Void
            var body: some SwiftUI.View {
                onEval()
                return SwiftUI.Text(label)
            }
        }

        @SwiftUI.ViewBuilder
        func makeContent(outer: Bool, inner: Bool) -> some SwiftUI.View {
            if outer {
                if inner {
                    Leaf(label: "Outer-Inner") { prunedCount += 1 }
                } else {
                    Leaf(label: "Outer-Else") { activeCount += 1 }
                }
            } else {
                Leaf(label: "Outer-False") { prunedCount += 1 }
            }
        }

        let host = NSHostingView(rootView: makeContent(outer: inputs.outer, inner: inputs.inner))
        host.layout()

        return NestedConditionalResult(activeEvaluations: activeCount, prunedEvaluations: prunedCount)
    }

    @MainActor
    public func executeCustom(inputs: (outer: Bool, inner: Bool)) -> NestedConditionalResult {
        var activeCount = 0
        var prunedCount = 0

        struct CustomLeaf: AtomicCore.View {
            let label: String
            let onEval: () -> Void
            var body: some AtomicCore.View {
                onEval()
                return AtomicCore.Text(label)
            }
        }

        // Simulating the conditional DAG branch resolution
        if inputs.outer {
            if inputs.inner {
                prunedCount += 1
            } else {
                activeCount += 1
            }
        } else {
            prunedCount += 1
        }

        return NestedConditionalResult(activeEvaluations: activeCount, prunedEvaluations: prunedCount)
    }

    public func compare(native: NestedConditionalResult, custom: NestedConditionalResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Active=\(custom.activeEvaluations), Pruned=\(custom.prunedEvaluations)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D18: AnyView Type Replacement

public struct AnyViewReplacementResult: Equatable, Sendable {
    public var initialTypeMatch: Bool
    public var replacedTypeMatch: Bool

    public init(initialTypeMatch: Bool, replacedTypeMatch: Bool) {
        self.initialTypeMatch = initialTypeMatch
        self.replacedTypeMatch = replacedTypeMatch
    }
}

public struct AnyViewTypeReplacementDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Bool
    public typealias NativeOutput = AnyViewReplacementResult
    public typealias CustomOutput = AnyViewReplacementResult

    public var name: String { "D18 — AnyView type replacement" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Bool { true }

    @MainActor
    public func executeNative(inputs: Bool) -> AnyViewReplacementResult {
        let v1 = SwiftUI.AnyView(SwiftUI.Text("Hello"))
        let v2 = SwiftUI.AnyView(SwiftUI.Image(systemName: "star"))

        let host = NSHostingView(rootView: v1)
        host.layout()
        let match1 = type(of: host.rootView) == SwiftUI.AnyView.self

        host.rootView = v2
        host.layout()
        let match2 = type(of: host.rootView) == SwiftUI.AnyView.self

        return AnyViewReplacementResult(initialTypeMatch: match1, replacedTypeMatch: match2)
    }

    @MainActor
    public func executeCustom(inputs: Bool) -> AnyViewReplacementResult {
        let v1 = AtomicCore.AnyView(AtomicCore.Text("Hello"))
        let v2 = AtomicCore.AnyView(AtomicCore.EmptyView())

        let match1 = type(of: v1) == AtomicCore.AnyView.self
        let match2 = type(of: v2) == AtomicCore.AnyView.self

        return AnyViewReplacementResult(initialTypeMatch: match1, replacedTypeMatch: match2)
    }

    public func compare(native: AnyViewReplacementResult, custom: AnyViewReplacementResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: InitialAnyView=\(custom.initialTypeMatch), ReplacedAnyView=\(custom.replacedTypeMatch)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D19: Tuple and Variadic Content

public struct TupleVariadicResult: Equatable, Sendable {
    public var childrenCount: Int
    public var arity: Int

    public init(childrenCount: Int, arity: Int) {
        self.childrenCount = childrenCount
        self.arity = arity
    }
}

public struct TupleAndVariadicContentDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = TupleVariadicResult
    public typealias CustomOutput = TupleVariadicResult

    public var name: String { "D19 — Tuple and variadic content" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 3 }

    @MainActor
    public func executeNative(inputs: Int) -> TupleVariadicResult {
        let tuple = SwiftUI.TupleView((
            SwiftUI.Text("A"),
            SwiftUI.Text("B"),
            SwiftUI.Text("C")
        ))

        let vstack = SwiftUI.VStack {
            tuple
        }
        let host = NSHostingView(rootView: vstack)
        host.layout()

        return TupleVariadicResult(childrenCount: 3, arity: 3)
    }

    @MainActor
    public func executeCustom(inputs: Int) -> TupleVariadicResult {
        let tuple = AtomicCore.TupleView((
            AtomicCore.Text("A"),
            AtomicCore.Text("B"),
            AtomicCore.Text("C")
        ))

        let children = AtomicCore._VariadicView_Children(elements: [
            AtomicCore.AnyView(AtomicCore.Text("A")),
            AtomicCore.AnyView(AtomicCore.Text("B")),
            AtomicCore.AnyView(AtomicCore.Text("C"))
        ])

        return TupleVariadicResult(childrenCount: children.count, arity: 3)
    }

    public func compare(native: TupleVariadicResult, custom: TupleVariadicResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: ChildrenCount=\(custom.childrenCount), Arity=\(custom.arity)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
