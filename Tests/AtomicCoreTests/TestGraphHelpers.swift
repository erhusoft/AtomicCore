import AtomicGraph

extension Graph {
    var nodeCount: Int { Int(counter(for: .nodes)) }
    var liveSubgraphCount: Int { Int(counter(for: .subgraphs)) }
}

/// The size of body text on this platform, as `Font` resolves it when nothing sets one.
let bodyTextSize: Double = {
    #if os(Windows)
    16
    #else
    13
    #endif
}()

/// What the default text measurer makes of body text: each character half as wide as the size, each line a quarter
/// taller.
let bodyCharacterWidth = bodyTextSize / 2
let bodyLineHeight = bodyTextSize * 1.25

/// `value` up to the next whole pixel at a scale of 1, as a text's size is.
func wholePixels(_ value: Double) -> Double { value.rounded(.up) }
