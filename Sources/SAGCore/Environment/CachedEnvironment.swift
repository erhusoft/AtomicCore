import SwiftAttributeGraph

/// Linear cache of `Map<EnvironmentValues, A>` attributes keyed by `ObjectIdentifier` (`SwiftUI.CachedEnvironment`,
/// `0x1e76e5804` [O, FASE5 Resumen #3, §1 #18, DISENO-C5 §3]).
@_spi(Host) public final class CachedEnvironment {
    private let environment: Attribute<EnvironmentValues>
    private var entries: [(id: ObjectIdentifier, attribute: Any)] = []

    /// Creates a cache backed by `environment`.
    public init(environment: Attribute<EnvironmentValues>) {
        self.environment = environment
    }

    /// Returns an existing mapped attribute for `id` or creates one via `Graph.makeMap` in the current subgraph
    /// (`CachedEnvironment.attribute(id:_:)` [O, FASE5 §1 #18]).
    public func attribute<A>(
        id: ObjectIdentifier,
        comparison: ValuePolicy = .comparison(.equatableUnlessPOD),
        _ transform: @escaping (EnvironmentValues) -> A
    ) -> Attribute<A> {
        for entry in entries where entry.id == id {
            if let existing = entry.attribute as? Attribute<A> {
                return existing
            }
        }
        let mapped = environment.graph.makeMap(environment, comparison: comparison, transform)
        entries.append((id: id, attribute: mapped))
        return mapped
    }
}
