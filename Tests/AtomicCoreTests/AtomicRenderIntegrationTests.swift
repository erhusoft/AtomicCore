import Testing
import Foundation
import AtomicRender
import AtomicGraph
@_spi(Host) @testable import AtomicCore
#if os(macOS)
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
#endif

@Suite @MainActor
 struct AtomicRenderIntegrationTests {
    private struct CurvedClip: Shape {
        func path(in rect: LayoutRect) -> Path {
            Path([.move(to: .init(x: 0, y: 0)),
                  .quadCurve(to: .init(x: rect.width, y: rect.height), control: .init(x: rect.width, y: 0)),
                  .line(to: .init(x: 0, y: rect.height)), .closeSubpath])
        }
    }

    private struct Scene: View {
        var body: some View {
            VStack(spacing: 8) {
                Path([
                    .move(to: .init(x: 0, y: 0)),
                    .quadCurve(to: .init(x: 60, y: 40), control: .init(x: 60, y: 0)),
                    .curve(to: .init(x: 0, y: 0), control1: .init(x: 30, y: 40), control2: .init(x: 0, y: 30)),
                    .closeSubpath,
                ]).frame(width: 100, height: 40)
                Text("AtomicRender").font(.system(size: 16)).foregroundColor(.white)
                Image("render-fixture").resizable().frame(width: 24, height: 24)
                LinearGradient(gradient: Gradient(stops: [
                    .init(color: .red, location: 0), .init(color: .green, location: 0.5), .init(color: .blue, location: 1),
                ]), startPoint: .leading, endPoint: .trailing)
                .frame(width: 100, height: 30).clipShape(CurvedClip())
            }
            .onAppear { }
            ._onPress { }
        }
    }

    private func list<V: View>(_ view: V) throws -> DisplayList {
        let host = GraphHost(sharedGraph: Graph())
        #if os(macOS)
        // The headless default deliberately approximates fonts. Use native metrics for a pixel fixture.
        host.data.environment.value.textMeasurer = SceneTextMeasurer()
        #endif
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        let rendered = host.render(at: Time(seconds: 0)) { _ in outputs?[DisplayListOutputKey.self]?.value }
        return try #require(rendered)
    }

    @Test func graphConversionPreservesVisualDataAndRemovesCoreCallbacks() throws {
        let core = try list(Scene())
        #expect(core.items.contains { if case .hitRegion? = $0.content { true } else { false } })
        #expect(core.items.contains { if case .lifecycle? = $0.content { true } else { false } })
        let converted = try core.renderDisplayList()
        #expect(converted.commands.contains { command in
            guard case let .fill(path, _, _) = command else { return false }
            return path.elements.contains { if case .quad = $0 { true } else { false } }
                && path.elements.contains { if case .cubic = $0 { true } else { false } }
        })
        #expect(converted.commands.contains { command in
            guard case let .fill(_, .linearGradient(stops, start, end), _) = command else { return false }
            return stops.contains { $0.location == 0.5 && $0.color.green > 0 }
                && end.x - start.x == 100
        })
        #expect(converted.commands.contains { if case .text = $0 { true } else { false } })
        #expect(converted.commands.contains { if case .image = $0 { true } else { false } })
        #expect(converted.commands.contains { command in
            guard case let .clip(path, _) = command else { return false }
            return path.elements.contains { if case .quad = $0 { true } else { false } }
        })
        // This assignment requires the complete visual contract to be Sendable, without Core closures.
        let _: any Sendable = converted
    }

    @Test func transformEffectChangesDrawingAroundTheLocalOriginWithoutMovingSiblings() throws {
        let rendered = try list(HStack(spacing: 0) {
            Color.blue.frame(width: 20, height: 10)
            Color.red.frame(width: 30, height: 10)
                .transformEffect(CGAffineTransform(a: 2, b: 0, c: 0, d: 1, tx: 5, ty: 3))
            Color.green.frame(width: 10, height: 10)
        })
        let shapes = rendered.items.filter { if case .fillRect? = $0.content { true } else { false } }
        #expect(shapes.map(\.frame.x) == [0, 20, 50])
        let converted = try rendered.renderDisplayList()
        #expect(converted.commands.contains(.transform(.init(a: 2, d: 1, tx: -15, ty: 3))))
        #expect(converted.commands.count == 6)
        #expect(converted.commands[4] == .restore)
    }

    #if os(macOS)
    @MainActor
    private func pixel(_ image: CGImage, x: Int, y: Int) throws -> [UInt8] {
        let data = try #require(image.dataProvider?.data)
        let bytes = try #require(CFDataGetBytePtr(data))
        return (0..<4).map { bytes[y * image.bytesPerRow + x * 4 + $0] }
    }

    @MainActor @Test func maskUsesAlphaAndPlacesAViewAtTheRequestedAlignment() throws {
        let content = Color(red: 1, green: 0, blue: 0).frame(width: 60, height: 40)
        let masked = try list(content.mask(alignment: .bottomTrailing) {
            HStack(spacing: 0) {
                Color.black.opacity(0.5).frame(width: 10, height: 10)
                Color.white.opacity(0.5).frame(width: 10, height: 10)
            }
        })
        let bitmap = try NativeMacRenderer().image(masked.renderDisplayList(), width: 60, height: 40)
        #expect(try pixel(bitmap, x: 5, y: 5)[3] == 0)
        #expect(try pixel(bitmap, x: 45, y: 35)[3] == 128)
        #expect(try pixel(bitmap, x: 55, y: 35)[3] == 128)
    }

    @MainActor @Test func blendModeMultipliesTheBackdropOnlyUnderTheModifiedView() throws {
        let scene = try list(ZStack {
            Color(red: 0, green: 0, blue: 1).frame(width: 40, height: 40)
            Color(red: 1, green: 0, blue: 0).frame(width: 20, height: 20).blendMode(.multiply)
        })
        let bitmap = try NativeMacRenderer().image(scene.renderDisplayList(), width: 40, height: 40)
        #expect(try pixel(bitmap, x: 2, y: 2) == [0, 0, 255, 255])
        #expect(try pixel(bitmap, x: 20, y: 20) == [0, 0, 0, 255])
    }

    @MainActor @Test func foregroundStylePaintsShapesAndTextWithTheGradient() throws {
        let gradient = LinearGradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)],
                                      startPoint: .leading, endPoint: .trailing)
        let shape = try list(Rectangle().frame(width: 60, height: 30).foregroundStyle(gradient))
        let bitmap = try NativeMacRenderer().image(shape.renderDisplayList(), width: 60, height: 30)
        let left = try pixel(bitmap, x: 2, y: 15)
        let right = try pixel(bitmap, x: 57, y: 15)
        // The colors mix as they look, not by their numbers.
        #expect(left[0] > 220 && left[2] < 70)
        #expect(right[0] < 100 && right[2] > 220)
        let text = try list(Text("Gradient").foregroundStyle(gradient))
        let textCommands = try text.renderDisplayList().commands
        // The text has the gradient, which goes over its letters.
        let drawn = textCommands.compactMap { if case let .text(text, _) = $0 { text } else { nil } }.first
        guard case .linearGradient(_, RenderPoint(x: 0, y: 0.5), RenderPoint(x: 1, y: 0.5))? = drawn?.gradient?.paint else {
            Issue.record("expected a gradient from side to side, got \(String(describing: drawn?.gradient))")
            return
        }
    }

    @MainActor @Test func rotation3DEffectRotatesAroundZAndProjectsDepthAroundY() throws {
        let shape = Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 20)
        let rotated = try list(shape.rotation3DEffect(.degrees(90), axis: (x: 0, y: 0, z: 2)).padding(20))
        let bitmap = try NativeMacRenderer().image(rotated.renderDisplayList(), width: 80, height: 60)
        #expect(try pixel(bitmap, x: 40, y: 14)[3] == 255)
        #expect(try pixel(bitmap, x: 22, y: 30)[3] == 0)

        let y = try list(shape.rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0)).padding(20))
        let projected = try y.renderDisplayList()
        #expect(projected.commands.contains { if case .beginProjection = $0 { true } else { false } })
        let perspective = try NativeMacRenderer().image(projected, width: 80, height: 60)
        #expect(try pixel(perspective, x: 40, y: 30)[3] == 255)
        #expect(try pixel(perspective, x: 20, y: 30)[3] == 255)
        #expect(try pixel(perspective, x: 60, y: 30)[3] == 0)
    }
    #endif

    @Test func conversionRejectsMalformedEffectsAndIncompleteLegacyGradients() throws {
        func item(_ content: DisplayListContent) -> DisplayListItem {
            .init(frame: .init(), size: .init(width: 10, height: 10),
                  version: .init(value: 1), identity: 1, payload: 0, content: content)
        }
        #expect(throws: DisplayListConversionError.unbalancedEffects) {
            try DisplayList(items: [item(.endEffect)]).renderDisplayList()
        }
        #expect(throws: DisplayListConversionError.unbalancedEffects) {
            try DisplayList(items: [item(.beginOpacity(0.5))]).renderDisplayList()
        }
        #expect(throws: DisplayListConversionError.incompleteGradient) {
            try DisplayList(items: [item(.linearGradient(startX: 0, startY: 0, endX: 1, endY: 0, stopCount: 2))]).renderDisplayList()
        }
    }

    #if os(macOS)
    private struct SceneTextMeasurer: PlatformTextMeasurer {
        func size(of text: Text, proposal: ProposedLayoutSize) -> LayoutSize {
            let font = CTFontCreateUIFontForLanguage(.system, text.measuredStyle.size, nil)!
            let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): font]
            let setter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: text.rawString, attributes: attributes))
            let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, .init(location: 0, length: 0), nil,
                CGSize(width: proposal.width ?? 1_000_000, height: 1_000_000), nil)
            return LayoutSize(width: ceil(size.width), height: ceil(size.height))
        }
    }

    @MainActor @Test func graphSceneRendersToNativePixels() throws {
        let core = try list(Scene())
        let scene = try core.renderDisplayList()
        let provider = try #require(CGDataProvider(data: Data([255, 0, 255, 255]) as CFData))
        let fixture = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: .init(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let renderer = NativeMacRenderer(imageResolver: { source in
            if case .named("render-fixture", _) = source { return fixture }
            return nil
        })
        let image = try renderer.image(scene, width: 180, height: 220, scale: 2)
        let bytes = try #require(image.dataProvider?.data)
        let pointer = try #require(CFDataGetBytePtr(bytes))
        func pixel(_ x: Double, _ y: Double) -> [Int] {
            let index = Int(y * 2) * image.bytesPerRow + Int(x * 2) * 4
            return (0..<4).map { Int(pointer[index + $0]) }
        }
        for command in scene.commands {
            switch command {
            case let .image(_, rect):
                let sample = pixel(rect.x + rect.width / 2, rect.y + rect.height / 2)
                #expect(sample[0] > 240 && sample[2] > 240 && sample[3] > 240)
            case let .text(_, rect):
                var ink = 0
                for y in Int(rect.y)..<Int(rect.y + rect.height) {
                    for x in Int(rect.x)..<Int(rect.x + rect.width) {
                        if pixel(Double(x), Double(y))[3] > 0 { ink += 1 }
                    }
                }
                #expect(ink > 20)
            case let .fill(_, .linearGradient(_, start, end), _):
                // At the bottom of the custom clip, the full gradient width is inside the shape.
                let y = start.y + 12 // leading/trailing endpoints lie at half the 30-point height.
                #expect(pixel(start.x + 50, y)[1] > pixel(start.x + 50, y)[0])
                #expect(pixel(end.x - 10, y)[2] > pixel(end.x - 10, y)[0])
                #expect(pixel(end.x - 1, start.y - 10)[3] == 0)
            default: break
            }
        }
        if let output = ProcessInfo.processInfo.environment["ATOMIC_CORE_RENDER_SCENE_PATH"] {
            let preview = try renderer.image(.init(commands: [
                .fill(.rect(.init(x: 0, y: 0, width: 180, height: 220)), paint: .color(.init(red: 0.2, green: 0.25, blue: 0.3))),
            ] + scene.commands), width: 180, height: 220, scale: 2)
            let destination = try #require(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, preview, nil)
            #expect(CGImageDestinationFinalize(destination))
        }
    }
    #endif
}
