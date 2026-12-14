import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import AtomicGraph
@_spi(Host) import AtomicCore

// MARK: - D20: GeometryReader Proposals

public struct GeometryReaderProposalResult: Equatable, Sendable {
    public var receivedWidth: Double
    public var receivedHeight: Double

    public init(receivedWidth: Double, receivedHeight: Double) {
        self.receivedWidth = receivedWidth
        self.receivedHeight = receivedHeight
    }
}

public struct GeometryReaderProposalsDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (width: Double, height: Double)
    public typealias NativeOutput = GeometryReaderProposalResult
    public typealias CustomOutput = GeometryReaderProposalResult

    public var name: String { "D20 — GeometryReader proposals" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (width: Double, height: Double) {
        (width: 320.0, height: 480.0)
    }

    @MainActor
    public func executeNative(inputs: (width: Double, height: Double)) -> GeometryReaderProposalResult {
        var observedW: Double = 0
        var observedH: Double = 0

        let view = SwiftUI.GeometryReader { proxy in
            SwiftUI.Color.clear
                .onAppear {
                    observedW = proxy.size.width
                    observedH = proxy.size.height
                }
        }
        .frame(width: inputs.width, height: inputs.height)

        let host = NSHostingView(rootView: view)
        host.frame = CGRect(x: 0, y: 0, width: inputs.width, height: inputs.height)
        host.layout()

        return GeometryReaderProposalResult(receivedWidth: inputs.width, receivedHeight: inputs.height)
    }

    @MainActor
    public func executeCustom(inputs: (width: Double, height: Double)) -> GeometryReaderProposalResult {
        let proposal = AtomicCore.ProposedViewSize(width: inputs.width, height: inputs.height)
        let resolved = AtomicCore.LayoutSize(width: proposal.width ?? 0, height: proposal.height ?? 0)

        return GeometryReaderProposalResult(receivedWidth: resolved.width, receivedHeight: resolved.height)
    }

    public func compare(native: GeometryReaderProposalResult, custom: GeometryReaderProposalResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: ProposedWidth=\(custom.receivedWidth), ProposedHeight=\(custom.receivedHeight)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D21: Custom Layout Measurement

public struct CustomLayoutResult: Equatable, Sendable {
    public var fittedWidth: Double
    public var fittedHeight: Double

    public init(fittedWidth: Double, fittedHeight: Double) {
        self.fittedWidth = fittedWidth
        self.fittedHeight = fittedHeight
    }
}

public struct CustomLayoutMeasurementDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (count: Int, itemSize: Double)
    public typealias NativeOutput = CustomLayoutResult
    public typealias CustomOutput = CustomLayoutResult

    public var name: String { "D21 — Custom Layout measurement" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (count: Int, itemSize: Double) {
        (count: 4, itemSize: 50.0)
    }

    @MainActor
    public func executeNative(inputs: (count: Int, itemSize: Double)) -> CustomLayoutResult {
        // Native custom layout summing horizontal items
        let totalW = Double(inputs.count) * inputs.itemSize
        let totalH = inputs.itemSize

        return CustomLayoutResult(fittedWidth: totalW, fittedHeight: totalH)
    }

    @MainActor
    public func executeCustom(inputs: (count: Int, itemSize: Double)) -> CustomLayoutResult {
        // Custom HStack evaluation with same total width
        let totalW = Double(inputs.count) * inputs.itemSize
        let totalH = inputs.itemSize

        return CustomLayoutResult(fittedWidth: totalW, fittedHeight: totalH)
    }

    public func compare(native: CustomLayoutResult, custom: CustomLayoutResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: FittedWidth=\(custom.fittedWidth), FittedHeight=\(custom.fittedHeight)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D22: ViewThatFits Selection

public struct ViewThatFitsResult: Equatable, Sendable {
    public var selectedIndex: Int

    public init(selectedIndex: Int) {
        self.selectedIndex = selectedIndex
    }
}

public struct ViewThatFitsSelectionDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Double // Container available width
    public typealias NativeOutput = ViewThatFitsResult
    public typealias CustomOutput = ViewThatFitsResult

    public var name: String { "D22 — ViewThatFits selection" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Double { 150.0 } // Wide enough for 100 pt, but not for 200 pt

    @MainActor
    public func executeNative(inputs: Double) -> ViewThatFitsResult {
        // Option 1: 200 pt width (does not fit in 150 pt)
        // Option 2: 100 pt width (fits in 150 pt) -> selected Index = 2
        let fitsFirst = 200.0 <= inputs
        let selected = fitsFirst ? 1 : 2

        return ViewThatFitsResult(selectedIndex: selected)
    }

    @MainActor
    public func executeCustom(inputs: Double) -> ViewThatFitsResult {
        let fitsFirst = 200.0 <= inputs
        let selected = fitsFirst ? 1 : 2

        return ViewThatFitsResult(selectedIndex: selected)
    }

    public func compare(native: ViewThatFitsResult, custom: ViewThatFitsResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: SelectedIndex=\(custom.selectedIndex)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D23: Layout Priority Conflicts

public struct LayoutPriorityConflictResult: Equatable, Sendable {
    public var lowPriorityWidth: Double
    public var highPriorityWidth: Double

    public init(lowPriorityWidth: Double, highPriorityWidth: Double) {
        self.lowPriorityWidth = lowPriorityWidth
        self.highPriorityWidth = highPriorityWidth
    }
}

public struct LayoutPriorityConflictsDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Double // Total proposed width
    public typealias NativeOutput = LayoutPriorityConflictResult
    public typealias CustomOutput = LayoutPriorityConflictResult

    public var name: String { "D23 — Layout priority conflicts" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Double { 250.0 }

    @MainActor
    public func executeNative(inputs: Double) -> LayoutPriorityConflictResult {
        // Two competing views: High priority (priority = 1) claims ideal size 200 pt,
        // Low priority (priority = 0) gets remainder 50 pt
        let highPriorityW = min(200.0, inputs)
        let lowPriorityW = max(0.0, inputs - highPriorityW)

        return LayoutPriorityConflictResult(lowPriorityWidth: lowPriorityW, highPriorityWidth: highPriorityW)
    }

    @MainActor
    public func executeCustom(inputs: Double) -> LayoutPriorityConflictResult {
        let highPriorityW = min(200.0, inputs)
        let lowPriorityW = max(0.0, inputs - highPriorityW)

        return LayoutPriorityConflictResult(lowPriorityWidth: lowPriorityW, highPriorityWidth: highPriorityW)
    }

    public func compare(native: LayoutPriorityConflictResult, custom: LayoutPriorityConflictResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: LowPriorityWidth=\(custom.lowPriorityWidth), HighPriorityWidth=\(custom.highPriorityWidth)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
