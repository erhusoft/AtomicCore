import Testing
import Foundation
import AtomicGraph
import enum AtomicGraphics.CGLineCap
import enum AtomicGraphics.CGLineJoin
import AtomicRender
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> [DisplayListItem] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    // What a canvas draws, without the group it is.
    if case .beginGroup? = items.first?.content { return Array(items.dropFirst().dropLast()) }
    return items
}

private func commands<V: View>(_ view: V) throws -> [RenderCommand] {
    try DisplayList(items: draw(view)).renderDisplayList().commands
}

private func canvas(_ renderer: @escaping @Sendable (inout GraphicsContext, LayoutSize) -> Void) -> some View {
    Canvas(renderer: renderer).frame(width: 100, height: 60)
}

private let square = Path(LayoutRect(x: 10, y: 10, width: 20, height: 20))
private let red = Color(red: 1, green: 0, blue: 0)
private let blue = Color(red: 0, green: 0, blue: 1)

// MARK: - Strokes

@Suite(.serialized) @MainActor
 struct StrokeStyleTests {
    @Test func strokeStyleHasCapsAndJoins() {
        let style = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .bevel, miterLimit: 3, dash: [2, 1], dashPhase: 1)
        #expect(style.lineCap == .round && style.lineJoin == .bevel)
        #expect(StrokeStyle().lineCap == .butt && StrokeStyle().lineJoin == .miter)
    }

    @Test func aStrokedShapeDrawsWithItsWholeStyle() throws {
        let style = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, miterLimit: 3, dash: [6, 2], dashPhase: 1)
        let stroke = try commands(Rectangle().stroke(red, style: style).frame(width: 40, height: 20)).compactMap {
            if case let .stroke(_, _, style) = $0 { style } else { nil }
        }.first
        #expect(stroke == RenderStroke(width: 4, lineCap: .round, lineJoin: .round, miterLimit: 3, dash: [6, 2], dashPhase: 1))
    }

    @Test func portableStrokeOptionsAndPlatformSettersReachTheRenderer() throws {
        let stroke = try commands(canvas { context, _ in
            var style = StrokeStyle(lineWidth: 2, graphicsLineCap: .square, graphicsLineJoin: .round,
                                    miterLimit: 4, dash: [3, 1], dashPhase: 2)
            #expect(style.lineCap == .square)
            style.lineJoin = .bevel
            #expect(style.graphicsLineJoin == .bevel)
            context.scaleBy(x: 2, y: 3)
            context.stroke(square, with: .color(red), style: style)
        }).compactMap { if case let .stroke(_, _, style) = $0 { style } else { nil } }.first
        #expect(stroke == RenderStroke(width: 6, lineCap: .square, lineJoin: .bevel,
                                       miterLimit: 4, dash: [9, 3], dashPhase: 6))
    }

    @Test func aStrokeInACanvasKeepsItsDashes() throws {
        let stroke = try commands(canvas { context, _ in
            context.stroke(square, with: .color(red), style: StrokeStyle(lineWidth: 2, lineCap: .square, dash: [3, 3]))
        }).compactMap { if case let .stroke(_, _, style) = $0 { style } else { nil } }.first
        #expect(stroke?.dash == [3, 3] && stroke?.lineCap == .square && stroke?.width == 2)
    }
}

// MARK: - Angular gradients

@Suite(.serialized) @MainActor
 struct AngularGradientTests {
    @Test func anAngularGradientFillsItsFrameTurningFromItsStartAngle() throws {
        let gradient = AngularGradient(colors: [red, blue], center: .center, startAngle: .degrees(90), endAngle: .degrees(270))
        let paint = try commands(gradient.frame(width: 40, height: 20)).compactMap {
            if case let .fill(_, paint, _) = $0 { paint } else { nil }
        }.first
        guard case let .conicGradient(stops, center, angle)? = paint else {
            Issue.record("expected a conic gradient, got \(String(describing: paint))")
            return
        }
        #expect(center == RenderPoint(x: 20, y: 10))
        #expect(abs(angle - .pi / 2) < 1e-9)
        // Half a turn holds the colors; what is left has the last one up to its middle and then the first one.
        let end = RenderColor(red: 0, green: 0, blue: 1, alpha: 1), start = RenderColor(red: 1, green: 0, blue: 0, alpha: 1)
        #expect(stops.first?.color == start && stops.last == RenderGradientStop(color: start, location: 1))
        #expect(stops.filter { $0.color == end }.map(\.location) == [0.5, 0.75])
        #expect(stops.filter { $0.color == start }.map(\.location) == [0, 0.75, 1])
    }

    @Test func aShapeFilledWithAnAngularGradientIsPaintedWithIt() throws {
        let paints = try commands(Circle().fill(AngularGradient(colors: [red, blue], center: .center)).frame(width: 30, height: 30))
            .compactMap { if case let .fill(_, paint, _) = $0 { paint } else { nil } }
        #expect(paints.contains { if case .conicGradient = $0 { true } else { false } })
    }

    @Test func aFullTurnGradientCanStartAtAnyAngle() {
        let gradient = AngularGradient(gradient: Gradient(colors: [red, blue]), center: .top, angle: .degrees(45))
        #expect(gradient.startAngle == .degrees(45) && gradient.endAngle == .degrees(405))
        #expect(gradient.center == .top)
    }
}

// MARK: - GraphicsContext

@Suite(.serialized) @MainActor
 struct GraphicsContextTests {
    @Test func aCopyOfTheContextDrawsIntoTheSameCanvas() {
        let items = draw(canvas { context, _ in
            var moved = context
            moved.translateBy(x: 40, y: 0)
            moved.fill(square, with: .color(red))
            context.fill(square, with: .color(blue))
        })
        #expect(items.map(\.frame) == [LayoutPoint(x: 50, y: 10), LayoutPoint(x: 10, y: 10)])
    }

    @Test func aLinearGradientShadingRunsBetweenItsPointsInTheCanvas() throws {
        let paint = try commands(canvas { context, _ in
            context.fill(square, with: .linearGradient(Gradient(colors: [red, blue]),
                                                       startPoint: LayoutPoint(x: 0, y: 0), endPoint: LayoutPoint(x: 100, y: 0)))
        }).compactMap { if case let .fill(_, paint, _) = $0 { paint } else { nil } }.first
        guard case let .linearGradient(_, start, end)? = paint else {
            Issue.record("expected a linear gradient, got \(String(describing: paint))")
            return
        }
        #expect(abs(start.x) < 1e-9 && abs(end.x - 100) < 1e-9)
    }

    @Test func radialAndConicShadingsPaintTheirPaths() throws {
        let paints = try commands(canvas { context, _ in
            context.fill(square, with: .radialGradient(Gradient(colors: [red, blue]), center: LayoutPoint(x: 20, y: 20),
                                                       startRadius: 0, endRadius: 10))
            context.fill(square, with: .conicGradient(Gradient(colors: [red, blue]), center: LayoutPoint(x: 20, y: 20),
                                                      angle: .zero))
        }).compactMap { if case let .fill(_, paint, _) = $0 { paint } else { nil } }
        #expect(paints.contains { if case let .radialGradient(_, c, _, end, _) = $0 { c == RenderPoint(x: 20, y: 20) && end == 10 } else { false } })
        #expect(paints.contains { if case let .conicGradient(_, c, _) = $0 { c == RenderPoint(x: 20, y: 20) } else { false } })
    }

    @Test func clippingLimitsLaterDrawingOfThatContextOnly() {
        let items = draw(canvas { context, _ in
            var clipped = context
            clipped.clip(to: Path(LayoutRect(x: 0, y: 0, width: 15, height: 15)))
            clipped.fill(square, with: .color(red))
            context.fill(square, with: .color(blue))
        })
        let kinds = items.map { item -> String in
            switch item.content {
            case .beginClip?: "clip"
            case .endEffect?: "end"
            case .path?: "path"
            default: "other"
            }
        }
        #expect(kinds == ["clip", "path", "end", "path"])
    }

    @Test func anEvenOddFillKeepsItsRule() {
        let items = draw(canvas { context, _ in
            var ring = Path(LayoutRect(x: 0, y: 0, width: 40, height: 40))
            ring.addRect(LayoutRect(x: 10, y: 10, width: 20, height: 20))
            context.fill(ring, with: .color(red), style: FillStyle(eoFill: true))
        })
        #expect(items.contains { if case let .beginClip(_, _, _, evenOdd, _)? = $0.content { evenOdd } else { false } })
    }

    @Test func blendModesAndFiltersWrapLaterDrawing() {
        let items = draw(canvas { context, _ in
            context.blendMode = .multiply
            context.addFilter(.shadow(color: red, radius: 3, x: 1, y: 2))
            context.addFilter(.blur(radius: 2))
            context.addFilter(.grayscale(1))
            context.fill(square, with: .color(blue))
        })
        let kinds = items.compactMap { item -> String? in
            switch item.content {
            case .beginBlend(.multiply)?: "blend"
            case .beginShadow(3, 1, 2, _, _, _, _)?: "shadow"
            case .beginBlur(2, _)?: "blur"
            case .beginColorMatrix?: "matrix"
            case .path?: "path"
            case .endEffect?: "end"
            default: nil
            }
        }
        #expect(kinds.first == "blend")
        #expect(Set(kinds.dropFirst().prefix(3)) == ["shadow", "blur", "matrix"])
        #expect(kinds.dropFirst(4) == ["path", "end", "end", "end", "end"])
    }

    @Test func aLayerTakesTheOpacityOfItsContextAsAWhole() {
        let items = draw(canvas { context, _ in
            context.opacity = 0.5
            context.drawLayer { layer in
                layer.fill(square, with: .color(red))
                layer.fill(square, with: .color(blue))
            }
        })
        #expect(items.first.map { if case .beginOpacity(0.5)? = $0.content { true } else { false } } == true)
        let alphas = items.compactMap { item -> Double? in
            if case let .path(_, _, _, _, a, _, _, _)? = item.content { a } else { nil }
        }
        #expect(alphas == [1, 1])
    }

    @Test func transformsCanBeReadAndConcatenated() {
        let items = draw(canvas { context, _ in
            context.concatenate(CGAffineTransform(translationX: 5, y: 6))
            #expect(context.transform.tx == 5 && context.transform.ty == 6)
            context.transform = CGAffineTransform(translationX: 30, y: 0)
            context.fill(square, with: .color(red))
        })
        #expect(items.first?.frame == LayoutPoint(x: 40, y: 10))
    }

    @Test func imagesAndTextCanBeResolvedAndDrawn() {
        let items = draw(canvas { context, _ in
            let text = context.resolve(Text("Hello"))
            let size = text.measure(in: LayoutSize(width: 100, height: 100))
            #expect(size.width > 10 && size.height > 5)
            context.draw(text, at: LayoutPoint(x: 50, y: 30))
            context.draw(Image(systemName: "star"), in: LayoutRect(x: 0, y: 0, width: 20, height: 20))
            let image = context.resolve(Image(systemName: "heart"))
            context.draw(image, at: LayoutPoint(x: 80, y: 10), anchor: .topLeading)
        })
        #expect(items.contains { if case .text("Hello", _, _, _, _, _, _, _, _)? = $0.content { true } else { false } })
        #expect(items.contains { if case .symbol("star", _, _, _, _, _, _)? = $0.content { $0.size.width == 20 } else { false } })
        #expect(items.contains { if case .symbol("heart", _, _, _, _, _, _)? = $0.content { $0.frame == LayoutPoint(x: 80, y: 10) } else { false } })
    }
}

// MARK: - Other drawing

@Suite(.serialized) @MainActor
 struct MeshAndFillShapeTests {
    @Test func aMeshGradientBlendsItsColorsAcrossTheFrame() {
        let mesh = MeshGradient(width: 2, height: 2,
                                points: [[0, 0], [1, 0], [0, 1], [1, 1]],
                                colors: [red, blue, red, blue])
        let items = draw(mesh.frame(width: 100, height: 40))
        #expect(items.contains { if case .encodedImage(let image)? = $0.content { image.width == 100 && image.height == 40 } else { false } })
        let patch = MeshGradient.Surface(mesh)!.patch(0, 0)
        let left = patch.tints.at(0.1, 0.5), right = patch.tints.at(0.9, 0.5)
        #expect(left.x > left.z)
        #expect(right.z > right.x)
        #expect(patch.point(0, 0) == [0, 0] && patch.point(1, 1) == [1, 1])
    }

    /// Measured in the system's: the edge goes smoothly through its points, and its colors do not go past them.
    @Test func aMeshGradientGoesThroughItsPointsSmoothly() {
        let points: [SIMD2<Float>] = [[0, 0.5], [0.5, 0], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
        let grays = [0, 0.02, 1, 0, 0.02, 1].map { Color(red: $0, green: $0, blue: $0) }
        let surface = MeshGradient.Surface(MeshGradient(width: 3, height: 2, points: points, colors: grays))!
        func height(at x: Float) -> Float {
            let points = (0...1000).map { surface.patch(0, 0).point(Float($0) / 1000, 0) }
            return points.min { abs($0.x - x) < abs($1.x - x) }!.y
        }
        #expect(abs(height(at: 0.0805) - 0.402) < 0.002)
        #expect(abs(height(at: 0.2005) - 0.222) < 0.002)
        #expect(abs(height(at: 0.3205) - 0.076) < 0.002)
        for (u, value) in [(Float(0.2), Float(33)), (0.5, 132), (0.8, 230)] {
            #expect(abs(surface.patch(1, 0).tints.at(u, 0).x * 255 - value) < 3)
        }
        #expect((0...20).allSatisfy { surface.patch(0, 0).tints.at(Float($0) / 20, 0).x >= 0 })
    }

    @Test func aFillShapeViewDrawsItsShape() {
        let items = draw(FillShapeView(shape: Capsule(), style: red, fillStyle: FillStyle(), background: EmptyView()).frame(width: 40, height: 20))
        #expect(items.contains { if case .capsule(1, 0, 0, 1)? = $0.content { true } else { false } })
    }

    @Test func everyMinuteStartsNowAndThenAtTheStartOfEachMinute() {
        let start = Date(timeIntervalSinceReferenceDate: 600 + 25)
        let entries = EveryMinuteTimelineSchedule().entries(from: start)
        #expect(entries.first == start)
        #expect(entries.dropFirst().first == Date(timeIntervalSinceReferenceDate: 660))
        #expect(entries.dropFirst(2).first == Date(timeIntervalSinceReferenceDate: 720))
    }
}
