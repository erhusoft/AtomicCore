import Testing
@_spi(Host) @testable import AtomicCore
import AtomicGraph

@Suite("TextAndFontTests")
@MainActor
struct TextAndFontTests {
    @Test
    func fontSystemAndPresets() {
        let f1 = Font.system(size: 16, weight: .bold, design: .monospaced)
        if case .system(let size, let weight, let design) = f1.storage {
            #expect(size == 16)
            #expect(weight == .bold)
            #expect(design == .monospaced)
        } else {
            Issue.record("Expected system font storage")
        }

        let body = Font.body
        if case .textStyle(let style, _, _) = body.storage {
            #expect(style == .body)
        } else {
            Issue.record("Expected textStyle font storage")
        }
    }

    @Test
    func textCreationAndComposition() {
        let t1 = Text("Hello")
        let t2 = Text(verbatim: " World")
        let combined = t1 + t2

        if case .combined(let first, let second) = combined.storage {
            #expect(first == t1)
            #expect(second == t2)
        } else {
            Issue.record("Expected combined storage")
        }
    }

    @Test
    func textModifiersAndStyling() {
        let t = Text("Formatted")
            .font(.headline)
            .foregroundColor(.blue)
            .bold()
            .italic()

        #expect(t.modifiers.count == 1)
        #expect(t.modifiers[0].font == .headline)
        #expect(t.modifiers[0].foregroundColor == .blue)
        #expect(t.modifiers[0].bold == true)
        #expect(t.modifiers[0].italic == true)
    }

    @Test
    func textConformsToViewAndEvaluatesInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            capturedOutputs = h.makeRootView(Text("In Graph")) { value, inputs in
                Text._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        #expect(capturedOutputs != nil)
        #expect(capturedOutputs?[DisplayListOutputKey.self] != nil)
    }
}
