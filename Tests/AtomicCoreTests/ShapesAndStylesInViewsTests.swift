import Testing
import Foundation
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

private func commands<V: View>(_ view: V) throws -> [RenderCommand] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    return try DisplayList(items: items).renderDisplayList().commands
}

/// The box around the points of a path, rounded to hundredths.
private func bounds(_ path: RenderPath) -> (Double, Double, Double, Double) {
    var xs: [Double] = [], ys: [Double] = []
    for element in path.elements {
        switch element {
        case let .move(p), let .line(p): xs.append(p.x); ys.append(p.y)
        case let .quad(_, p), let .cubic(_, _, p): xs.append(p.x); ys.append(p.y)
        default: break
        }
    }
    func r(_ v: Double) -> Double { (v * 100).rounded() / 100 }
    return (r(xs.min() ?? 0), r(ys.min() ?? 0), r(xs.max() ?? 0), r(ys.max() ?? 0))
}

private func fills<V: View>(_ view: V) throws -> [(RenderPath, RenderPaint, RenderFillRule)] {
    try commands(view).compactMap { if case let .fill(path, paint, rule) = $0 { (path, paint, rule) } else { nil } }
}

private let red = Color(red: 1, green: 0, blue: 0)

@Suite(.serialized) @MainActor
 struct TransformedShapesInViewsTests {
    @Test func anOffsetShapeMovesItsPath() throws {
        let fill = try #require(try fills(Rectangle().offset(x: 10, y: 5).fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (10, 5, 50, 25))
    }

    @Test func aRotatedShapeTurnsAboutItsCenter() throws {
        let fill = try #require(try fills(Rectangle().rotation(.degrees(90)).fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (10, -10, 30, 30))
    }

    @Test func aScaledShapeShrinksAboutItsAnchor() throws {
        let fill = try #require(try fills(Rectangle().scale(0.5).fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (10, 5, 30, 15))
        let corner = try #require(try fills(Rectangle().scale(0.5, anchor: .topLeading).fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(corner.0) == (0, 0, 20, 10))
    }

    @Test func aTransformedShapeTakesTheTransform() throws {
        let fill = try #require(try fills(Rectangle().transform(CGAffineTransform(translationX: 3, y: 4)).fill(red)
            .frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (3, 4, 43, 24))
    }
}

@Suite(.serialized) @MainActor
 struct RoundedAndInsetShapesInViewsTests {
    @Test func anUnevenRoundedRectangleRoundsOnlyItsRoundedCorners() throws {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                           topTrailingRadius: 0)
        let fill = try #require(try fills(shape.fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (0, 0, 40, 20))
        let curves = fill.0.elements.filter { if case .cubic = $0 { true } else if case .quad = $0 { true } else { false } }
        #expect(curves.count >= 1 && curves.count <= 4)
        // The top-left corner point itself is not on the path; the others are.
        let points = fill.0.elements.compactMap { e -> RenderPoint? in
            if case let .line(p) = e { p } else if case let .move(p) = e { p } else { nil }
        }
        #expect(!points.contains(RenderPoint(x: 0, y: 0)))
        #expect(points.contains(RenderPoint(x: 40, y: 20)))
    }

    @Test func continuousCornersStillFillTheFrame() throws {
        let fill = try #require(try fills(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(red)
            .frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (0, 0, 40, 20))
    }

    @Test func containerRelativeAndConcentricShapesFillTheFrame() throws {
        let container = try #require(try fills(ContainerRelativeShape().fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(container.0) == (0, 0, 40, 20))
        let concentric = try #require(try fills(ConcentricRectangle().fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(concentric.0) == (0, 0, 40, 20))
    }

    @Test func anInsetShapeShrinksOnEverySide() throws {
        let fill = try #require(try fills(Circle().inset(by: 5).fill(red).frame(width: 30, height: 30)).first)
        #expect(bounds(fill.0) == (5, 5, 25, 25))
    }

    @Test func aStrokedBorderStaysInsideTheFrame() throws {
        let stroke = try #require(try commands(Circle().strokeBorder(red, lineWidth: 4).frame(width: 30, height: 30))
            .compactMap { if case let .stroke(path, _, style) = $0 { (path, style) } else { nil } }.first)
        #expect(bounds(stroke.0) == (2, 2, 28, 28))
        #expect(stroke.1.width == 4)
        let dashed = try #require(try commands(Circle().strokeBorder(red, style: StrokeStyle(lineWidth: 2, dash: [3, 1]))
            .frame(width: 30, height: 30)).compactMap { if case let .stroke(_, _, style) = $0 { style } else { nil } }.first)
        #expect(dashed.dash == [3, 1])
    }

    @Test func anErasedShapeDrawsTheShapeItHolds() throws {
        let fill = try #require(try fills(AnyShape(Capsule()).fill(red).frame(width: 40, height: 20)).first)
        #expect(bounds(fill.0) == (0, 0, 40, 20))
        #expect(fill.0.elements.contains { if case .cubic = $0 { true } else if case .quad = $0 { true } else { false } })
    }

    @Test func anEvenOddPathLeavesItsHoleEmpty() throws {
        var ring = Path(LayoutRect(x: 0, y: 0, width: 40, height: 40))
        ring.addRect(LayoutRect(x: 10, y: 10, width: 20, height: 20))
        let found = try commands(ring.fill(red, style: FillStyle(eoFill: true)).frame(width: 40, height: 40))
        let evenOdd = found.contains {
            switch $0 {
            case .fill(_, _, .evenOdd), .clip(_, .evenOdd), .clipAliased(_, .evenOdd): true
            default: false
            }
        }
        #expect(evenOdd)
    }

    @Test func pathElementsCanBeReadBack() {
        let path = Path(LayoutRect(x: 0, y: 0, width: 10, height: 10))
        guard case let .move(to: start)? = path.elements.first else {
            Issue.record("a rectangle starts with a move")
            return
        }
        #expect(start == LayoutPoint(x: 0, y: 0))
        #expect(path.elements.last == .closeSubpath)
    }
}

@Suite(.serialized) @MainActor
 struct ShapeStylesInViewsTests {
    @Test func aColorGradientPaintsTopToBottom() throws {
        let fill = try #require(try fills(Rectangle().fill(red.gradient).frame(width: 40, height: 20)).first)
        guard case let .linearGradient(stops, start, end) = fill.1 else {
            Issue.record("expected a linear gradient, got \(fill.1)")
            return
        }
        #expect(start == RenderPoint(x: 20, y: 0) && end == RenderPoint(x: 20, y: 20))
        #expect(stops.first?.location == 0 && stops.last == RenderGradientStop(color: RenderColor(red: 1, green: 0, blue: 0), location: 1))
        #expect(stops.first.map { $0.color.green > 0.15 && $0.color.red == 1 } == true)
    }

    @Test func anEllipticalGradientPaintsFromTheCenter() throws {
        let style = EllipticalGradient(colors: [red, .blue], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
        let fill = try #require(try fills(Rectangle().fill(style).frame(width: 40, height: 40)).first)
        guard case let .radialGradient(_, center, _, end, _) = fill.1 else {
            Issue.record("expected a radial gradient, got \(fill.1)")
            return
        }
        #expect(center == RenderPoint(x: 20, y: 20))
        #expect(end == 20)
    }

    @Test func theTintStyleUsesTheTint() throws {
        let fill = try #require(try fills(Rectangle().fill(.tint).tint(.green).frame(width: 10, height: 10)).first)
        guard case let .color(color) = fill.1 else {
            Issue.record("expected a color, got \(fill.1)")
            return
        }
        #expect(color.green > color.red && color.green > color.blue)
    }

    @Test func theSeparatorStyleIsAFaintGray() throws {
        let fill = try #require(try fills(Rectangle().fill(.separator).frame(width: 10, height: 10)).first)
        guard case let .color(color) = fill.1 else {
            Issue.record("expected a color, got \(fill.1)")
            return
        }
        #expect(abs(color.red - color.green) < 0.05 && abs(color.green - color.blue) < 0.05)
        #expect(color.alpha < 0.5)
    }

    @Test func aStyleWithAShadowDrawsTheShadow() throws {
        let found = try commands(Rectangle().fill(red.shadow(.drop(radius: 3))).frame(width: 10, height: 10))
        #expect(found.contains { if case let .beginLayer(_, shadow?, _) = $0 { shadow.blur > 0 } else { false } })
    }
}
