/// A preference key: a value that a view exports and its ancestors combine with ``reduce(value:nextValue:)``
/// [O, FASE6 §1: `PreferenceKey` with `defaultValue` and `reduce`].
@_spi(Host) public protocol PreferenceKey {
    /// The type of the value exported under this key.
    associatedtype Value

    /// The value when no child exports this key.
    static var defaultValue: Value { get }

    /// Folds `nextValue` into `value`. Called in the order the children appear [O, FASE6 §3].
    static func reduce(value: inout Value, nextValue: () -> Value)
}
