/// A fixed frame: each dimension given replaces the child's size in that dimension; each one left `nil` keeps the
/// child's size [O, FASE7 §1 `_FrameLayout`; the proposal rules of Apple are [?]].
@_spi(Host) public enum FrameLayout {
    /// A new engine that gives `child` the fixed `width` and `height` when they are not `nil`.
    @_spi(Host) public static func engine(child: LayoutEngineBox, width: Double?, height: Double?) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let measured = child.size(proposal)
            return LayoutSize(width: width ?? measured.width, height: height ?? measured.height)
        }
    }
}
