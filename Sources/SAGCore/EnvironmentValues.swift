/// Minimal environment value container for the root `GraphHost.Data.$environment` input [O, FASE2 §1.1, FASE5 §1-2].
///
/// In Apple's SwiftUICore, `EnvironmentValues` wraps an immutable `PropertyList` and an optional `PropertyList.Tracker`
/// [O, FASE5 §1]. Until C4 implements `PropertyList` and `Tracker`, this minimal value type holds an integer revision
/// seed and a display scale for host tests [?].
public struct EnvironmentValues: Equatable, Sendable {
    /// Provisional revision counter for C1 host tests [?].
    @_spi(Host) public var seed: Int

    /// Provisional display scale (`DisplayScaleKey` in `CAHostingLayer.updateEnvironment` [O, FASE5 §2]) [?].
    @_spi(Host) public var displayScale: Double

    /// Creates an empty default environment [O, FASE5 §1 `EnvironmentValues.init()`].
    public init(seed: Int = 0, displayScale: Double = 1.0) {
        self.seed = seed
        self.displayScale = displayScale
    }
}
