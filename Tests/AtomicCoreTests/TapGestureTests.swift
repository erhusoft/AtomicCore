import Testing
@_spi(Host) import AtomicCore

@Suite("TapGestureTests")
@MainActor
struct TapGestureTests {
    /// C11 step 3 (DISENO-C11 D4): a tap is a press and release close to where the press started; a drag is not a tap.
    @Test
    func step3TapRecognizesAPressAndReleaseInPlaceAndRejectsADrag() {
        var tap = TapRecognizer()
        tap.process(.down(LayoutPoint(x: 10, y: 10), time: 0.0))
        tap.process(.up(LayoutPoint(x: 11, y: 10), time: 0.1))
        #expect(tap.recognized)

        var drag = TapRecognizer()
        drag.process(.down(LayoutPoint(x: 10, y: 10), time: 0.0))
        drag.process(.move(LayoutPoint(x: 60, y: 10), time: 0.05))
        drag.process(.up(LayoutPoint(x: 60, y: 10), time: 0.1))
        #expect(drag.recognized == false)
    }
}
