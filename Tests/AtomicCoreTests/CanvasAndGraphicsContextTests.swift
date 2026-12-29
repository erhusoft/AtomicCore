import Testing
import Foundation
import AtomicRender
@testable import AtomicCore

@Suite("CanvasAndGraphicsContextTests")
@MainActor
struct CanvasAndGraphicsContextTests {
    @Test
    func testHierarchicalShapeStyle() {
        let primary = HierarchicalShapeStyle.primary
        let secondary = HierarchicalShapeStyle.secondary
        #expect(primary.level == .primary)
        #expect(secondary.level == .secondary)
    }

    @Test
    func testTimelineSchedules() {
        let everyMinute = EveryMinuteTimelineSchedule()
        let now = Date()
        let entries = everyMinute.entries(from: now)
        #expect(Array(entries.prefix(5)).count == 5)

        let explicit = ExplicitTimelineSchedule([now, now.addingTimeInterval(60)])
        #expect(explicit.entries(from: now).count == 2)
    }

    @Test
    func testGraphicsContextAndCanvas() {
        var context = GraphicsContext()
        #expect(context.opacity == 1.0)
        #expect(context.blendMode == .normal)

        context.opacity = 0.5
        #expect(context.opacity == 0.5)

        let canvas = Canvas { context, size in
            context.fill(Path(), with: AnyShapeStyle(Color.red))
            context.draw(Text("Canvas Drawing"), at: .zero)
        }
        let _ = canvas
    }

    @Test
    func canvasDirectCommandPreReserveAndAppendMatchCommands() throws {
        var context = GraphicsContext(allowsDirectCommands: true, expectedCommands: 256)
        #expect(context.recorder.directCommands.capacity >= 256)
        for i in 0..<20 {
            let rect = LayoutRect(x: Double(i) * 5, y: 0, width: 4, height: 4)
            context.fill(Path(ellipseIn: rect), with: .color(.blue))
        }
        #expect(context.recorder.totalDirectCommands == 20)
        let picture = DrawnPicture(chunks: context.finishChunks())
        let origin = LayoutPoint(x: 12, y: 34)
        var appended: [RenderCommand] = []
        try picture.appendCommands(at: origin, into: &appended)
        let built = try picture.commands(at: origin)
        #expect(appended == built)
    }
}
