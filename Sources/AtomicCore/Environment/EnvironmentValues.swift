/// A collection of environment values propagated through the view graph (`SwiftUI.EnvironmentValues`, 1,300 symbols
/// [O, DISENO-FRONTERA §2, FASE5 §1 #1-6]).
///
/// Wraps an immutable ``PropertyList`` and an optional tracker (`PropertyListTracker`, added in step 2) [O, FASE5 §1 #1].
/// Equality compares `PropertyList` by content (with $O(1)$ identity fast path) so `ValuePolicy.comparison(.equatableUnlessPOD)`
/// cuts unchanged environments at inputs and `ChildEnvironment` rules [O, DISENO-C5 §5].
public struct EnvironmentValues: Equatable {
    private enum SeedKey: EnvironmentKey {
        static let defaultValue: Int = 0
    }

    private enum DisplayScaleKey: EnvironmentKey {
        static let defaultValue: Double = 1.0
    }

    private var plist: PropertyList
    private var tracker: PropertyListTracker?

    /// Creates an empty default environment (`EnvironmentValues.init()` [O, FASE5 §1 #2]).
    public init() {
        self.plist = PropertyList()
        self.tracker = nil
    }

    /// Convenience initializer preserving C1 host test compatibility.
    public init(seed: Int = 0, displayScale: Double = 1.0) {
        var list = PropertyList()
        if seed != 0 {
            list[SeedKey.self] = seed
        }
        if displayScale != 1.0 {
            list[DisplayScaleKey.self] = displayScale
        }
        self.plist = list
    }

    /// Provisional revision counter for C1 host tests [?].
    @_spi(Host) public var seed: Int {
        get { plist[SeedKey.self] }
        set { plist[SeedKey.self] = newValue }
    }

    /// Display scale (`DisplayScaleKey` in `CAHostingLayer.updateEnvironment` [O, FASE5 §2]).
    public var displayScale: Double {
        get { self[DisplayScaleKey.self] }
        set { self[DisplayScaleKey.self] = newValue }
    }

    /// How many points a pixel of the screen takes (`SwiftUI.EnvironmentValues.pixelLength`).
    public var pixelLength: Double { displayScale > 0 ? 1 / displayScale : 1 }

    /// Accesses the environment value associated with `key` (`EnvironmentValues.subscript` [O, FASE5 §1 #3-4]).
    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
        get {
            if let tracker {
                return tracker.value(for: key, in: plist)
            }
            return plist[key]
        }
        set {
            plist[key] = newValue
            if let tracker { self.tracker = tracker.writing(key) }
        }
    }

    /// Exposes the underlying `PropertyList` for `PropertyListTracker` and `ChildEnvironment`.
    @_spi(Host) public var propertyList: PropertyList {
        plist
    }

    /// Returns a copy of `self` attached to `tracker` (`EnvironmentValues.init(_:tracker:)` [O, FASE5 §1 #1]).
    @_spi(Host) public func withTracker(_ tracker: PropertyListTracker?) -> EnvironmentValues {
        var copy = self
        copy.tracker = tracker
        return copy
    }

    /// Returns a copy of `self` with any tracker removed (`EnvironmentValues.removingTracker()` [O, FASE1_INV #4]).
    @_spi(Host) public func removingTracker() -> EnvironmentValues {
        var copy = self
        copy.tracker = nil
        return copy
    }

    public static func == (lhs: EnvironmentValues, rhs: EnvironmentValues) -> Bool {
        lhs.plist.contentEquals(rhs.plist)
    }
}

extension EnvironmentValues: CustomStringConvertible {
    /// What was set, the last one first.
    public var description: String { plist.description }
}
