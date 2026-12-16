import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct Photo: PlatformImageProvider {
    func size(of image: Image.Storage, pointSize: Double) -> LayoutSize? {
        LayoutSize(width: 40, height: 20)
    }
}

/// The size the only item of the view is drawn at.
private func drawn<V: View>(_ view: V) -> LayoutSize? {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.data.environment.value.imageProvider = Photo()
    host.render(at: Time(seconds: 1)) { _ in }
    return outputs?[DisplayListOutputKey.self]?.value.items.first?.size
}

@Suite(.serialized) struct AspectRatioTests {
    private let photo = Image("p").resizable()

    @Test func scalingKeepsTheShapeOfTheImage() {
        #expect(drawn(photo.scaledToFit().frame(width: 100, height: 100)) == LayoutSize(width: 100, height: 50))
        #expect(drawn(photo.scaledToFill().frame(width: 100, height: 100)) == LayoutSize(width: 200, height: 100))
    }

    @Test func aGivenRatioShapesTheSpaceOffered() {
        let square = photo.aspectRatio(1, contentMode: .fit)
        #expect(drawn(square.frame(width: 100, height: 60)) == LayoutSize(width: 60, height: 60))
        #expect(drawn(photo.aspectRatio(2, contentMode: .fill).frame(width: 100, height: 60))
            == LayoutSize(width: 120, height: 60))
    }

    @Test func inAStackOnlyTheWidthIsLimited() {
        #expect(drawn(VStack { photo.scaledToFit() }.frame(width: 80)) == LayoutSize(width: 80, height: 40))
    }
}
