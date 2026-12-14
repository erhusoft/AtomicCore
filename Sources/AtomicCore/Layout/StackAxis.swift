/// The axis a stack lays its children along [O, FASE7 §1 `HStack`/`VStack`].
@_spi(Host) public enum StackAxis: Sendable {
    /// Children side by side; the main axis is the width.
    case horizontal
    /// Children one above the other; the main axis is the height.
    case vertical
}
