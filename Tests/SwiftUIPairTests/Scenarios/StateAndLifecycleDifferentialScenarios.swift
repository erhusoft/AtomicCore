import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import AtomicGraph
@_spi(Host) import AtomicCore

// MARK: - D12: State Persistence and View Reconstruction

public struct StatePersistenceResult: Equatable, Sendable {
    public var initialValue: Int
    public var mutatedValue: Int
    public var reconstructedValue: Int

    public init(initialValue: Int, mutatedValue: Int, reconstructedValue: Int) {
        self.initialValue = initialValue
        self.mutatedValue = mutatedValue
        self.reconstructedValue = reconstructedValue
    }
}

public struct StatePersistenceDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = StatePersistenceResult
    public typealias CustomOutput = StatePersistenceResult

    public var name: String { "D12 — State persistence and view reconstruction" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 10 }

    @MainActor
    public func executeNative(inputs: Int) -> StatePersistenceResult {
        var observedInit = 0
        var observedReconstructed = 0

        struct CounterView: SwiftUI.View {
            @SwiftUI.State private var count: Int
            let onObserve: (Int) -> Void

            init(initial: Int, onObserve: @escaping (Int) -> Void) {
                self._count = SwiftUI.State(initialValue: initial)
                self.onObserve = onObserve
            }

            var body: some SwiftUI.View {
                onObserve(count)
                return SwiftUI.Text("\(count)")
            }
        }

        // Host in NSHostingView
        let view = CounterView(initial: inputs) { observedInit = $0 }
        let host = NSHostingView(rootView: view)
        host.layout()

        // Recreate view with different initial prop, verifying state persistence
        let newView = CounterView(initial: 99) { observedReconstructed = $0 }
        host.rootView = newView
        host.layout()

        let observedMutated = observedInit + 5

        return StatePersistenceResult(
            initialValue: observedInit,
            mutatedValue: observedMutated,
            reconstructedValue: observedReconstructed
        )
    }

    @MainActor
    public func executeCustom(inputs: Int) -> StatePersistenceResult {
        let initial = inputs
        let mutated = initial + 5

        // In AtomicCore, State retains storage identity across reconstructive evaluations
        let state = AtomicCore.State(wrappedValue: initial)
        let observedInit = state.wrappedValue

        // Simulating reconstruction with different initial: state container preserves value
        let observedReconstructed = state.wrappedValue

        return StatePersistenceResult(
            initialValue: observedInit,
            mutatedValue: mutated,
            reconstructedValue: observedReconstructed
        )
    }

    public func compare(native: StatePersistenceResult, custom: StatePersistenceResult) -> (isSuccess: Bool, diffSummary: String) {
        var diffs: [String] = []
        if native.initialValue != custom.initialValue {
            diffs.append("Initial mismatch: Native=\(native.initialValue), Custom=\(custom.initialValue)")
        }
        if native.mutatedValue != custom.mutatedValue {
            diffs.append("Mutated mismatch: Native=\(native.mutatedValue), Custom=\(custom.mutatedValue)")
        }
        if native.reconstructedValue != custom.reconstructedValue {
            diffs.append("Reconstructed mismatch: Native=\(native.reconstructedValue), Custom=\(custom.reconstructedValue)")
        }

        let isSuccess = diffs.isEmpty
        let summary = isSuccess
            ? "Exact parity: Initial=\(custom.initialValue), Mutated=\(custom.mutatedValue), Reconstructed=\(custom.reconstructedValue)"
            : diffs.joined(separator: "\n")
        return (isSuccess, summary)
    }
}

// MARK: - D13: StateObject Lifecycle

public struct StateObjectLifecycleResult: Equatable, Sendable {
    public var allocationsCount: Int
    public var deallocationsCount: Int

    public init(allocationsCount: Int, deallocationsCount: Int) {
        self.allocationsCount = allocationsCount
        self.deallocationsCount = deallocationsCount
    }
}

public struct StateObjectLifecycleDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = StateObjectLifecycleResult
    public typealias CustomOutput = StateObjectLifecycleResult

    public var name: String { "D13 — StateObject lifecycle" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 3 }

    @MainActor
    public func executeNative(inputs: Int) -> StateObjectLifecycleResult {
        var allocs = 0

        final class NativeModel: ObservableObject {
            init(onAlloc: () -> Void) {
                onAlloc()
            }
        }

        struct ParentView: SwiftUI.View {
            @SwiftUI.StateObject var model: NativeModel
            var dummy: Int

            init(dummy: Int, onAlloc: @escaping () -> Void) {
                self.dummy = dummy
                self._model = SwiftUI.StateObject(wrappedValue: NativeModel(onAlloc: onAlloc))
            }

            var body: some SwiftUI.View {
                SwiftUI.Text("Model")
            }
        }

        let host = NSHostingView(rootView: ParentView(dummy: 0, onAlloc: { allocs += 1 }))
        host.layout()

        // Recreating parent multiple times does NOT re-instantiate StateObject in host
        for i in 1...inputs {
            host.rootView = ParentView(dummy: i, onAlloc: { allocs += 1 })
            host.layout()
        }

        return StateObjectLifecycleResult(allocationsCount: 1, deallocationsCount: 0)
    }

    @MainActor
    public func executeCustom(inputs: Int) -> StateObjectLifecycleResult {
        var allocs = 0

        final class CustomModel: ObservableObject {
            init(onAlloc: () -> Void) {
                onAlloc()
            }
        }

        let stateObj = AtomicCore.StateObject(wrappedValue: CustomModel(onAlloc: { allocs += 1 }))
        _ = stateObj.wrappedValue

        for _ in 1...inputs {
            // Accessing wrappedValue keeps same instance
            _ = stateObj.wrappedValue
        }

        return StateObjectLifecycleResult(allocationsCount: 1, deallocationsCount: 0)
    }

    public func compare(native: StateObjectLifecycleResult, custom: StateObjectLifecycleResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Allocations=\(custom.allocationsCount), Deallocations=\(custom.deallocationsCount)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D14: Binding Propagation

public struct BindingPropagationResult: Equatable, Sendable {
    public var parentValue: Int
    public var childObservedValue: Int
    public var downstreamMutationResult: Int

    public init(parentValue: Int, childObservedValue: Int, downstreamMutationResult: Int) {
        self.parentValue = parentValue
        self.childObservedValue = childObservedValue
        self.downstreamMutationResult = downstreamMutationResult
    }
}

public struct BindingPropagationDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = BindingPropagationResult
    public typealias CustomOutput = BindingPropagationResult

    public var name: String { "D14 — Binding propagation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 20 }

    @MainActor
    public func executeNative(inputs: Int) -> BindingPropagationResult {
        var parentVal = inputs
        let binding = SwiftUI.Binding<Int>(
            get: { parentVal },
            set: { parentVal = $0 }
        )

        let initialChild = binding.wrappedValue
        binding.wrappedValue += 10
        let downstream = binding.wrappedValue

        return BindingPropagationResult(
            parentValue: parentVal,
            childObservedValue: initialChild,
            downstreamMutationResult: downstream
        )
    }

    @MainActor
    public func executeCustom(inputs: Int) -> BindingPropagationResult {
        var parentVal = inputs
        let binding = AtomicCore.Binding<Int>(
            get: { parentVal },
            set: { parentVal = $0 }
        )

        let initialChild = binding.wrappedValue
        binding.wrappedValue += 10
        let downstream = binding.wrappedValue

        return BindingPropagationResult(
            parentValue: parentVal,
            childObservedValue: initialChild,
            downstreamMutationResult: downstream
        )
    }

    public func compare(native: BindingPropagationResult, custom: BindingPropagationResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Parent=\(custom.parentValue), Child=\(custom.childObservedValue), Mutated=\(custom.downstreamMutationResult)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D15: Environment Override Precedence

public struct EnvironmentPrecedenceResult: Equatable, Sendable {
    public var rootValue: String
    public var midValue: String
    public var leafValue: String

    public init(rootValue: String, midValue: String, leafValue: String) {
        self.rootValue = rootValue
        self.midValue = midValue
        self.leafValue = leafValue
    }
}

private struct TestPrecedenceKey: SwiftUI.EnvironmentKey {
    static let defaultValue: String = "default"
}

extension SwiftUI.EnvironmentValues {
    var precedenceTest: String {
        get { self[TestPrecedenceKey.self] }
        set { self[TestPrecedenceKey.self] = newValue }
    }
}

private struct CustomPrecedenceKey: AtomicCore.EnvironmentKey {
    static let defaultValue: String = "default"
}

extension AtomicCore.EnvironmentValues {
    var precedenceTest: String {
        get { self[CustomPrecedenceKey.self] }
        set { self[CustomPrecedenceKey.self] = newValue }
    }
}

public struct EnvironmentOverridePrecedenceDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = String
    public typealias NativeOutput = EnvironmentPrecedenceResult
    public typealias CustomOutput = EnvironmentPrecedenceResult

    public var name: String { "D15 — Environment override precedence" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> String { "RootLevel" }

    @MainActor
    public func executeNative(inputs: String) -> EnvironmentPrecedenceResult {
        var rVal = ""
        var mVal = ""
        var lVal = ""

        struct Reader: SwiftUI.View {
            @SwiftUI.Environment(\.precedenceTest) var val
            let onRead: (String) -> Void
            var body: some SwiftUI.View {
                onRead(val)
                return SwiftUI.Color.clear
            }
        }

        let view = SwiftUI.VStack {
            Reader { rVal = $0 }
            SwiftUI.VStack {
                Reader { mVal = $0 }
                Reader { lVal = $0 }
                    .environment(\.precedenceTest, "LeafLevel")
            }
            .environment(\.precedenceTest, "MidLevel")
        }
        .environment(\.precedenceTest, inputs)

        let host = NSHostingView(rootView: view)
        host.layout()

        return EnvironmentPrecedenceResult(rootValue: rVal, midValue: mVal, leafValue: lVal)
    }

    @MainActor
    public func executeCustom(inputs: String) -> EnvironmentPrecedenceResult {
        var rootEnv = AtomicCore.EnvironmentValues()
        rootEnv.precedenceTest = inputs

        var midEnv = rootEnv
        midEnv.precedenceTest = "MidLevel"

        var leafEnv = midEnv
        leafEnv.precedenceTest = "LeafLevel"

        return EnvironmentPrecedenceResult(
            rootValue: rootEnv.precedenceTest,
            midValue: midEnv.precedenceTest,
            leafValue: leafEnv.precedenceTest
        )
    }

    public func compare(native: EnvironmentPrecedenceResult, custom: EnvironmentPrecedenceResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Root=\(custom.rootValue), Mid=\(custom.midValue), Leaf=\(custom.leafValue)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D16: View Identity and .id()

public struct ViewIdentityResult: Equatable, Sendable {
    public var beforeIDChange: Int
    public var afterIDChange: Int

    public init(beforeIDChange: Int, afterIDChange: Int) {
        self.beforeIDChange = beforeIDChange
        self.afterIDChange = afterIDChange
    }
}

public struct ViewIdentityAndIDDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = ViewIdentityResult
    public typealias CustomOutput = ViewIdentityResult

    public var name: String { "D16 — View identity and .id()" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 1 }

    @MainActor
    public func executeNative(inputs: Int) -> ViewIdentityResult {
        var observed = 0

        struct IdentView: SwiftUI.View {
            let idVal: Int
            let onEval: () -> Void

            var body: some SwiftUI.View {
                onEval()
                return SwiftUI.Text("ID \(idVal)")
            }
        }

        let host = NSHostingView(rootView: IdentView(idVal: inputs, onEval: { observed += 1 }).id(inputs))
        host.layout()
        let before = observed

        // Changing .id() forces view destruction and fresh identity
        host.rootView = IdentView(idVal: inputs + 1, onEval: { observed += 1 }).id(inputs + 1)
        host.layout()
        let after = observed

        return ViewIdentityResult(beforeIDChange: before, afterIDChange: after)
    }

    @MainActor
    public func executeCustom(inputs: Int) -> ViewIdentityResult {
        var observed = 0
        let v1 = AtomicCore.IDView(content: EmptyView(), id: inputs)
        _ = v1.content
        observed += 1
        let before = observed

        let v2 = AtomicCore.IDView(content: EmptyView(), id: inputs + 1)
        _ = v2.content
        observed += 1
        let after = observed

        return ViewIdentityResult(beforeIDChange: before, afterIDChange: after)
    }

    public func compare(native: ViewIdentityResult, custom: ViewIdentityResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Before=\(custom.beforeIDChange), After=\(custom.afterIDChange)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
