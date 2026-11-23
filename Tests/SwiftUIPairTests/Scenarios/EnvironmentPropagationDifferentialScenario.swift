import Foundation
import SwiftUI
import SwiftAttributeGraph
@_spi(Host) import SAGCore

/// Data recorded when observing environment propagation across nodes.
public struct EnvironmentPropagationResult: Equatable, Sendable {
    public var rootReadValue: Int
    public var childReadValue: Int
    public var overriddenChildReadValue: Int

    public init(rootReadValue: Int, childReadValue: Int, overriddenChildReadValue: Int) {
        self.rootReadValue = rootReadValue
        self.childReadValue = childReadValue
        self.overriddenChildReadValue = overriddenChildReadValue
    }
}

/// Key path definitions for testing environment propagation.
public struct TestEnvKey: SwiftUI.EnvironmentKey {
    public static let defaultValue: Int = 10
}

extension SwiftUI.EnvironmentValues {
    public var testValue: Int {
        get { self[TestEnvKey.self] }
        set { self[TestEnvKey.self] = newValue }
    }
}

public struct CustomTestEnvKey: SAGCore.EnvironmentKey {
    public static let defaultValue: Int = 10
}

extension SAGCore.EnvironmentValues {
    public var testValue: Int {
        get { self[CustomTestEnvKey.self] }
        set { self[CustomTestEnvKey.self] = newValue }
    }
}

/// Differential Scenario D4: Environment Values Propagation and Scoped Overrides.
public struct EnvironmentPropagationDifferentialScenario: DifferentialScenario {
    public typealias Inputs = Int // Root value injected
    public typealias NativeOutput = EnvironmentPropagationResult
    public typealias CustomOutput = EnvironmentPropagationResult

    public var name: String { "D4 — Environment Propagation and Scoped Override" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int {
        42
    }

    @MainActor
    public func executeNative(inputs: Int) -> EnvironmentPropagationResult {
        var rootVal = 0
        var childVal = 0
        var overriddenVal = 0

        struct RootReader: SwiftUI.View {
            @SwiftUI.Environment(\.testValue) var val
            let onRead: (Int) -> Void
            var body: some SwiftUI.View {
                onRead(val)
                return Color.clear
            }
        }

        struct ChildReader: SwiftUI.View {
            @SwiftUI.Environment(\.testValue) var val
            let onRead: (Int) -> Void
            var body: some SwiftUI.View {
                onRead(val)
                return Color.clear
            }
        }

        struct OverriddenReader: SwiftUI.View {
            @SwiftUI.Environment(\.testValue) var val
            let onRead: (Int) -> Void
            var body: some SwiftUI.View {
                onRead(val)
                return Color.clear
            }
        }

        let view = SwiftUI.VStack {
            RootReader { rootVal = $0 }
            ChildReader { childVal = $0 }
            OverriddenReader { overriddenVal = $0 }
                .environment(\.testValue, 999)
        }
        .environment(\.testValue, inputs)

        let hosting = NSHostingView(rootView: view)
        hosting.layout()

        return EnvironmentPropagationResult(
            rootReadValue: rootVal,
            childReadValue: childVal,
            overriddenChildReadValue: overriddenVal
        )
    }

    public func executeCustom(inputs: Int) -> EnvironmentPropagationResult {
        let graph = Graph()
        let root = graph.rootSubgraph
        var rootVal = 0
        var childVal = 0
        var overriddenVal = 0

        graph.withCurrent(root) {
            var rootEnv = SAGCore.EnvironmentValues()
            rootEnv.testValue = inputs
            let rootEnvAttr = graph.makeInput(rootEnv)

            // Child environment overriding testValue
            let overriddenEnvAttr = graph.makeRule(
                ChildEnvironment(parent: rootEnvAttr) { env in
                    env.testValue = 999
                }
            )

            rootVal = graph.value(of: rootEnvAttr).testValue
            childVal = graph.value(of: rootEnvAttr).testValue
            overriddenVal = graph.value(of: overriddenEnvAttr).testValue
        }

        return EnvironmentPropagationResult(
            rootReadValue: rootVal,
            childReadValue: childVal,
            overriddenChildReadValue: overriddenVal
        )
    }

    public func compare(native: EnvironmentPropagationResult, custom: EnvironmentPropagationResult) -> (isSuccess: Bool, diffSummary: String) {
        var diffs: [String] = []

        if native.rootReadValue != custom.rootReadValue {
            diffs.append("Root read mismatch: Native=\(native.rootReadValue), Custom=\(custom.rootReadValue)")
        }
        if native.childReadValue != custom.childReadValue {
            diffs.append("Child read mismatch: Native=\(native.childReadValue), Custom=\(custom.childReadValue)")
        }
        if native.overriddenChildReadValue != custom.overriddenChildReadValue {
            diffs.append("Overridden read mismatch: Native=\(native.overriddenChildReadValue), Custom=\(custom.overriddenChildReadValue)")
        }

        let isSuccess = diffs.isEmpty
        let summary = isSuccess
            ? "Exact parity: Root=\(custom.rootReadValue), Child=\(custom.childReadValue), Overridden=\(custom.overriddenChildReadValue)"
            : diffs.joined(separator: "\n")

        return (isSuccess, summary)
    }
}
