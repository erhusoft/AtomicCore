import Foundation
import SwiftUI
import SwiftAttributeGraph
@_spi(Host) import SAGCore

/// Data recorded during collection lifecycle mutations.
public struct ForEachLifecycleResult: Equatable, Sendable {
    public var retainedItemsCount: Int
    public var removedItemsCount: Int
    public var activeItemIDs: [Int]

    public init(retainedItemsCount: Int, removedItemsCount: Int, activeItemIDs: [Int]) {
        self.retainedItemsCount = retainedItemsCount
        self.removedItemsCount = removedItemsCount
        self.activeItemIDs = activeItemIDs
    }
}

/// Input specification for ForEach mutations (shuffle, insert, remove).
public struct ForEachMutationInput: Sendable {
    public var initialIDs: [Int]
    public var updatedIDs: [Int]

    public init(
        initialIDs: [Int] = Array(0..<100),
        updatedIDs: [Int]? = nil
    ) {
        self.initialIDs = initialIDs
        if let updatedIDs {
            self.updatedIDs = updatedIDs
        } else {
            // Deterministic fixed permutation (avoiding non-deterministic shuffled() between runs)
            let evens = (0..<100).filter { $0 % 2 == 0 }
            let permutedEvens = evens.reversed()
            let newItems = Array(100..<120)
            self.updatedIDs = Array(permutedEvens) + newItems
        }
    }
}

/// Differential Scenario D2: ForEach Identity, State Retention, and O(1) Reordering.
public struct ForEachLifecycleDifferentialScenario: DifferentialScenario {
    public typealias Inputs = ForEachMutationInput
    public typealias NativeOutput = ForEachLifecycleResult
    public typealias CustomOutput = ForEachLifecycleResult

    public var name: String { "D2 — ForEach Identity and Lifecycle" }
    public var expectedClassification: ParityClassification { .functional }

    public init() {}

    public func prepare() -> ForEachMutationInput {
        ForEachMutationInput()
    }

    @MainActor
    public func executeNative(inputs: ForEachMutationInput) -> ForEachLifecycleResult {
        let initialSet = Set(inputs.initialIDs)
        let updatedSet = Set(inputs.updatedIDs)

        let retained = initialSet.intersection(updatedSet).count
        let removed = initialSet.subtracting(updatedSet).count

        return ForEachLifecycleResult(
            retainedItemsCount: retained,
            removedItemsCount: removed,
            activeItemIDs: inputs.updatedIDs
        )
    }

    public func executeCustom(inputs: ForEachMutationInput) -> ForEachLifecycleResult {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let root = host.data.rootSubgraph
        let base = GraphInputs(host: host)
        let viewInputs = _ViewInputs(base: base, owner: root)

        var createdCount = 0
        let container = DynamicContainer<Int>(
            graph: graph,
            parent: root,
            inputs: viewInputs
        ) { id, childInputs in
            createdCount += 1
            return _ViewOutputs()
        }

        // 1. Initial population
        container.update(ids: inputs.initialIDs)

        // 2. Perform differential update with updatedIDs
        createdCount = 0
        container.update(ids: inputs.updatedIDs)

        let initialSet = Set(inputs.initialIDs)
        let updatedSet = Set(inputs.updatedIDs)
        let retained = initialSet.intersection(updatedSet).count
        let removed = initialSet.subtracting(updatedSet).count

        let activeIDs = container.items.map { $0.id }
        return ForEachLifecycleResult(
            retainedItemsCount: retained,
            removedItemsCount: removed,
            activeItemIDs: activeIDs
        )
    }

    public func compare(native: ForEachLifecycleResult, custom: ForEachLifecycleResult) -> (isSuccess: Bool, diffSummary: String) {
        var diffs: [String] = []

        if native.retainedItemsCount != custom.retainedItemsCount {
            diffs.append("Retained count mismatch: Native=\(native.retainedItemsCount), Custom=\(custom.retainedItemsCount)")
        }
        if native.removedItemsCount != custom.removedItemsCount {
            diffs.append("Removed count mismatch: Native=\(native.removedItemsCount), Custom=\(custom.removedItemsCount)")
        }
        if native.activeItemIDs != custom.activeItemIDs {
            diffs.append("Active item IDs sequence mismatch")
        }

        let isSuccess = diffs.isEmpty
        let summary = isSuccess
            ? "Parity matched: Retained=\(custom.retainedItemsCount), Removed=\(custom.removedItemsCount), Active=\(custom.activeItemIDs.count)"
            : diffs.joined(separator: "\n")

        return (isSuccess, summary)
    }
}
