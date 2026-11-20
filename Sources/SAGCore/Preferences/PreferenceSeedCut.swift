/// The host's cut for preference values: a change counts only when the version seed changes [O, FASE6 §4
/// `GraphHost.updatePreferences`, compares against the last seed].
@_spi(Host) public enum PreferenceSeedCut {
    /// Whether a host must treat preferences as changed when the seed goes from `old` to `new`.
    @_spi(Host) public static func changed(from old: VersionSeed, to new: VersionSeed) -> Bool {
        old != new
    }
}
