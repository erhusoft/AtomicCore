import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

@Suite struct ViewCompositionTests {
    struct SampleLeafView: View, Equatable {
        let title: String
        var body: Never { fatalError() }
    }

    struct OtherLeafView: View, Equatable {
        let value: Int
        var body: Never { fatalError() }
    }

    struct CompositeView: View, Equatable {
        let text: String
        var body: SampleLeafView {
            SampleLeafView(title: text)
        }
    }

    struct TestModifier: ViewModifier, Equatable {
        let tag: Int
        func body(content: Content) -> some View {
            content
        }
    }

    @Test func tupleViewStorageAndTypes() {
        let leaf1 = SampleLeafView(title: "Hello")
        let leaf2 = OtherLeafView(value: 42)
        let tuple = TupleView((leaf1, leaf2))

        #expect(tuple.value.0.title == "Hello")
        #expect(tuple.value.1.value == 42)
    }

    @Test func conditionalContentStorage() {
        let leafTrue = SampleLeafView(title: "TrueBranch")
        let leafFalse = OtherLeafView(value: 99)

        let condTrue: _ConditionalContent<SampleLeafView, OtherLeafView> = .init(storage: .trueContent(leafTrue))
        switch condTrue.storage {
        case .trueContent(let content):
            #expect(content.title == "TrueBranch")
        case .falseContent:
            Issue.record("Expected trueContent")
        }

        let condFalse: _ConditionalContent<SampleLeafView, OtherLeafView> = .init(storage: .falseContent(leafFalse))
        switch condFalse.storage {
        case .trueContent:
            Issue.record("Expected falseContent")
        case .falseContent(let content):
            #expect(content.value == 99)
        }
    }

    @Test func viewBuilderEmptyAndSingleBlock() {
        let empty = ViewBuilder.buildBlock()
        #expect(type(of: empty) == EmptyView.self)

        let single = ViewBuilder.buildBlock(SampleLeafView(title: "Single"))
        #expect(single.title == "Single")
    }

    @Test func viewBuilderConditionals() {
        let cond1: _ConditionalContent<SampleLeafView, OtherLeafView> = ViewBuilder.buildEither(first: SampleLeafView(title: "First"))
        switch cond1.storage {
        case .trueContent(let content):
            #expect(content.title == "First")
        case .falseContent:
            Issue.record("Expected first/trueContent")
        }

        let cond2: _ConditionalContent<SampleLeafView, OtherLeafView> = ViewBuilder.buildEither(second: OtherLeafView(value: 123))
        switch cond2.storage {
        case .trueContent:
            Issue.record("Expected second/falseContent")
        case .falseContent(let content):
            #expect(content.value == 123)
        }
    }

    @Test func anyViewTypeErasure() {
        let leaf = SampleLeafView(title: "Erased")
        let anyView = AnyView(leaf)

        #expect(anyView.storage.childType == ObjectIdentifier(SampleLeafView.self))
        let extracted = anyView.storage.content as? SampleLeafView
        #expect(extracted?.title == "Erased")
    }

    @Test func modifiedContentViewAndModifier() {
        let leaf = SampleLeafView(title: "Base")
        let modifier = TestModifier(tag: 7)
        let modified = leaf.modifier(modifier)

        #expect(modified.content == leaf)
        #expect(modified.modifier == modifier)

        let empty = EmptyModifier()
        let modifiedEmpty = leaf.modifier(empty)
        #expect(modifiedEmpty.content == leaf)
        #expect(type(of: modifiedEmpty.modifier) == EmptyModifier.self)
    }

    @Test func makeViewDefaultBodyRuleEvaluation() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            capturedOutputs = h.makeRootView(CompositeView(text: "Hello Graph")) { value, inputs in
                CompositeView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        #expect(capturedOutputs != nil)
        #expect(capturedOutputs?.all.isEmpty == true)
    }

    @Test func graphValueKeyPathProjection() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        host.onInstantiateOutputs = { h in
            GraphHost.inScope(of: h.data.rootSubgraph, in: h.data.graph) {
                let input = h.data.graph.makeInput(
                    ModifiedContent(content: SampleLeafView(title: "Inner"), modifier: TestModifier(tag: 42)),
                    comparison: .comparison(.equatableUnlessPOD)
                )
                let gv = GraphValue(value: input)
                let contentGv = gv[\.content]
                let modifierGv = gv[\.modifier]

                #expect(h.data.graph.value(of: contentGv.value).title == "Inner")
                #expect(h.data.graph.value(of: modifierGv.value).tag == 42)
            }
        }
        host.instantiateIfNeeded()
    }
}
