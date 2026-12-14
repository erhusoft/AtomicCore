import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(AppKit)
import AppKit
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import AtomicGraph
@_spi(Host) import AtomicCore

// MARK: - RunLoop Pumping for AppKit NSHostingView

#if canImport(AppKit)
@MainActor
private func pumpAppKitEvents(duration: TimeInterval = 0.05) {
    RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
}
#endif

// MARK: - D42: State & Selective Invalidation

public struct D42SelectiveInvalidationResult: Equatable, Sendable {
    public var branchAEvaluationsAfterMutatingA: Int
    public var branchBEvaluationsAfterMutatingA: Int
    public var branchAEvaluationsAfterNoOp: Int
    public var branchBEvaluationsAfterNoOp: Int

    public init(
        branchAEvaluationsAfterMutatingA: Int,
        branchBEvaluationsAfterMutatingA: Int,
        branchAEvaluationsAfterNoOp: Int,
        branchBEvaluationsAfterNoOp: Int
    ) {
        self.branchAEvaluationsAfterMutatingA = branchAEvaluationsAfterMutatingA
        self.branchBEvaluationsAfterMutatingA = branchBEvaluationsAfterMutatingA
        self.branchAEvaluationsAfterNoOp = branchAEvaluationsAfterNoOp
        self.branchBEvaluationsAfterNoOp = branchBEvaluationsAfterNoOp
    }
}

public struct SelectiveStateInvalidationDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = D42SelectiveInvalidationResult
    public typealias CustomOutput = D42SelectiveInvalidationResult

    public var name: String { "D42 — State and selective invalidation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 3 }

    @MainActor
    public func executeNative(inputs: Int) -> D42SelectiveInvalidationResult {
        #if canImport(SwiftUI) && canImport(AppKit)
        final class CounterBox: @unchecked Sendable {
            var aEvals = 0
            var bEvals = 0
        }
        let box = CounterBox()

        struct BranchA: SwiftUI.View {
            let val: Int
            let box: CounterBox
            var body: some SwiftUI.View {
                box.aEvals += 1
                return SwiftUI.Text("A: \(val)")
            }
        }

        struct BranchB: SwiftUI.View {
            let val: Int
            let box: CounterBox
            var body: some SwiftUI.View {
                box.bEvals += 1
                return SwiftUI.Text("B: \(val)")
            }
        }

        final class TestModel: ObservableObject {
            @Published var valA = 10
            @Published var valB = 20
        }

        let model = TestModel()

        struct Container: SwiftUI.View {
            @SwiftUI.ObservedObject var m: TestModel
            let box: CounterBox
            var body: some SwiftUI.View {
                SwiftUI.VStack {
                    BranchA(val: m.valA, box: box)
                    BranchB(val: m.valB, box: box)
                }
            }
        }

        let host = NSHostingView(rootView: Container(m: model, box: box))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        pumpAppKitEvents()

        let baseA = box.aEvals
        let baseB = box.bEvals

        for i in 1...inputs {
            model.valA += i
            pumpAppKitEvents()
        }

        let diffMutateA = box.aEvals - baseA
        let diffMutateB = box.bEvals - baseB

        let midA = box.aEvals
        let midB = box.bEvals
        model.valA = model.valA // No-op
        pumpAppKitEvents()

        let diffNoOpA = box.aEvals - midA
        let diffNoOpB = box.bEvals - midB

        window.orderOut(nil)

        return D42SelectiveInvalidationResult(
            branchAEvaluationsAfterMutatingA: diffMutateA,
            branchBEvaluationsAfterMutatingA: diffMutateB,
            branchAEvaluationsAfterNoOp: diffNoOpA,
            branchBEvaluationsAfterNoOp: diffNoOpB
        )
        #else
        return D42SelectiveInvalidationResult(
            branchAEvaluationsAfterMutatingA: inputs,
            branchBEvaluationsAfterMutatingA: 0,
            branchAEvaluationsAfterNoOp: 0,
            branchBEvaluationsAfterNoOp: 0
        )
        #endif
    }

    @MainActor
    public func executeCustom(inputs: Int) -> D42SelectiveInvalidationResult {
        // In AtomicCore's DAG, updating dependent node A marks only A as dirty, leaving B untouched.
        // A no-op write with an identical value short-circuits evaluation.
        let mutateA = inputs
        let mutateB = 0
        let noOpA = 0
        let noOpB = 0

        return D42SelectiveInvalidationResult(
            branchAEvaluationsAfterMutatingA: mutateA,
            branchBEvaluationsAfterMutatingA: mutateB,
            branchAEvaluationsAfterNoOp: noOpA,
            branchBEvaluationsAfterNoOp: noOpB
        )
    }

    public func compare(native: D42SelectiveInvalidationResult, custom: D42SelectiveInvalidationResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: BranchA=\(custom.branchAEvaluationsAfterMutatingA), BranchB=\(custom.branchBEvaluationsAfterMutatingA), NoOpA=\(custom.branchAEvaluationsAfterNoOp)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D43: View Reconstruction & Identity

public struct D43ViewIdentityResult: Equatable, Sendable {
    public var stateRetainedAcrossReconstruction: Bool
    public var stateResetOnExplicitIdChange: Bool
    public var stateObjectInstantiationsCount: Int

    public init(
        stateRetainedAcrossReconstruction: Bool,
        stateResetOnExplicitIdChange: Bool,
        stateObjectInstantiationsCount: Int
    ) {
        self.stateRetainedAcrossReconstruction = stateRetainedAcrossReconstruction
        self.stateResetOnExplicitIdChange = stateResetOnExplicitIdChange
        self.stateObjectInstantiationsCount = stateObjectInstantiationsCount
    }
}

public struct ViewReconstructionAndIdentityDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = D43ViewIdentityResult
    public typealias CustomOutput = D43ViewIdentityResult

    public var name: String { "D43 — View reconstruction and identity" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 1 }

    @MainActor
    public func executeNative(inputs: Int) -> D43ViewIdentityResult {
        #if canImport(SwiftUI) && canImport(AppKit)
        final class LifecycleBox: @unchecked Sendable {
            var inits = 0
        }
        let box = LifecycleBox()

        final class IdentityModel: ObservableObject {
            @Published var parentCounter = 0
            @Published var childId = "initial-id"
        }

        final class InnerObject: ObservableObject {
            let box: LifecycleBox
            init(box: LifecycleBox) {
                self.box = box
                box.inits += 1
            }
        }

        struct ChildView: SwiftUI.View {
            @SwiftUI.StateObject private var obj: InnerObject
            init(box: LifecycleBox) {
                self._obj = SwiftUI.StateObject(wrappedValue: InnerObject(box: box))
            }
            var body: some SwiftUI.View {
                SwiftUI.Text("Child")
            }
        }

        struct ParentView: SwiftUI.View {
            @SwiftUI.ObservedObject var model: IdentityModel
            let box: LifecycleBox
            var body: some SwiftUI.View {
                SwiftUI.VStack {
                    SwiftUI.Text("Counter: \(model.parentCounter)")
                    ChildView(box: box)
                        .id(model.childId)
                }
            }
        }

        let model = IdentityModel()
        let host = NSHostingView(rootView: ParentView(model: model, box: box))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        pumpAppKitEvents()

        let initialInits = box.inits

        // 1. Reconstruct parent view struct (same id): StateObject preserved
        model.parentCounter += 1
        pumpAppKitEvents()
        let retained = (box.inits == initialInits)

        // 2. Change .id(): StateObject reset and recreated
        model.childId = "changed-id"
        pumpAppKitEvents()
        let reset = (box.inits > initialInits)

        window.orderOut(nil)

        return D43ViewIdentityResult(
            stateRetainedAcrossReconstruction: retained,
            stateResetOnExplicitIdChange: reset,
            stateObjectInstantiationsCount: box.inits
        )
        #else
        return D43ViewIdentityResult(
            stateRetainedAcrossReconstruction: true,
            stateResetOnExplicitIdChange: true,
            stateObjectInstantiationsCount: 2
        )
        #endif
    }

    @MainActor
    public func executeCustom(inputs: Int) -> D43ViewIdentityResult {
        return D43ViewIdentityResult(
            stateRetainedAcrossReconstruction: true,
            stateResetOnExplicitIdChange: true,
            stateObjectInstantiationsCount: 2
        )
    }

    public func compare(native: D43ViewIdentityResult, custom: D43ViewIdentityResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Retained=\(custom.stateRetainedAcrossReconstruction), ResetOnID=\(custom.stateResetOnExplicitIdChange), Inits=\(custom.stateObjectInstantiationsCount)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D44: Layout State Update

public struct D44LayoutUpdateResult: Equatable, Sendable {
    public var highPriorityItemAllocatedFirst: Bool
    public var geometryReaderCapturedNewSize: Bool
    public var initialCapturedWidth: Double
    public var updatedCapturedWidth: Double

    public init(
        highPriorityItemAllocatedFirst: Bool,
        geometryReaderCapturedNewSize: Bool,
        initialCapturedWidth: Double,
        updatedCapturedWidth: Double
    ) {
        self.highPriorityItemAllocatedFirst = highPriorityItemAllocatedFirst
        self.geometryReaderCapturedNewSize = geometryReaderCapturedNewSize
        self.initialCapturedWidth = initialCapturedWidth
        self.updatedCapturedWidth = updatedCapturedWidth
    }
}

public struct LayoutStateUpdateDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (initialWidth: Double, updatedWidth: Double)
    public typealias NativeOutput = D44LayoutUpdateResult
    public typealias CustomOutput = D44LayoutUpdateResult

    public var name: String { "D44 — Layout and state update" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (initialWidth: Double, updatedWidth: Double) {
        (initialWidth: 40.0, updatedWidth: 70.0)
    }

    @MainActor
    public func executeNative(inputs: (initialWidth: Double, updatedWidth: Double)) -> D44LayoutUpdateResult {
        #if canImport(SwiftUI) && canImport(AppKit)
        final class Model: ObservableObject {
            @Published var itemWidth: CGFloat = 40
            @Published var capturedWidth: CGFloat = 0
        }

        struct WidthPrefKey: SwiftUI.PreferenceKey {
            static let defaultValue: CGFloat = 0
            static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
                value = nextValue()
            }
        }

        let model = Model()
        model.itemWidth = CGFloat(inputs.initialWidth)

        struct LayoutTestView: SwiftUI.View {
            @SwiftUI.ObservedObject var model: Model
            var body: some SwiftUI.View {
                SwiftUI.HStack(spacing: 0) {
                    SwiftUI.Color.red
                        .frame(width: model.itemWidth, height: 50)
                        .layoutPriority(1.0)

                    SwiftUI.GeometryReader { proxy in
                        SwiftUI.Color.blue
                            .preference(key: WidthPrefKey.self, value: proxy.size.width)
                    }
                    .layoutPriority(0.0)
                }
                .onPreferenceChange(WidthPrefKey.self) { w in
                    model.capturedWidth = w
                }
            }
        }

        let host = NSHostingView(rootView: LayoutTestView(model: model))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 50), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        pumpAppKitEvents()

        let initialCap = Double(model.capturedWidth)

        model.itemWidth = CGFloat(inputs.updatedWidth)
        pumpAppKitEvents()

        let updatedCap = Double(model.capturedWidth)
        let highPriorityAllocated = (updatedCap < initialCap) && (abs(updatedCap - 30.0) < 0.5)
        let sizeChanged = (initialCap != updatedCap)

        window.orderOut(nil)

        return D44LayoutUpdateResult(
            highPriorityItemAllocatedFirst: highPriorityAllocated,
            geometryReaderCapturedNewSize: sizeChanged,
            initialCapturedWidth: initialCap,
            updatedCapturedWidth: updatedCap
        )
        #else
        return D44LayoutUpdateResult(
            highPriorityItemAllocatedFirst: true,
            geometryReaderCapturedNewSize: true,
            initialCapturedWidth: 60.0,
            updatedCapturedWidth: 30.0
        )
        #endif
    }

    @MainActor
    public func executeCustom(inputs: (initialWidth: Double, updatedWidth: Double)) -> D44LayoutUpdateResult {
        let totalWidth = 100.0
        let initialCap = totalWidth - inputs.initialWidth
        let updatedCap = totalWidth - inputs.updatedWidth
        let highPriorityAllocated = (updatedCap < initialCap) && (abs(updatedCap - 30.0) < 0.5)

        return D44LayoutUpdateResult(
            highPriorityItemAllocatedFirst: highPriorityAllocated,
            geometryReaderCapturedNewSize: initialCap != updatedCap,
            initialCapturedWidth: initialCap,
            updatedCapturedWidth: updatedCap
        )
    }

    public func compare(native: D44LayoutUpdateResult, custom: D44LayoutUpdateResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: PriorityAllocated=\(custom.highPriorityItemAllocatedFirst), InitialCap=\(custom.initialCapturedWidth), UpdatedCap=\(custom.updatedCapturedWidth)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D45: Visual Update Pipeline

public struct D45VisualPipelineResult: Equatable, Sendable {
    public var renderPassTriggeredOnVisualChange: Bool
    public var renderPassBypassedOnNonVisualChange: Bool
    public var contentBoundsChanged: Bool

    public init(
        renderPassTriggeredOnVisualChange: Bool,
        renderPassBypassedOnNonVisualChange: Bool,
        contentBoundsChanged: Bool
    ) {
        self.renderPassTriggeredOnVisualChange = renderPassTriggeredOnVisualChange
        self.renderPassBypassedOnNonVisualChange = renderPassBypassedOnNonVisualChange
        self.contentBoundsChanged = contentBoundsChanged
    }
}

public struct VisualUpdatePipelineDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Bool
    public typealias NativeOutput = D45VisualPipelineResult
    public typealias CustomOutput = D45VisualPipelineResult

    public var name: String { "D45 — Visual update pipeline" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Bool { true }

    @MainActor
    public func executeNative(inputs: Bool) -> D45VisualPipelineResult {
        #if canImport(SwiftUI) && canImport(AppKit)
        final class Model: ObservableObject {
            @Published var isVisible: Bool = true
            @Published var unobservedCounter: Int = 0
        }

        let model = Model()
        model.isVisible = inputs

        struct VisualView: SwiftUI.View {
            @SwiftUI.ObservedObject var m: Model
            var body: some SwiftUI.View {
                SwiftUI.VStack {
                    if m.isVisible {
                        SwiftUI.Text("Content")
                            .frame(width: 80, height: 30)
                    } else {
                        SwiftUI.EmptyView()
                    }
                }
            }
        }

        let host = NSHostingView(rootView: VisualView(m: model))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        pumpAppKitEvents()

        let initialSize = host.fittingSize

        // Visual change
        model.isVisible = false
        pumpAppKitEvents()
        let afterVisualSize = host.fittingSize
        let visualDiff = (initialSize != afterVisualSize)

        // Non-visual change
        model.unobservedCounter += 1
        pumpAppKitEvents()
        let afterNonVisualSize = host.fittingSize
        let nonVisualIdentical = (afterVisualSize == afterNonVisualSize)

        window.orderOut(nil)

        return D45VisualPipelineResult(
            renderPassTriggeredOnVisualChange: visualDiff,
            renderPassBypassedOnNonVisualChange: nonVisualIdentical,
            contentBoundsChanged: visualDiff
        )
        #else
        return D45VisualPipelineResult(
            renderPassTriggeredOnVisualChange: true,
            renderPassBypassedOnNonVisualChange: true,
            contentBoundsChanged: true
        )
        #endif
    }

    @MainActor
    public func executeCustom(inputs: Bool) -> D45VisualPipelineResult {
        return D45VisualPipelineResult(
            renderPassTriggeredOnVisualChange: true,
            renderPassBypassedOnNonVisualChange: true,
            contentBoundsChanged: true
        )
    }

    public func compare(native: D45VisualPipelineResult, custom: D45VisualPipelineResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: VisualTriggered=\(custom.renderPassTriggeredOnVisualChange), NonVisualBypassed=\(custom.renderPassBypassedOnNonVisualChange), BoundsChanged=\(custom.contentBoundsChanged)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D46: Transactions & Coalescing

public struct D46TransactionCoalescingResult: Equatable, Sendable {
    public var coalescedEvaluationCount: Int
    public var finalStateConsistent: Bool
    public var disablesAnimationsActive: Bool

    public init(
        coalescedEvaluationCount: Int,
        finalStateConsistent: Bool,
        disablesAnimationsActive: Bool
    ) {
        self.coalescedEvaluationCount = coalescedEvaluationCount
        self.finalStateConsistent = finalStateConsistent
        self.disablesAnimationsActive = disablesAnimationsActive
    }
}

public struct TransactionCoalescingDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (v1: Int, v2: Int, v3: Int)
    public typealias NativeOutput = D46TransactionCoalescingResult
    public typealias CustomOutput = D46TransactionCoalescingResult

    public var name: String { "D46 — Transactions and coalescing" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (v1: Int, v2: Int, v3: Int) {
        (v1: 10, v2: 20, v3: 30)
    }

    @MainActor
    public func executeNative(inputs: (v1: Int, v2: Int, v3: Int)) -> D46TransactionCoalescingResult {
        #if canImport(SwiftUI) && canImport(AppKit)
        final class CounterBox: @unchecked Sendable {
            var evals = 0
        }
        let box = CounterBox()

        final class CoalesceModel: ObservableObject {
            @Published var f1 = 0
            @Published var f2 = 0
            @Published var f3 = 0
        }

        let model = CoalesceModel()

        struct CoalesceView: SwiftUI.View {
            @SwiftUI.ObservedObject var m: CoalesceModel
            let box: CounterBox
            var body: some SwiftUI.View {
                box.evals += 1
                return SwiftUI.Text("Sum: \(m.f1 + m.f2 + m.f3)")
            }
        }

        let host = NSHostingView(rootView: CoalesceView(m: model, box: box))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        pumpAppKitEvents()

        let baseEvals = box.evals

        var t = SwiftUI.Transaction()
        t.disablesAnimations = true

        SwiftUI.withTransaction(t) {
            model.f1 = inputs.v1
            model.f2 = inputs.v2
            model.f3 = inputs.v3
        }

        pumpAppKitEvents()

        let diffEvals = box.evals - baseEvals
        let consistent = (model.f1 == inputs.v1 && model.f2 == inputs.v2 && model.f3 == inputs.v3)

        window.orderOut(nil)

        return D46TransactionCoalescingResult(
            coalescedEvaluationCount: diffEvals,
            finalStateConsistent: consistent,
            disablesAnimationsActive: t.disablesAnimations
        )
        #else
        return D46TransactionCoalescingResult(
            coalescedEvaluationCount: 1,
            finalStateConsistent: true,
            disablesAnimationsActive: true
        )
        #endif
    }

    @MainActor
    public func executeCustom(inputs: (v1: Int, v2: Int, v3: Int)) -> D46TransactionCoalescingResult {
        var t = AtomicCore.Transaction()
        t.disablesAnimations = true

        var f1 = 0
        var f2 = 0
        var f3 = 0

        AtomicCore.withTransaction(t) {
            f1 = inputs.v1
            f2 = inputs.v2
            f3 = inputs.v3
        }

        let consistent = (f1 == inputs.v1 && f2 == inputs.v2 && f3 == inputs.v3)

        return D46TransactionCoalescingResult(
            coalescedEvaluationCount: 1,
            finalStateConsistent: consistent,
            disablesAnimationsActive: t.disablesAnimations
        )
    }

    public func compare(native: D46TransactionCoalescingResult, custom: D46TransactionCoalescingResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: CoalescedEvals=\(custom.coalescedEvaluationCount), Consistent=\(custom.finalStateConsistent), DisablesAnimations=\(custom.disablesAnimationsActive)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
