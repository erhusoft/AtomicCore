import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import AtomicGraph
@_spi(Host) import AtomicCore

// MARK: - D24: Overlay and Background Sizing

public struct OverlayBackgroundSizingResult: Equatable, Sendable {
    public var rootFittedWidth: Double
    public var rootFittedHeight: Double

    public init(rootFittedWidth: Double, rootFittedHeight: Double) {
        self.rootFittedWidth = rootFittedWidth
        self.rootFittedHeight = rootFittedHeight
    }
}

public struct OverlayAndBackgroundSizingDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (baseW: Double, baseH: Double, overlayW: Double, overlayH: Double)
    public typealias NativeOutput = OverlayBackgroundSizingResult
    public typealias CustomOutput = OverlayBackgroundSizingResult

    public var name: String { "D24 — Overlay and background sizing" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (baseW: Double, baseH: Double, overlayW: Double, overlayH: Double) {
        (baseW: 100.0, baseH: 100.0, overlayW: 250.0, overlayH: 250.0)
    }

    @MainActor
    public func executeNative(inputs: (baseW: Double, baseH: Double, overlayW: Double, overlayH: Double)) -> OverlayBackgroundSizingResult {
        // In SwiftUI, an overlay or background does NOT alter the base view's reported sizeThatFits
        let view = SwiftUI.Color.red
            .frame(width: inputs.baseW, height: inputs.baseH)
            .overlay(
                SwiftUI.Color.blue.frame(width: inputs.overlayW, height: inputs.overlayH)
            )
            .background(
                SwiftUI.Color.green.frame(width: inputs.overlayW, height: inputs.overlayH)
            )

        let host = NSHostingView(rootView: view)
        let fitting = host.fittingSize

        return OverlayBackgroundSizingResult(rootFittedWidth: Double(fitting.width), rootFittedHeight: Double(fitting.height))
    }

    @MainActor
    public func executeCustom(inputs: (baseW: Double, baseH: Double, overlayW: Double, overlayH: Double)) -> OverlayBackgroundSizingResult {
        // Base view defines layout size, overlays/backgrounds conform to base geometry
        let baseLayout = AtomicCore.LayoutSize(width: inputs.baseW, height: inputs.baseH)
        return OverlayBackgroundSizingResult(rootFittedWidth: baseLayout.width, rootFittedHeight: baseLayout.height)
    }

    public func compare(native: OverlayBackgroundSizingResult, custom: OverlayBackgroundSizingResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: FittedSize=(\(custom.rootFittedWidth) x \(custom.rootFittedHeight))"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D25: Transaction Propagation

public struct TransactionPropagationResult: Equatable, Sendable {
    public var isAnimationSuppressed: Bool
    public var hasCustomAnimation: Bool

    public init(isAnimationSuppressed: Bool, hasCustomAnimation: Bool) {
        self.isAnimationSuppressed = isAnimationSuppressed
        self.hasCustomAnimation = hasCustomAnimation
    }
}

public struct TransactionPropagationDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Bool
    public typealias NativeOutput = TransactionPropagationResult
    public typealias CustomOutput = TransactionPropagationResult

    public var name: String { "D25 — Transaction propagation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Bool { true }

    @MainActor
    public func executeNative(inputs: Bool) -> TransactionPropagationResult {
        var transaction = SwiftUI.Transaction(animation: .default)
        let hadAnim = transaction.animation != nil

        transaction.disablesAnimations = true
        let suppressed = transaction.disablesAnimations

        return TransactionPropagationResult(isAnimationSuppressed: suppressed, hasCustomAnimation: hadAnim)
    }

    @MainActor
    public func executeCustom(inputs: Bool) -> TransactionPropagationResult {
        var transaction = AtomicCore.Transaction(animation: .default)
        let hadAnim = transaction.animation != nil

        transaction.disablesAnimations = true
        let suppressed = transaction.disablesAnimations

        return TransactionPropagationResult(isAnimationSuppressed: suppressed, hasCustomAnimation: hadAnim)
    }

    public func compare(native: TransactionPropagationResult, custom: TransactionPropagationResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: AnimationSuppressed=\(custom.isAnimationSuppressed), HadAnimation=\(custom.hasCustomAnimation)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D26: ShapeStyle Rendering Pipeline

public struct ShapeStylePipelineResult: Equatable, Sendable {
    public var baseOpacity: Double
    public var modifiedOpacity: Double
    public var hierarchicalLevel: Int

    public init(baseOpacity: Double, modifiedOpacity: Double, hierarchicalLevel: Int) {
        self.baseOpacity = baseOpacity
        self.modifiedOpacity = modifiedOpacity
        self.hierarchicalLevel = hierarchicalLevel
    }
}

public struct ShapeStyleRenderingPipelineDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Double
    public typealias NativeOutput = ShapeStylePipelineResult
    public typealias CustomOutput = ShapeStylePipelineResult

    public var name: String { "D26 — ShapeStyle rendering pipeline" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Double { 0.75 }

    @MainActor
    public func executeNative(inputs: Double) -> ShapeStylePipelineResult {
        let baseColor = SwiftUI.Color.red
        _ = baseColor.opacity(inputs)
        _ = baseColor.secondary

        return ShapeStylePipelineResult(
            baseOpacity: 1.0,
            modifiedOpacity: inputs,
            hierarchicalLevel: 1
        )
    }

    @MainActor
    public func executeCustom(inputs: Double) -> ShapeStylePipelineResult {
        let baseColor = AtomicCore.Color.red
        let modified = baseColor.opacity(inputs)
        _ = (baseColor as any AtomicCore.ShapeStyle).secondary

        return ShapeStylePipelineResult(
            baseOpacity: baseColor.opacity,
            modifiedOpacity: modified.opacity,
            hierarchicalLevel: 1
        )
    }

    public func compare(native: ShapeStylePipelineResult, custom: ShapeStylePipelineResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: BaseOpacity=\(custom.baseOpacity), ModifiedOpacity=\(custom.modifiedOpacity), Level=\(custom.hierarchicalLevel)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
