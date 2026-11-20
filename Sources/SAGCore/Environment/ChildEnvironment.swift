import SwiftAttributeGraph

/// A rule that derives a child ``EnvironmentValues`` from a parent environment attribute (`ChildEnvironment` in Apple's
/// SwiftUICore [O, FASE5 §2, DISENO-C5 §3]).
@_spi(Host) public struct ChildEnvironment: Rule {
    private let parent: Attribute<EnvironmentValues>
    private let transform: (inout EnvironmentValues) -> Void

    /// Creates a child environment rule reading `parent` and applying `transform`.
    @_spi(Host) public init(
        parent: Attribute<EnvironmentValues>,
        transform: @escaping (inout EnvironmentValues) -> Void
    ) {
        self.parent = parent
        self.transform = transform
    }

    /// Evaluates the transformed environment from `parent.value` [O, FASE5 §2].
    public var value: EnvironmentValues {
        var env = parent.value
        transform(&env)
        return env
    }
}
