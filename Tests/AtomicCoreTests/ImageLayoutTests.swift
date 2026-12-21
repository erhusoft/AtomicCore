import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct FakeImages: PlatformImageProvider {
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize? {
        switch image {
        case .named: LayoutSize(width: 40, height: 30)
        case .system: LayoutSize(width: pointSize, height: pointSize)
        case .loaded: nil
        }
    }
}

private func items<V: View>(_ view: V) -> [DisplayListItem] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.data.environment.value.imageProvider = FakeImages()
    host.render(at: Time(seconds: 1)) { _ in }
    return outputs?[DisplayListOutputKey.self]?.value.items ?? []
}

@Suite(.serialized) @MainActor
 struct ImageLayoutTests {
    @Test func anImageTakesItsOwnSize() {
        let list = items(VStack { Image("photo") })
        #expect(list.map(\.size) == [LayoutSize(width: 40, height: 30)])
        #expect(list.first?.content == .image(name: "photo", bundle: nil, isSystem: false))
    }

    @Test func aResizableImageFillsItsFrame() {
        let list = items(Image("photo").resizable().frame(width: 100, height: 60))
        #expect(list.map(\.size) == [LayoutSize(width: 100, height: 60)])
    }

    @Test func aSymbolFollowsTheFontAndColorAroundIt() {
        let list = items(Image(systemName: "star").font(.system(size: 30))
            .foregroundColor(Color(red: 1, green: 0, blue: 0)))
        #expect(list.map(\.size) == [LayoutSize(width: 30, height: 30)])
        #expect(list.first?.content == .symbol(name: "star", pointSize: 30, red: 1, green: 0, blue: 0, alpha: 1))
    }
}
