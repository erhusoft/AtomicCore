import Testing
@_spi(Host) import AtomicCore

@Suite("GestureCompositionTests")
@MainActor
struct GestureCompositionTests {
    private func feed<G: GestureRecognizing>(_ gesture: inout G, _ events: [PointerEvent]) {
        for event in events { gesture.process(event) }
    }

    private let inPlaceTap: [PointerEvent] = [
        .down(LayoutPoint(x: 10, y: 10), time: 0), .up(LayoutPoint(x: 10, y: 10), time: 0.1),
    ]
    private let drag: [PointerEvent] = [
        .down(LayoutPoint(x: 10, y: 10), time: 0), .move(LayoutPoint(x: 60, y: 10), time: 0.05),
        .up(LayoutPoint(x: 60, y: 10), time: 0.1),
    ]

    /// C11 step 4 (DISENO-C11 D4): an exclusive gesture gives priority to its first child; the second only counts when
    /// the first fails.
    @Test
    func step4ExclusiveGivesPriorityToTheFirstChild() {
        var first = TapRecognizer()
        var second = TapRecognizer()
        second.maximumTravel = 100
        var exclusive = ExclusiveRecognizer(first: first, second: second)
        feed(&exclusive, inPlaceTap)
        #expect(exclusive.recognized)
        #expect(exclusive.first.recognized)

        var first2 = TapRecognizer()
        var second2 = TapRecognizer()
        second2.maximumTravel = 100
        var exclusive2 = ExclusiveRecognizer(first: first2, second: second2)
        feed(&exclusive2, drag)
        #expect(exclusive2.first.failed)
        #expect(exclusive2.second.recognized)
        #expect(exclusive2.recognized)
        _ = first
    }

    /// C11 step 4 (DISENO-C11 D4): a simultaneous gesture delivers every event to both children.
    @Test
    func step4SimultaneousDeliversEventsToBothChildren() {
        var simultaneous = SimultaneousRecognizer(first: TapRecognizer(), second: TapRecognizer())
        feed(&simultaneous, inPlaceTap)
        #expect(simultaneous.first.recognized)
        #expect(simultaneous.second.recognized)
        #expect(simultaneous.recognized)
    }
}
