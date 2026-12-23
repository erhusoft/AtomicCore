import Testing
import AtomicGraph
@_spi(Host) import AtomicCore

@Suite("PlatformTextAndImageMeasurementTests")
@MainActor
struct PlatformTextAndImageMeasurementTests {

    @Test func defaultTextMeasurerProportionalSizing() {
        let text = Text("Hello World")
        let measurer = DefaultTextMeasurer()

        let unconstrained = text.sizeThatFits(proposal: ProposedLayoutSize.unspecified, measurer: measurer)
        #expect(unconstrained.width == CGFloat(wholePixels(11 * bodyCharacterWidth)))
        #expect(unconstrained.height == CGFloat(wholePixels(bodyLineHeight)))

        let constrained = text.sizeThatFits(proposal: ProposedLayoutSize(width: 6 * bodyCharacterWidth, height: 100.0), measurer: measurer)
        // Wraps into "Hello" and "World", as wide as the longer line.
        #expect(constrained.width == CGFloat(wholePixels(5 * bodyCharacterWidth)))
        #expect(constrained.height == CGFloat(wholePixels(2 * bodyLineHeight)))
    }

    @Test func combinedTextMeasurement() {
        let t1 = Text("Hello")
        let t2 = Text(" World")
        let combined = t1 + t2
        let measurer = DefaultTextMeasurer()

        let size = combined.sizeThatFits(proposal: ProposedLayoutSize.unspecified, measurer: measurer)
        #expect(size.width == CGFloat(wholePixels(11 * bodyCharacterWidth)))
        #expect(size.height == CGFloat(wholePixels(bodyLineHeight)))
    }

    @Test func imageSizingResizableVsFixed() {
        let fixedImg = Image(systemName: "star")
        let fixedSize = fixedImg.sizeThatFits(proposal: ProposedLayoutSize(width: 200, height: 200))
        #expect(fixedSize == LayoutSize(width: 24, height: 24))

        let resizableImg = fixedImg.resizable()
        let expandedSize = resizableImg.sizeThatFits(proposal: ProposedLayoutSize(width: 150, height: 80))
        #expect(expandedSize == LayoutSize(width: 150, height: 80))
    }
}
