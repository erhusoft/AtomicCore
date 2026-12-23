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
        let proxy = TextProxy { proposal in
            LayoutSize(width: min(Double(proposal.width ?? 80), 80), height: 25)
        }
        #expect(proxy.sizeThatFits(ProposedViewSize(width: 120, height: nil)) == CGSize(width: 80, height: 25))
        #expect(proxy.sizeThatFits(ProposedViewSize(width: 50, height: nil)) == CGSize(width: 50, height: 25))

        let renderer = CustomTestRenderer()
        #expect(renderer.displayPadding == EdgeInsets())
        let fitSize = renderer.sizeThatFits(proposal: ProposedViewSize(width: 50, height: 50), text: proxy)
        // Without a size of its own, a renderer takes that of the text.
        #expect(fitSize == CGSize(width: 50, height: 25))

        let view = Text("Renderer Test").textRenderer(renderer)
        #expect(view != nil)
    }

    @Test func aRendererMeasuresWithTheTextItIsGiven() {
        let proxy = TextProxy { proposal in LayoutSize(width: 40, height: Double(proposal.height ?? 12.25)) }
        #expect(proxy.sizeThatFits(.unspecified) == CGSize(width: 40, height: 12.25))
        let measured = CustomTestRenderer().sizeThatFits(proposal: ProposedViewSize(width: nil, height: 16.5), text: proxy)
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
