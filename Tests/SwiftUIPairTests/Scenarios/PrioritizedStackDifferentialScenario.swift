import Foundation
import SwiftUI
@_spi(Host) import AtomicCore

/// Data structure recording measured layout for container and children.
public struct LayoutScenarioResult: Equatable, Sendable {
    public var containerSize: CGSize
    public var childFrames: [CGRect]

    public init(containerSize: CGSize, childFrames: [CGRect]) {
        self.containerSize = containerSize
        self.childFrames = childFrames
    }
}

/// Input specification for a stack layout scenario.
public struct LayoutStackInput: Sendable {
    public struct ChildSpec: Sendable {
        public var minSize: Double
        public var idealSize: Double
        public var maxSize: Double
        public var priority: Double

        public init(minSize: Double, idealSize: Double, maxSize: Double, priority: Double = 0.0) {
            self.minSize = minSize
            self.idealSize = idealSize
            self.maxSize = maxSize
            self.priority = priority
        }
    }

    public var proposal: CGSize
    public var spacing: Double
    public var isHorizontal: Bool
    public var children: [ChildSpec]

    public init(proposal: CGSize, spacing: Double = 8.0, isHorizontal: Bool = true, children: [ChildSpec]) {
        self.proposal = proposal
        self.spacing = spacing
        self.isHorizontal = isHorizontal
        self.children = children
    }
}

/// Differential Scenario D3: Prioritized Stack Layout (HStack/VStack with layoutPriority).
public struct PrioritizedStackDifferentialScenario: DifferentialScenario {
    public typealias Inputs = LayoutStackInput
    public typealias NativeOutput = LayoutScenarioResult
    public typealias CustomOutput = LayoutScenarioResult

    public var name: String { "D3 — Prioritized Stack Layout" }
    public var expectedClassification: ParityClassification { .withTolerance }
    public let tolerance: Double

    public init(tolerance: Double = 0.5) {
        self.tolerance = tolerance
    }

    public func prepare() -> LayoutStackInput {
        LayoutStackInput(
            proposal: CGSize(width: 500, height: 100),
            spacing: 10,
            isHorizontal: true,
            children: [
                .init(minSize: 50, idealSize: 100, maxSize: 200, priority: 0.0),
                .init(minSize: 100, idealSize: 150, maxSize: 300, priority: 1.0),
                .init(minSize: 20, idealSize: 80, maxSize: 100, priority: 0.0)
            ]
        )
    }

    public func executeNative(inputs: LayoutStackInput) -> LayoutScenarioResult {
        struct NativeBoxView: SwiftUI.View {
            let id: String
            let spec: LayoutStackInput.ChildSpec
            var body: some SwiftUI.View {
                Color.blue
                    .frame(
                        minWidth: spec.minSize,
                        idealWidth: spec.idealSize,
                        maxWidth: spec.maxSize,
                        minHeight: 50,
                        idealHeight: 50,
                        maxHeight: 50
                    )
                    .layoutPriority(spec.priority)
                    .background(GeometryReader { geo in
                        Color.clear.preference(key: ChildWidthsKey.self, value: [id: geo.size.width])
                    })
            }
        }

        struct ChildWidthsKey: SwiftUI.PreferenceKey {
            static let defaultValue: [String: Double] = [:]
            static func reduce(value: inout [String: Double], nextValue: () -> [String: Double]) {
                value.merge(nextValue()) { _, new in new }
            }
        }

        var capturedWidths: [String: Double] = [:]

        struct ContainerView: SwiftUI.View {
            let inputs: LayoutStackInput
            let onWidths: ([String: Double]) -> Void

            var body: some SwiftUI.View {
                SwiftUI.HStack(spacing: inputs.spacing) {
                    ForEach(0..<inputs.children.count, id: \.self) { idx in
                        NativeBoxView(id: "child_\(idx)", spec: inputs.children[idx])
                    }
                }
                .frame(width: inputs.proposal.width, height: inputs.proposal.height)
                .onPreferenceChange(ChildWidthsKey.self) { map in
                    onWidths(map)
                }
            }
        }

        let container = ContainerView(inputs: inputs) { widths in
            capturedWidths = widths
        }

        let hosting = NSHostingView(rootView: container)
        hosting.setFrameSize(NSSize(width: inputs.proposal.width, height: inputs.proposal.height))
        hosting.layout()

        var cursor = 0.0
        var childFrames: [CGRect] = []
        for idx in 0..<inputs.children.count {
            let w = capturedWidths["child_\(idx)"] ?? inputs.children[idx].idealSize
            childFrames.append(CGRect(x: cursor, y: 0, width: w, height: 50))
            cursor += w + inputs.spacing
        }
        let totalWidth = max(0, cursor - inputs.spacing)

        return LayoutScenarioResult(
            containerSize: CGSize(width: totalWidth, height: 50),
            childFrames: childFrames
        )
    }

    public func executeCustom(inputs: LayoutStackInput) -> LayoutScenarioResult {
        let proposed = ProposedLayoutSize(width: inputs.proposal.width, height: inputs.proposal.height)

        let prioritizedChildren = inputs.children.map { spec in
            let engine = LayoutEngineBox { proposal in
                let w = proposal.width.map { max(spec.minSize, min(spec.maxSize, $0)) } ?? spec.idealSize
                return LayoutSize(width: w, height: 50)
            }
            return PrioritizedChild(engine: engine, priority: Int(spec.priority))
        }

        let layout = PrioritizedStack.resolve(
            children: prioritizedChildren,
            spacing: inputs.spacing,
            proposal: proposed,
            axis: inputs.isHorizontal ? .horizontal : .vertical
        )

        var cursor = 0.0
        var frames: [CGRect] = []
        for w in layout.widths {
            frames.append(CGRect(x: cursor, y: 0, width: w, height: 50))
            cursor += w + inputs.spacing
        }
        let totalWidth = max(0, cursor - inputs.spacing)

        return LayoutScenarioResult(
            containerSize: CGSize(width: totalWidth, height: layout.tallest),
            childFrames: frames
        )
    }

    public func compare(native: LayoutScenarioResult, custom: LayoutScenarioResult) -> (isSuccess: Bool, diffSummary: String) {
        var diffs: [String] = []

        let widthDiff = abs(native.containerSize.width - custom.containerSize.width)
        if widthDiff > tolerance {
            diffs.append("Container width differs: Native=\(native.containerSize.width), Custom=\(custom.containerSize.width) (Δ=\(widthDiff) > \(tolerance))")
        }

        let isSuccess = diffs.isEmpty
        let summary = isSuccess
            ? "Parity matched within tolerance \(tolerance) pt: Native width=\(native.containerSize.width), Custom width=\(custom.containerSize.width)"
            : diffs.joined(separator: "\n")

        return (isSuccess, summary)
    }
}
