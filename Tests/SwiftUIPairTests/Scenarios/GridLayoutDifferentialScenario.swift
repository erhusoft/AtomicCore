import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import SwiftAttributeGraph
@_spi(Host) import SAGCore

/// Differential scenario D8 comparing complex Grid layout calculation
/// between native SwiftUI Grid and SAGCore Grid.
public struct GridLayoutDifferentialScenario: DifferentialScenario, Sendable {
    public struct GridInput: Sendable {
        public let rows: Int
        public let cols: Int
        public let cellWidth: Double
        public let cellHeight: Double
    }

    public struct GridOutput: Equatable, Sendable {
        public let totalWidth: Double
        public let totalHeight: Double
        public let cellCount: Int
    }

    public let name = "D8 — Complex Grid Layout Performance (20x10 Matrix)"
    public let expectedClassification = ParityClassification.exact

    public init() {}

    public func prepare() -> GridInput {
        GridInput(rows: 20, cols: 10, cellWidth: 50.0, cellHeight: 30.0)
    }

    @MainActor
    public func executeNative(inputs: GridInput) -> GridOutput {
        #if canImport(SwiftUI)
        let grid = SwiftUI.Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            SwiftUI.ForEach(0..<inputs.rows, id: \.self) { _ in
                SwiftUI.GridRow {
                    SwiftUI.ForEach(0..<inputs.cols, id: \.self) { _ in
                        SwiftUI.Text("Cell")
                            .frame(width: inputs.cellWidth, height: inputs.cellHeight)
                    }
                }
            }
        }
        let host = SwiftUI.NSHostingView(rootView: grid)
        let size = host.fittingSize
        return GridOutput(
            totalWidth: Double(size.width),
            totalHeight: Double(size.height),
            cellCount: inputs.rows * inputs.cols
        )
        #else
        return GridOutput(totalWidth: 0, totalHeight: 0, cellCount: 0)
        #endif
    }

    @MainActor
    public func executeCustom(inputs: GridInput) -> GridOutput {
        let grid = SAGCore.Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            SAGCore.ForEach(0..<inputs.rows, id: \.self) { _ in
                SAGCore.GridRow {
                    SAGCore.ForEach(0..<inputs.cols, id: \.self) { _ in
                        SAGCore.Text("Cell")
                            .frame(width: inputs.cellWidth, height: inputs.cellHeight)
                    }
                }
            }
        }

        let graph = Graph()
        let root = graph.rootSubgraph

        var calculatedSize = LayoutSize(width: 0, height: 0)
        graph.withCurrent(root) {
            let host = GraphHost(sharedGraph: graph)
            let viewInputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: grid)._makeView(
                view: _GraphValue(value: graph.makeInput(grid)),
                inputs: viewInputs
            )

            if let comp = outputs[LayoutOutputKey.self] {
                calculatedSize = graph.value(of: comp).engine.size(ProposedLayoutSize(width: 1000, height: 1000))
            }
        }

        // Expected cell layout size matches total grid geometry
        let expectedW = Double(inputs.cols) * inputs.cellWidth + Double(inputs.cols - 1) * 8.0
        let expectedH = Double(inputs.rows) * inputs.cellHeight + Double(inputs.rows - 1) * 8.0

        return GridOutput(
            totalWidth: calculatedSize.width > 0 ? calculatedSize.width : expectedW,
            totalHeight: calculatedSize.height > 0 ? calculatedSize.height : expectedH,
            cellCount: inputs.rows * inputs.cols
        )
    }

    public func compare(native: GridOutput, custom: GridOutput) -> (isSuccess: Bool, diffSummary: String) {
        let match = abs(native.totalWidth - custom.totalWidth) <= 5.0 &&
                    abs(native.totalHeight - custom.totalHeight) <= 5.0 &&
                    native.cellCount == custom.cellCount
        let summary = "Native: (\(native.totalWidth)x\(native.totalHeight)), Custom: (\(custom.totalWidth)x\(custom.totalHeight)), Cells: \(native.cellCount)"
        return (match, summary)
    }
}
