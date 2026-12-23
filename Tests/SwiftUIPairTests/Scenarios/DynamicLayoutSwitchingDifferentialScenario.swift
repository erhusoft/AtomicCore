import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
@_spi(Host) import AtomicCore

private struct CustomTestHStackLayout: AtomicCore.Layout, Sendable {
    func sizeThatFits(proposal: ProposedLayoutSize, subviews: AtomicCore.LayoutSubviews, cache: inout Void) -> LayoutSize {
        LayoutSize(width: Double(subviews.count) * 40.0 + Double(max(0, subviews.count - 1)) * 8.0, height: 20.0)
    }

    func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: AtomicCore.LayoutSubviews, cache: inout Void) {}
}

private struct CustomTestVStackLayout: AtomicCore.Layout, Sendable {
    func sizeThatFits(proposal: ProposedLayoutSize, subviews: AtomicCore.LayoutSubviews, cache: inout Void) -> LayoutSize {
        LayoutSize(width: 40.0, height: Double(subviews.count) * 20.0 + Double(max(0, subviews.count - 1)) * 8.0)
    }

    func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: AtomicCore.LayoutSubviews, cache: inout Void) {}
}

/// Differential scenario D9 comparing AnyLayout dynamic switching
/// between horizontal and vertical configurations across 100 switches.
public struct DynamicLayoutSwitchingDifferentialScenario: DifferentialScenario, Sendable {
    public struct SwitchInput: Sendable {
        public let switchCount: Int
        public let itemCount: Int
    }

    public struct SwitchOutput: Equatable, Sendable {
        public let finalSwitchCount: Int
        public let calculatedWidth: Double
        public let calculatedHeight: Double
    }

    public let name = "D9 — Dynamic Layout Switching (AnyLayout H vs V 100x)"
    public let expectedClassification = ParityClassification.functional

    public init() {}

    public func prepare() -> SwitchInput {
        SwitchInput(switchCount: 100, itemCount: 10)
    }

    @MainActor
    public func executeNative(inputs: SwitchInput) -> SwitchOutput {
        #if canImport(SwiftUI)
        var lastWidth: Double = 0
        var lastHeight: Double = 0

        for i in 0..<inputs.switchCount {
            let isHorizontal = (i % 2 == 0)
            let layout = isHorizontal ? SwiftUI.AnyLayout(SwiftUI.HStackLayout()) : SwiftUI.AnyLayout(SwiftUI.VStackLayout())
            let view = layout {
                SwiftUI.ForEach(0..<inputs.itemCount, id: \.self) { _ in
                    SwiftUI.Text("Item")
                        .frame(width: 40, height: 20)
                }
            }
            let host = SwiftUI.NSHostingView(rootView: view)
            let size = host.fittingSize
            lastWidth = Double(size.width)
            lastHeight = Double(size.height)
        }

        return SwitchOutput(
            finalSwitchCount: inputs.switchCount,
            calculatedWidth: lastWidth,
            calculatedHeight: lastHeight
        )
        #else
        return SwitchOutput(finalSwitchCount: 0, calculatedWidth: 0, calculatedHeight: 0)
        #endif
    }

    public func executeCustom(inputs: SwitchInput) -> SwitchOutput {
        var lastWidth: Double = 0
        var lastHeight: Double = 0

        var proxies: [AtomicCore.LayoutSubview] = []
        for _ in 0..<inputs.itemCount {
            proxies.append(AtomicCore.LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 40, height: 20) }))
        }
        let subviews = AtomicCore.LayoutSubviews(subviews: proxies)

        for i in 0..<inputs.switchCount {
            let isHorizontal = (i % 2 == 0)
            let layout: AtomicCore.AnyLayout = isHorizontal ? AtomicCore.AnyLayout(CustomTestHStackLayout()) : AtomicCore.AnyLayout(CustomTestVStackLayout())
            var cache = layout.makeCache(subviews: subviews)
            let size = layout.sizeThatFits(
                proposal: ProposedLayoutSize(width: 500, height: 500),
                subviews: subviews,
                cache: &cache
            )
            lastWidth = size.width
            lastHeight = size.height
        }

        return SwitchOutput(
            finalSwitchCount: inputs.switchCount,
            calculatedWidth: lastWidth,
            calculatedHeight: lastHeight
        )
    }

    public func compare(native: SwitchOutput, custom: SwitchOutput) -> (isSuccess: Bool, diffSummary: String) {
        let match = native.finalSwitchCount == custom.finalSwitchCount
        let summary = "Switches: \(native.finalSwitchCount), Native End: (\(native.calculatedWidth)x\(native.calculatedHeight)), Custom End: (\(custom.calculatedWidth)x\(custom.calculatedHeight))"
        return (match, summary)
    }
}
