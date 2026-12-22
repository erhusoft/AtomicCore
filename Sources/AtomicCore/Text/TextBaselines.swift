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

    /// The baselines of `text` in a box of that size, from the measurer when it knows them.
    static func of(_ text: Text, size: LayoutSize, measurer: any PlatformTextMeasurer) -> (first: Double, last: Double) {
        if let known = measurer.baselines(of: text, width: size.width) { return known }
        let fontSize = Font.resolve(text.resolvedFont).size
        return (first(fontSize: fontSize, height: size.height), last(fontSize: fontSize, height: size.height))
    }
}
