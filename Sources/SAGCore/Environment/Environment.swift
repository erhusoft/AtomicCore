/// A property wrapper that reads a value from a view's environment (`SwiftUI.Environment` [O, DISENO-FRONTERA §1.4,
/// DISENO-C5 §3]).
@propertyWrapper public struct Environment<Value> {
    private let keyPath: KeyPath<EnvironmentValues, Value>

    /// Creates an environment property to read the specified key path.
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) {
        self.keyPath = keyPath
    }

    /// The current value of the environment key path (reads from default `EnvironmentValues` when not bound to a
    /// `ViewGraph` environment attribute [?]).
    public var wrappedValue: Value {
        EnvironmentValues()[keyPath: keyPath]
    }
}
