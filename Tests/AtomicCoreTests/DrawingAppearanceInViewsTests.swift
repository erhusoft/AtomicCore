import Testing
import Foundation
import AtomicGraph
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
    return withExtendedLifetime(host) { (outputs?[DisplayListOutputKey.self]?.value.items ?? []).withPicturesOpened }
}

/// The colors of the filled paths and rectangles drawn, in order.
private func fillColors<V: View>(_ view: V) throws -> [RenderColor] {
    try DisplayList(items: draw(view)).renderDisplayList().commands.compactMap {
        if case let .fill(_, .color(color), _) = $0, color.alpha > 0 { color } else { nil }
    }
}

/// The names of the symbols drawn.
private func symbolNames<V: View>(_ view: V) -> [String] {
    draw(view).compactMap { if case let .symbol(name, _, _, _, _, _, _)? = $0.content { name } else { nil } }
}

private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }

private let red = Color(red: 1, green: 0, blue: 0)

private struct TenPointImages: PlatformImageProvider {
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize? { LayoutSize(width: 10, height: 10) }
}

private struct SchemeProbe: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(contrast == .increased ? Color(red: 0, green: 0, blue: 1)
                  : scheme == .dark ? Color(red: 1, green: 0, blue: 0) : Color(red: 0, green: 1, blue: 0))
            .frame(width: 10, height: 10)
    }
}

private struct SeparatorLine: Shape {
    static var role: ShapeRole { .separator }
    func path(in rect: LayoutRect) -> Path { Path(rect) }
}

private func rounded<S: RoundedRectangularShape>(_ shape: S) -> some View {
    shape.fill(red).frame(width: 40, height: 20)
}

@Suite(.serialized) @MainActor
 struct ResolvedColorTests {
    @Test func aColorResolvesToItsComponents() {
        let resolved = Color(red: 0.5, green: 0.25, blue: 1, opacity: 0.8).resolve(in: EnvironmentValues())
        #expect(resolved == Color.Resolved(red: 0.5, green: 0.25, blue: 1, opacity: 0.8))
        #expect(abs(resolved.linearRed - 0.214) < 0.001)
        #expect(Color(resolved).red == 0.5)
    }

    @Test func aResolvedColorFillsAShape() throws {
        let colors = try fillColors(Rectangle().fill(Color.Resolved(red: 0, green: 1, blue: 0)).frame(width: 10, height: 10))
        #expect(colors.first.map { near($0.green, 1) && near($0.red, 0) } == true)
    }

    @Test func anHDRColorIsClampedToStandardRange() {
        let hdr = Color.ResolvedHDR(red: 2, green: 0.5, blue: 0, headroom: 2)
        #expect(hdr.resolved.red == 1)
        #expect(Color(hdr).red == 1)
        #expect(red.resolveHDR(in: EnvironmentValues()).headroom == 1)
    }
}

@Suite(.serialized) @MainActor
 struct ColorSchemeInViewsTests {
    @Test func theSchemeAndContrastReachTheViewsInside() throws {
        #expect(try fillColors(SchemeProbe()).first.map { near($0.green, 1) } == true)
        #expect(try fillColors(SchemeProbe().colorScheme(.dark)).first.map { near($0.red, 1) } == true)
        // `preferredColorScheme` only reports `PreferredColorSchemeKey` upward to the enclosing presentation rather
        // than injecting `\.colorScheme` downward directly [O: AtomicUI/Probes, `restaurant-app`, native/restaurant-app.txt:4].
        #expect(try fillColors(SchemeProbe().preferredColorScheme(.dark)).first.map { near($0.green, 1) } == true)
        #expect(try fillColors(SchemeProbe().environment(\.colorSchemeContrast, .increased)).first
            .map { near($0.blue, 1) } == true)
    }

    @Test func preferredColorSchemePropagatesOnlyViaPreference() {
        final class Recorder { var seen: [ColorScheme] = [] }
        struct Child: View {
            @Environment(\.colorScheme) var scheme
            let recorder: Recorder
            var body: some View {
                recorder.seen.append(scheme)
                return Rectangle().frame(width: 10, height: 10)
            }
        }
        let recorder = Recorder()
        let host = GraphHost(sharedGraph: Graph())
        let root = Child(recorder: recorder).preferredColorScheme(.dark)
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(root) { value, inputs in
                type(of: root)._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(host.readRootPreference(PreferredColorSchemeKey.self) == .dark)
        #expect(recorder.seen == [.light])
        host.data.environment.value.colorScheme = .dark
        host.render(at: Time(seconds: 0.1)) { _ in }
        #expect(recorder.seen == [.light, .dark])
    }
}

@Suite(.serialized) @MainActor
 struct MaterialAndProminenceInViewsTests {
    @Test func aMaterialIsATranslucentFillThatFollowsTheScheme() throws {
        let light = try #require(try fillColors(Color.clear.frame(width: 10, height: 10).background(.ultraThinMaterial)).first)
        #expect(near(light.red, 244 / 255.0) && near(light.alpha, 0.35))
        let dark = try #require(try fillColors(Color.clear.frame(width: 10, height: 10).background(.thickMaterial)
            .colorScheme(.dark)).first)
        #expect(near(dark.red, 44 / 255.0) && near(dark.alpha, 0.82))
        let inactive = try #require(try fillColors(Color.clear.frame(width: 10, height: 10).background(.ultraThinMaterial)
            .materialActiveAppearance(.inactive)).first)
        #expect(near(inactive.alpha, 0.5))
    }

    @Test func overAnIncreasedBackgroundHierarchicalStylesAreWhite() throws {
        let standard = try #require(try fillColors(Rectangle().fill(.secondary).foregroundStyle(red)
            .frame(width: 10, height: 10)).first)
        #expect(near(standard.red, 1) && near(standard.green, 0))
        let increased = try #require(try fillColors(Rectangle().fill(.secondary).foregroundStyle(red)
            .environment(\.backgroundProminence, .increased).frame(width: 10, height: 10)).first)
        #expect(near(increased.red, 1) && near(increased.green, 1) && near(increased.alpha, 0.5))
    }

    @Test func blendModesWrapTheView() {
        let items = draw(Rectangle().fill(red).blendMode(.multiply).frame(width: 10, height: 10))
        #expect(items.contains { if case .beginBlend(.multiply)? = $0.content { true } else { false } })
    }
}

@Suite(.serialized) @MainActor
 struct ImagePaintInViewsTests {
    @Test func anImageOfKnownSizeTilesTheShape() {
        let items = draw(Rectangle().fill(ImagePaint(image: Image(systemName: "star"), scale: 1))
            .frame(width: 40, height: 20).environment(\.imageProvider, TenPointImages()))
        let tiles = items.filter { if case .symbol? = $0.content { true } else { false } }
        #expect(tiles.count == 8)
        #expect(tiles.allSatisfy { $0.size == LayoutSize(width: 10, height: 10) })
        guard case .beginClip? = items.first?.content, case .endEffect? = items.last?.content else {
            Issue.record("the tiles are clipped to the shape")
            return
        }
    }

    @Test func aScaledImageTakesFewerTiles() {
        let items = draw(Rectangle().fill(ImagePaint(image: Image(systemName: "star"), scale: 2))
            .frame(width: 40, height: 20).environment(\.imageProvider, TenPointImages()))
        #expect(items.filter { if case .symbol? = $0.content { true } else { false } }.count == 2)
    }

    @Test func anImageOfUnknownSizeCoversTheShapeOnce() {
        let items = draw(Circle().fill(ImagePaint(image: Image("photo"))).frame(width: 30, height: 30))
        let images = items.filter { if case .image? = $0.content { true } else { false } }
        #expect(images.count == 1 && images.first?.size == LayoutSize(width: 30, height: 30))
        guard case let .beginClip(_, _, elements?, _, _)? = items.first?.content else {
            Issue.record("the image is clipped to the circle")
            return
        }
        #expect(elements.contains { if case .curve = $0 { true } else { false } })
    }
}

@Suite(.serialized) @MainActor
 struct SymbolVariantsInViewsTests {
    @Test func variantsPickTheSymbol() {
        #expect(symbolNames(Image(systemName: "heart").symbolVariant(.fill)) == ["heart.fill"])
        #expect(symbolNames(Image(systemName: "heart").symbolVariant(.circle.fill)) == ["heart.circle.fill"])
        #expect(symbolNames(Image(systemName: "bell").symbolVariant(.slash).symbolVariant(.square))
            == ["bell.slash.square"])
        #expect(symbolNames(Image(systemName: "heart.fill").symbolVariant(.fill)) == ["heart.fill"])
        #expect(symbolNames(Image(systemName: "heart")) == ["heart"])
    }

    @Test func aGradientSymbolIsDrawnWithAGradient() {
        let flat = draw(Image(systemName: "star").foregroundStyle(red).symbolColorRenderingMode(.flat))
        #expect(flat.first?.foregroundGradient == nil)
        let gradient = draw(Image(systemName: "star").foregroundStyle(red).symbolColorRenderingMode(.gradient))
        guard case let .linearGradient(_, _, _, _, _, stops)? = gradient.first?.foregroundGradient else {
            Issue.record("expected a gradient")
            return
        }
        #expect(stops.count > 2 && stops.last?.color.red == 1)
    }

    @Test func theVariableValueModeReachesTheEnvironment() {
        var environment = EnvironmentValues()
        #expect(environment.symbolVariableValueMode == nil)
        environment.symbolVariableValueMode = .draw
        #expect(environment.symbolVariableValueMode == .draw)
    }
}

@Suite(.serialized) @MainActor
 struct GlassInViewsTests {
    @Test func glassIsATranslucentCapsuleWithALightEdge() throws {
        let items = draw(Color.clear.frame(width: 60, height: 20).glassEffect())
        let commands = try DisplayList(items: items).renderDisplayList().commands
        let fill = try #require(commands.compactMap { c -> (RenderPath, RenderColor)? in
            if case let .fill(path, .color(color), _) = c { (path, color) } else { nil }
        }.first)
        #expect(near(fill.1.red, 1) && near(fill.1.alpha, 0.6))
        #expect(fill.0.elements.contains { if case .cubic = $0 { true } else { false } })
        #expect(commands.contains { if case .stroke = $0 { true } else { false } })
    }

    @Test func tintedClearAndIdentityGlass() throws {
        let tinted = try fillColors(Color.clear.frame(width: 20, height: 20)
            .glassEffect(.regular.tint(red), in: Rectangle()))
        #expect(tinted.count == 2 && near(tinted[1].red, 1) && near(tinted[1].alpha, 0.35))
        let clear = try fillColors(Color.clear.frame(width: 20, height: 20).glassEffect(.clear))
        #expect(clear.first.map { near($0.alpha, 0.25) } == true)
        #expect(try fillColors(Color.clear.frame(width: 20, height: 20).glassEffect(.identity)).isEmpty)
    }

    @Test func aContainerLaysOutItsGlassViews() throws {
        let view = GlassEffectContainer(spacing: 10) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 20, height: 20).glassEffect(in: Rectangle())
                Color.clear.frame(width: 20, height: 20).glassEffect(in: Rectangle())
            }
        }
        .glassEffectTransition(.materialize)
        #expect(try fillColors(view).count == 2)
    }
}

@Suite(.serialized) @MainActor
 struct ShapeKindsInViewsTests {
    @Test func shapesAreFilledUnlessTheySayOtherwise() {
        #expect(Circle.role == .fill && Rectangle.role == .fill)
        #expect(SeparatorLine.role == .separator)
    }

    @Test func roundedRectangularShapesDrawTheirRoundedPaths() throws {
        let radii = RectangleCornerRadii(topLeading: 6, bottomTrailing: 6)
        let views: [[DisplayListItem]] = [
            draw(rounded(RoundedRectangle(cornerRadius: 6))), draw(rounded(Capsule())),
            draw(rounded(UnevenRoundedRectangle(cornerRadii: radii))),
        ]
        let curves = try views.map { items in
            try DisplayList(items: items).renderDisplayList().commands.compactMap { c -> Int? in
                guard case let .fill(path, _, _) = c else { return nil }
                return path.elements.filter { if case .cubic = $0 { true } else { false } }.count
            }.first
        }
        // Three curves in each corner of the continuous style.
        #expect(curves == [12, 12, 6])
    }

    @Test func theColorMatrixFilterMapsCanvasColors() {
        var matrix = ColorMatrix()
        matrix.r1 = 0
        matrix.r5 = 0.5
        let filter = matrix
        let items = draw(Canvas { context, _ in
            context.addFilter(.colorMatrix(filter))
            context.fill(Path(LayoutRect(x: 0, y: 0, width: 10, height: 10)), with: .color(red))
        }.frame(width: 20, height: 20))
        let found = items.compactMap { if case let .beginColorMatrix(m)? = $0.content { m } else { nil } }.first
        #expect(found?.rows.first == [0, 0, 0, 0, 0.5])
        #expect(found?.rows[1] == [0, 1, 0, 0, 0])
    }
}

@Suite(.serialized) @MainActor
 struct ShapeStyleBackgroundTests {
    @Test func aStyleInAShapeIsDrawnBehindOrInFront() throws {
        let blue = Color(red: 0, green: 0, blue: 1)
        let behind = try fillColors(blue.frame(width: 20, height: 20).background(red, in: Circle()))
        #expect(behind.count == 2 && near(behind[0].red, 1) && near(behind[1].blue, 1))
        let inFront = try fillColors(blue.frame(width: 20, height: 20).overlay(red, in: Circle()))
        #expect(inFront.count == 2 && near(inFront[0].blue, 1) && near(inFront[1].red, 1))
    }
}
