/// Where the baselines of a text are, estimated from its font size: the first line's ascent is taken as 0.95 of the
/// size, and the last line's descent as 0.25 of it.
enum TextBaselines {
    /// The distance from the top of the text to its first baseline.
    static func first(fontSize: Double, height: Double) -> Double {
        min(height, fontSize * 0.95)
    }

    /// The distance from the top of the text to its last baseline.
    static func last(fontSize: Double, height: Double) -> Double {
        max(0, height - fontSize * 0.25)
    }
}
