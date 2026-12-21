import Testing
import AtomicGraph
@_spi(Host) import AtomicCore
@testable import AtomicCore

@Suite("VisualModifiersAndContainersTests")
@MainActor
struct VisualModifiersAndContainersTests {

    @Test func opacityHiddenAndOffsetModifiers() {
        let text = Text("Hello")
        let withOpacity = text.opacity(0.5)
        #expect(withOpacity.modifier.opacity == 0.5)

        let withHidden = text.hidden(true)
        #expect(withHidden.modifier.isHidden == true)

        let withOffset = text.offset(x: 10, y: 20)
        #expect(withOffset.modifier.offset.width == 10)
        #expect(withOffset.modifier.offset.height == 20)
    }

    @Test func groupEvaluatesContentInGraph() {
        let group = Group {
            Text("Item 1")
        }
        #expect(group.content == Text("Item 1"))

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            capturedOutputs = h.makeRootView(group) { value, inputs in
                Group<Text>._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        #expect(capturedOutputs != nil)
    }

    @Test func imageModelAndModifiers() {
        let img1 = Image("avatar", bundle: "Assets")
        #expect(img1.storage == .named("avatar", bundle: "Assets"))
        #expect(img1.label == Text("avatar"))
        #expect(!img1.isResizable)
        #expect(img1.scale == .medium)

        let img2 = Image(systemName: "star.fill")
        #expect(img2.storage == .system("star.fill"))
        #expect(img2.label == Text("star.fill"))

        let resizableImg = img2.resizable().imageScale(.large)
        #expect(resizableImg.isResizable)
        #expect(resizableImg.scale == .large)

        let decorativeImg = Image(decorative: "bg")
        #expect(decorativeImg.label == nil)
    }

    @Test func imageEvaluatesInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            capturedOutputs = h.makeRootView(Image(systemName: "circle")) { value, inputs in
                Image._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        #expect(capturedOutputs != nil)
        #expect(capturedOutputs?[DisplayListOutputKey.self] != nil)
    }
}
