import Testing
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
@testable import AtomicCore

@Suite("AnyShapeAndTransitionTests")
@MainActor
struct AnyShapeAndTransitionTests {
    @Test
    func testAnyShapeErasedPath() {
        let circle = Circle()
        let anyShape = AnyShape(circle)

        let rect = LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100))
        let path = anyShape.path(in: rect)
        #expect(!path.isEmpty)

        let size = anyShape.sizeThatFits(ProposedLayoutSize(width: 100, height: 100))
        #expect(size.width == 100)
        #expect(size.height == 100)
    }

    @Test
    func testAnyShapeStyleAndAnyGradient() {
        let style = AnyShapeStyle(Color.red)
        let _ = style

        let gradient = Color.blue.gradient
        #expect(gradient.stops.count == 2)
    }

    @Test
    func testContentShapeKindsOptionSet() {
        let kinds: ContentShapeKinds = [.interaction, .hover]
        #expect(kinds.contains(.interaction))
        #expect(kinds.contains(.hover))
        #expect(!kinds.contains(.dragPreview))
    }

    @Test
    func testContentTransitionAndContainerRelativeShape() {
        #expect(ContentTransition.identity != ContentTransition.opacity)
        let numeric = ContentTransition.numericText(value: 42)
        #expect(numeric != ContentTransition.identity)

        let containerShape = ContainerRelativeShape()
        let rect = LayoutRect(origin: .zero, size: LayoutSize(width: 200, height: 200))
        let path = containerShape.path(in: rect)
        #expect(!path.isEmpty)
    }

    @Test
    func testAsymmetricTransition() {
        let asym = AsymmetricTransition(insertion: .opacity, removal: .slide)
        #expect(asym.insertion == .opacity)
        #expect(asym.removal == .slide)
    }

    @Test
    func testViewModifiersIntegration() {
        let view = Text("Testing Shapes")
            .contentShape(Circle())
            .contentShape(.hover, RoundedRectangle(cornerRadius: 8))
            .contentTransition(.numericText())

        let _ = view
    }
}
