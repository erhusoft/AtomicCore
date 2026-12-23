import Testing
@_spi(Host) import AtomicCore

@Suite("CoreConcreteTypesTests")
@MainActor
struct CoreConcreteTypesTests {

    @Test
    func testAnyLocationAndBase() {
        class MockLocation: AnyLocation<Int> {
            var value: Int = 42
            override func get() -> Int { value }
            override func set(_ newValue: Int) { value = newValue }
        }

        let loc = MockLocation()
        #expect(loc.get() == 42)
        loc.set(100)
        #expect(loc.get() == 100)

        let base: AnyLocationBase = loc
        #expect(base is AnyLocation<Int>)
    }

    @Test
    func testImpossibleActor() async {
        let actor = _ImpossibleActor.shared
        let isShared = await actor.checkAlive()
        #expect(isShared)
    }

    @Test
    func testRoundedRectangularShapeProtocol() {
        struct CustomRoundedRect: RoundedRectangularShape {
            var cornerRadius: Double
            func path(in rect: LayoutRect) -> Path {
                Path()
            }
            func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
                LayoutSize(width: 100, height: 100)
            }
        }

        let shape = CustomRoundedRect(cornerRadius: 12)
        #expect(shape.cornerRadius == 12)
        let rr = RoundedRectangle(cornerRadius: 8)
        #expect(rr.cornerSize.width == 8)
    }

    @Test
    func testButtonSizingCases() {
        let automatic = ButtonSizing.automatic
        let standard = ButtonSizing.standard
        let fitted = ButtonSizing.fitted

        #expect(automatic == .automatic)
        #expect(standard == .standard)
        #expect(fitted == .fitted)
        #expect(automatic != standard)
    }

    @Test
    func testLayoutPropertiesAndChirality() {
        let chiralityLeft = Chirality.left
        let chiralityRight = Chirality.right
        let chiralityNone = Chirality.none
        #expect(chiralityLeft != chiralityRight)
        #expect(chiralityNone == .none)

        var props = LayoutProperties()
        #expect(props.stackOrientation == nil)
        props.stackOrientation = .vertical
        #expect(props != LayoutProperties())
    }
}
