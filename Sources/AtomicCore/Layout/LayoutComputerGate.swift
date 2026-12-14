/// The gate that decides whether a rule writes a new layout computer [O, FASE7 §3 `updateIfNotEqual`].
@_spi(Host) public enum LayoutComputerGate {
    /// Whether the rule must write `new` when the previous output was `old`.
    @_spi(Host) public static func shouldWrite(old: LayoutComputer, new: LayoutComputer) -> Bool {
        old != new
    }
}
