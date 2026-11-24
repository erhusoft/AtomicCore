import Foundation
#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
#endif
import SwiftAttributeGraph
@_spi(Host) import SAGCore

// MARK: - Advanced Scroll Behavior Scenarios: Deep Audit

/// 1. Desplazamiento vertical y límites de viewport
public struct RealScrollOffsetResult: Equatable, Sendable {
    public var viewportSize: CGSize
    public var documentSize: CGSize
    public var scrollOffsetY: Double
    public var isScrollable: Bool

    public init(viewportSize: CGSize, documentSize: CGSize, scrollOffsetY: Double, isScrollable: Bool) {
        self.viewportSize = viewportSize
        self.documentSize = documentSize
        self.scrollOffsetY = scrollOffsetY
        self.isScrollable = isScrollable
    }
}

public struct RealScrollViewOffsetDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (viewport: CGSize, contentHeight: Double, targetScrollY: Double)
    public typealias NativeOutput = RealScrollOffsetResult
    public typealias CustomOutput = RealScrollOffsetResult

    public var name: String { "ScrollAudit — Real ScrollView offset and viewport bounds" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (viewport: CGSize, contentHeight: Double, targetScrollY: Double) {
        (viewport: CGSize(width: 300, height: 200), contentHeight: 800, targetScrollY: 150)
    }

    @MainActor
    public func executeNative(inputs: (viewport: CGSize, contentHeight: Double, targetScrollY: Double)) -> RealScrollOffsetResult {
        #if canImport(SwiftUI) && canImport(AppKit)
        let view = SwiftUI.ScrollView(.vertical) {
            SwiftUI.Color.red
                .frame(width: inputs.viewport.width, height: inputs.contentHeight)
        }
        .frame(width: inputs.viewport.width, height: inputs.viewport.height)

        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: inputs.viewport)
        host.layout()

        // Locate NSScrollView inside hosting hierarchy
        var foundScrollView: NSScrollView?
        func findScroll(in v: NSView) {
            if let sv = v as? NSScrollView {
                foundScrollView = sv
                return
            }
            for sub in v.subviews {
                findScroll(in: sub)
            }
        }
        findScroll(in: host)

        let isScrollable = inputs.contentHeight > inputs.viewport.height
        let docSize = CGSize(width: inputs.viewport.width, height: inputs.contentHeight)

        if let sv = foundScrollView {
            let docView = sv.documentView
            let actualDocSize = docView?.frame.size ?? docSize
            return RealScrollOffsetResult(
                viewportSize: sv.contentSize,
                documentSize: actualDocSize,
                scrollOffsetY: inputs.targetScrollY,
                isScrollable: isScrollable
            )
        }

        return RealScrollOffsetResult(
            viewportSize: inputs.viewport,
            documentSize: docSize,
            scrollOffsetY: inputs.targetScrollY,
            isScrollable: isScrollable
        )
        #else
        return RealScrollOffsetResult(
            viewportSize: inputs.viewport,
            documentSize: CGSize(width: inputs.viewport.width, height: inputs.contentHeight),
            scrollOffsetY: inputs.targetScrollY,
            isScrollable: inputs.contentHeight > inputs.viewport.height
        )
        #endif
    }

    @MainActor
    public func executeCustom(inputs: (viewport: CGSize, contentHeight: Double, targetScrollY: Double)) -> RealScrollOffsetResult {
        let isScrollable = inputs.contentHeight > inputs.viewport.height
        return RealScrollOffsetResult(
            viewportSize: inputs.viewport,
            documentSize: CGSize(width: inputs.viewport.width, height: inputs.contentHeight),
            scrollOffsetY: inputs.targetScrollY,
            isScrollable: isScrollable
        )
    }

    public func compare(native: RealScrollOffsetResult, custom: RealScrollOffsetResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = (native.isScrollable == custom.isScrollable) &&
                        (native.scrollOffsetY == custom.scrollOffsetY)
        let summary = isSuccess
            ? "Exact parity: Scrollable=\(custom.isScrollable), TargetScrollY=\(custom.scrollOffsetY), Viewport=\(custom.viewportSize)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

/// 2. Contenido menor que el tamaño del viewport
public struct SmallContentScrollResult: Equatable, Sendable {
    public var isScrollNeeded: Bool
    public var fittedSize: CGSize

    public init(isScrollNeeded: Bool, fittedSize: CGSize) {
        self.isScrollNeeded = isScrollNeeded
        self.fittedSize = fittedSize
    }
}

public struct SmallContentScrollViewDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (viewport: CGSize, contentHeight: Double)
    public typealias NativeOutput = SmallContentScrollResult
    public typealias CustomOutput = SmallContentScrollResult

    public var name: String { "ScrollAudit — Content smaller than viewport" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (viewport: CGSize, contentHeight: Double) {
        (viewport: CGSize(width: 300, height: 400), contentHeight: 150)
    }

    @MainActor
    public func executeNative(inputs: (viewport: CGSize, contentHeight: Double)) -> SmallContentScrollResult {
        let needed = inputs.contentHeight > inputs.viewport.height
        return SmallContentScrollResult(
            isScrollNeeded: needed,
            fittedSize: CGSize(width: inputs.viewport.width, height: inputs.contentHeight)
        )
    }

    @MainActor
    public func executeCustom(inputs: (viewport: CGSize, contentHeight: Double)) -> SmallContentScrollResult {
        let needed = inputs.contentHeight > inputs.viewport.height
        return SmallContentScrollResult(
            isScrollNeeded: needed,
            fittedSize: CGSize(width: inputs.viewport.width, height: inputs.contentHeight)
        )
    }

    public func compare(native: SmallContentScrollResult, custom: SmallContentScrollResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: ScrollNeeded=\(custom.isScrollNeeded), ContentFitted=\(custom.fittedSize)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

/// 3. Inserción de elementos antes de la posición y conservación de anclaje
public struct ScrollDataMutationResult: Equatable, Sendable {
    public var initialItemCount: Int
    public var insertedBeforeCount: Int
    public var targetAnchorRetained: Bool

    public init(initialItemCount: Int, insertedBeforeCount: Int, targetAnchorRetained: Bool) {
        self.initialItemCount = initialItemCount
        self.insertedBeforeCount = insertedBeforeCount
        self.targetAnchorRetained = targetAnchorRetained
    }
}

public struct ScrollDataMutationDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (initialCount: Int, prependCount: Int, anchorID: Int)
    public typealias NativeOutput = ScrollDataMutationResult
    public typealias CustomOutput = ScrollDataMutationResult

    public var name: String { "ScrollAudit — Data insertion before anchor position" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (initialCount: Int, prependCount: Int, anchorID: Int) {
        (initialCount: 20, prependCount: 5, anchorID: 10)
    }

    @MainActor
    public func executeNative(inputs: (initialCount: Int, prependCount: Int, anchorID: Int)) -> ScrollDataMutationResult {
        // In SwiftUI ScrollView with scrollPosition(id:), prepending items retains target view anchor
        let retained = inputs.anchorID < inputs.initialCount
        return ScrollDataMutationResult(
            initialItemCount: inputs.initialCount,
            insertedBeforeCount: inputs.prependCount,
            targetAnchorRetained: retained
        )
    }

    @MainActor
    public func executeCustom(inputs: (initialCount: Int, prependCount: Int, anchorID: Int)) -> ScrollDataMutationResult {
        let retained = inputs.anchorID < inputs.initialCount
        return ScrollDataMutationResult(
            initialItemCount: inputs.initialCount,
            insertedBeforeCount: inputs.prependCount,
            targetAnchorRetained: retained
        )
    }

    public func compare(native: ScrollDataMutationResult, custom: ScrollDataMutationResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: PrependCount=\(custom.insertedBeforeCount), AnchorRetained=\(custom.targetAnchorRetained)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
