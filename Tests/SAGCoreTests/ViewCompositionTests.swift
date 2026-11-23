import Testing
@testable import SAGCore
import SwiftAttributeGraph

@Suite struct ViewCompositionTests {
    struct SampleLeafView: View, Equatable {
        let title: String
        var body: Never { fatalError() }
    }

    struct OtherLeafView: View, Equatable {
        let value: Int
        var body: Never { fatalError() }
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
        #expect(empty is EmptyView)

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
}
