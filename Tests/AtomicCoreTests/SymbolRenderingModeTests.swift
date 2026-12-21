import Testing
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

private final class Drawn<V: View> {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?

    init(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 1)) { _ in }
    }

    var items: [DisplayListItem] { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }

    /// The rendering mode of the first symbol drawn.
    var mode: SymbolRenderingMode?? {
        for item in items { if case let .symbol(_, _, _, _, _, _, mode)? = item.content { return .some(mode) } }
        return nil
    }

    /// The source the renderer is given for the first image.
    func renderSource() throws -> RenderImage.Source? {
        for command in try DisplayList(items: items).renderDisplayList().commands {
            if case let .image(image, _) = command { return image.source }
        }
        return nil
    }
}

@Suite(.serialized) @MainActor
 struct SymbolRenderingModeTests {
    @Test func aSymbolHasNoModeOfItsOwnByDefault() {
        #expect(Drawn(Image(systemName: "star.fill")).mode == .some(nil))
    }

    @Test func theModeReachesTheSymbolsInside() {
        let view = Drawn(VStack { Image(systemName: "star.fill") }.symbolRenderingMode(.hierarchical))
        #expect(view.mode == .some(.hierarchical))
    }

    @Test func theInnermostModeWins() {
        let view = Drawn(Image(systemName: "star.fill").symbolRenderingMode(.multicolor).symbolRenderingMode(.palette))
        #expect(view.mode == .some(.multicolor))
    }

    @Test func theRendererIsToldTheMode() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let cases: [(SymbolRenderingMode?, RenderSymbolMode)] = [
            (nil, .monochrome), (.monochrome, .monochrome), (.hierarchical, .hierarchical),
            (.multicolor, .multicolor), (.palette, .palette([RenderColor(red: 1, green: 0, blue: 0, alpha: 1)])),
        ]
        for (mode, expected) in cases {
            let view = Drawn(Image(systemName: "star.fill").foregroundColor(red).symbolRenderingMode(mode))
            guard case let .systemSymbol(_, _, _, rendered)? = try view.renderSource() else {
                Issue.record("no symbol for \(String(describing: mode))"); continue
            }
            #expect(rendered == expected)
        }
    }
}
