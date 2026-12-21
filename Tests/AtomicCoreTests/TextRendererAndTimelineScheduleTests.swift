import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
@testable import AtomicCore

@Suite("TextRenderer and TimelineSchedule Tests")
@MainActor
struct TextRendererAndTimelineScheduleTests {
    // MARK: - TimelineSchedule Tests
    @Test("TimelineSchedule static factories and entries")
    func testTimelineSchedule() {
        let now = Date()
        let periodic = PeriodicTimelineSchedule.periodic(from: now, by: 60)
        let entries = periodic.entries(from: now, mode: .normal)
        #expect(entries.contains(now))

        let everyMinute = EveryMinuteTimelineSchedule.everyMinute
        #expect(everyMinute != nil)

        let explicit = ExplicitTimelineSchedule([now])
        #expect(explicit.entries(from: now, mode: .lowFrequency).contains(now))
    }

    // MARK: - TextAttribute Tests
    struct CustomUnderlineAttribute: TextAttribute {
        var style: Int = 1
    }

    @Test("TextAttribute and customAttribute on Text")
    func testTextAttribute() {
        let attr = CustomUnderlineAttribute(style: 2)
        let text = Text("Hello").customAttribute(attr)
        #expect(text != nil)
    }

    // MARK: - TextProxy & TextRenderer Tests
    struct CustomTestRenderer: TextRenderer {
        func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
            // Drawing hook
        }
    }

    @Test("TextProxy measurement and TextRenderer defaults")
    func testTextProxyAndRenderer() {
        let proxy = TextProxy(textSize: CGSize(width: 80, height: 25))
        let size = proxy.sizeThatFits(ProposedViewSize(width: 120, height: nil))
        #expect(size.width == 120)
        #expect(size.height == 25)

        let renderer = CustomTestRenderer()
        #expect(renderer.displayPadding == EdgeInsets())
        let fitSize = renderer.sizeThatFits(proposal: ProposedViewSize(width: 50, height: 50), text: proxy)
        #expect(fitSize.width == 50)
        #expect(fitSize.height == 50)

        let view = Text("Renderer Test").textRenderer(renderer)
        #expect(view != nil)
    }

    @Test
    func textLineSizeSupportsPlatformMutationAndMeasurement() {
        var line = Text.Layout.Line(text: "Measured", size: CGSize(width: 37.5, height: 12.25))
        line.size.width += 2.5
        let layout = Text.Layout(lines: [line])
        #expect(layout[0] == Text.Layout.Line(text: "Measured", size: CGSize(width: 40, height: 12.25)))

        let proxy = TextProxy(textSize: layout[0].size)
        #expect(proxy.sizeThatFits(.unspecified) == CGSize(width: 40, height: 12.25))
        let measured = CustomTestRenderer().sizeThatFits(
            proposal: ProposedViewSize(width: nil, height: 16.5), text: proxy
        )
        #expect(measured == CGSize(width: 40, height: 16.5))
    }

    // MARK: - _VAlignment & SystemFormatStyle Tests
    @Test("_VAlignment enum equality and hashing")
    func testVAlignment() {
        let top = _VAlignment.top
        let center = _VAlignment.center
        let bottom = _VAlignment.bottom

        #expect(top != center)
        #expect(center != bottom)
        #expect(top.hashValue != center.hashValue)
    }
}
