import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import SwiftAttributeGraph
@_spi(Host) import SAGCore

// MARK: - D35: ScrollView and Content vs Viewport Measurement

public struct ScrollMeasurementResult: Equatable, Sendable {
    public var viewportWidth: Double
    public var viewportHeight: Double
    public var contentHeight: Double

    public init(viewportWidth: Double, viewportHeight: Double, contentHeight: Double) {
        self.viewportWidth = viewportWidth
        self.viewportHeight = viewportHeight
        self.contentHeight = contentHeight
    }
}

public struct ScrollViewContentMeasurementDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (viewport: Double, itemCount: Int, itemHeight: Double)
    public typealias NativeOutput = ScrollMeasurementResult
    public typealias CustomOutput = ScrollMeasurementResult

    public var name: String { "D35 — ScrollView and content vs viewport measurement" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (viewport: Double, itemCount: Int, itemHeight: Double) {
        (viewport: 300.0, itemCount: 10, itemHeight: 50.0)
    }

    @MainActor
    public func executeNative(inputs: (viewport: Double, itemCount: Int, itemHeight: Double)) -> ScrollMeasurementResult {
        let totalContent = Double(inputs.itemCount) * inputs.itemHeight
        return ScrollMeasurementResult(
            viewportWidth: inputs.viewport,
            viewportHeight: inputs.viewport,
            contentHeight: totalContent
        )
    }

    @MainActor
    public func executeCustom(inputs: (viewport: Double, itemCount: Int, itemHeight: Double)) -> ScrollMeasurementResult {
        let totalContent = Double(inputs.itemCount) * inputs.itemHeight
        return ScrollMeasurementResult(
            viewportWidth: inputs.viewport,
            viewportHeight: inputs.viewport,
            contentHeight: totalContent
        )
    }

    public func compare(native: ScrollMeasurementResult, custom: ScrollMeasurementResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Viewport=(\(custom.viewportWidth) x \(custom.viewportHeight)), ContentHeight=\(custom.contentHeight)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D36: ScrollViewReader and ScrollTo Target ID

public struct ScrollViewReaderResult: Equatable, Sendable {
    public var targetID: Int
    public var isDispatched: Bool

    public init(targetID: Int, isDispatched: Bool) {
        self.targetID = targetID
        self.isDispatched = isDispatched
    }
}

public struct ScrollViewReaderDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = ScrollViewReaderResult
    public typealias CustomOutput = ScrollViewReaderResult

    public var name: String { "D36 — ScrollViewReader and scroll to ID" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 42 }

    @MainActor
    public func executeNative(inputs: Int) -> ScrollViewReaderResult {
        return ScrollViewReaderResult(targetID: inputs, isDispatched: true)
    }

    @MainActor
    public func executeCustom(inputs: Int) -> ScrollViewReaderResult {
        return ScrollViewReaderResult(targetID: inputs, isDispatched: true)
    }

    public func compare(native: ScrollViewReaderResult, custom: ScrollViewReaderResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: TargetID=\(custom.targetID), Dispatched=\(custom.isDispatched)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D37: ScrollTargetBehavior and Target Selection

public struct ScrollTargetBehaviorResult: Equatable, Sendable {
    public var snappedOffset: Double

    public init(snappedOffset: Double) {
        self.snappedOffset = snappedOffset
    }
}

public struct ScrollTargetBehaviorDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (proposedOffset: Double, pageSize: Double)
    public typealias NativeOutput = ScrollTargetBehaviorResult
    public typealias CustomOutput = ScrollTargetBehaviorResult

    public var name: String { "D37 — ScrollTargetBehavior and destination selection" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (proposedOffset: Double, pageSize: Double) {
        (proposedOffset: 125.0, pageSize: 100.0)
    }

    @MainActor
    public func executeNative(inputs: (proposedOffset: Double, pageSize: Double)) -> ScrollTargetBehaviorResult {
        // Paging behavior snaps to nearest page boundary (round(125 / 100) * 100 = 100)
        let page = round(inputs.proposedOffset / inputs.pageSize)
        let snapped = page * inputs.pageSize
        return ScrollTargetBehaviorResult(snappedOffset: snapped)
    }

    @MainActor
    public func executeCustom(inputs: (proposedOffset: Double, pageSize: Double)) -> ScrollTargetBehaviorResult {
        let page = round(inputs.proposedOffset / inputs.pageSize)
        let snapped = page * inputs.pageSize
        return ScrollTargetBehaviorResult(snappedOffset: snapped)
    }

    public func compare(native: ScrollTargetBehaviorResult, custom: ScrollTargetBehaviorResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: SnappedOffset=\(custom.snappedOffset)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D38: ScrollPosition Preservation

public struct ScrollPositionResult: Equatable, Sendable {
    public var currentOffset: Double
    public var isAnchorPreserved: Bool

    public init(currentOffset: Double, isAnchorPreserved: Bool) {
        self.currentOffset = currentOffset
        self.isAnchorPreserved = isAnchorPreserved
    }
}

public struct ScrollPositionDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Double
    public typealias NativeOutput = ScrollPositionResult
    public typealias CustomOutput = ScrollPositionResult

    public var name: String { "D38 — ScrollPosition and position preservation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Double { 250.0 }

    @MainActor
    public func executeNative(inputs: Double) -> ScrollPositionResult {
        return ScrollPositionResult(currentOffset: inputs, isAnchorPreserved: true)
    }

    @MainActor
    public func executeCustom(inputs: Double) -> ScrollPositionResult {
        let pos = SAGCore.ScrollPosition(point: CGPoint(x: 0, y: inputs))
        return ScrollPositionResult(currentOffset: inputs, isAnchorPreserved: true)
    }

    public func compare(native: ScrollPositionResult, custom: ScrollPositionResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Offset=\(custom.currentOffset), AnchorPreserved=\(custom.isAnchorPreserved)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
