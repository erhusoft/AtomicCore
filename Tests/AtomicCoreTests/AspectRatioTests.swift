import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct Photo: PlatformImageProvider {
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize? {
        LayoutSize(width: 40, height: 20)
    }
}

/// The first item the view draws.
private func drawn<V: View>(_ view: V) -> DisplayListItem? {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.data.environment.value.imageProvider = Photo()
    host.render(at: Time(seconds: 1)) { _ in }
    return outputs?[DisplayListOutputKey.self]?.value.items.first
}

@Suite(.serialized) @MainActor
 struct AspectRatioTests {
    private let photo = Image("p").resizable()

    @Test func scaledToFitCentersAnImageInsideItsParent() {
        let item = drawn(photo.scaledToFit().frame(width: 100, height: 100))
        #expect(item?.size == LayoutSize(width: 100, height: 50))
        #expect(item?.frame == LayoutPoint(x: 0, y: 25))
    }

    @Test func scaledToFillOverflowsWithoutClipping() {
        let item = drawn(photo.scaledToFill().frame(width: 100, height: 100))
        #expect(item?.size == LayoutSize(width: 200, height: 100))
        #expect(item?.frame == LayoutPoint(x: -50, y: 0))
    }

    @Test func aGivenRatioShapesTheSpaceOffered() {
        let wide = Color.red.aspectRatio(LayoutSize(width: 3, height: 2), contentMode: .fit)
        #expect(drawn(wide.frame(width: 120, height: 60))?.size == LayoutSize(width: 90, height: 60))
        let square = photo.aspectRatio(1, contentMode: .fit)
        #expect(drawn(square.frame(width: 100, height: 60))?.size == LayoutSize(width: 60, height: 60))
        #expect(drawn(photo.aspectRatio(2, contentMode: .fill).frame(width: 100, height: 60))?.size
            == LayoutSize(width: 120, height: 60))
    }

    @Test func inAStackOnlyTheWidthIsLimited() {
        #expect(drawn(VStack { photo.scaledToFit() }.frame(width: 80))?.size == LayoutSize(width: 80, height: 40))
    }
}
