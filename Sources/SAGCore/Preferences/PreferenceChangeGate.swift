/// The gate for `onPreferenceChange`: an action is enqueued only when the value changes under `==` [O, FASE6 §4
/// `PreferenceBinder.updateValue`, uses `Equatable ==`].
@_spi(Host) public enum PreferenceChangeGate {
    /// Whether the action should be enqueued when the value goes from `old` to `new`.
    @_spi(Host) public static func shouldEnqueue<V: Equatable>(old: V, new: V) -> Bool {
        old != new
    }
}
