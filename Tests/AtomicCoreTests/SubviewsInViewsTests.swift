import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> [DisplayListItem] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
}

private func rects<V: View>(_ view: V) -> [LayoutRect] {
    draw(view).compactMap { item in
        if case .fillRect? = item.content { LayoutRect(origin: item.frame, size: item.size) } else { nil }
    }
}

private func box(_ width: Double, _ height: Double = 10) -> some View {
    Color(red: 1, green: 0, blue: 0).frame(width: width, height: height)
}

private struct RankKey: ContainerValueKey {
    static let defaultValue = 0
}

extension ContainerValues {
    fileprivate var rank: Int {
        get { self[RankKey.self] }
        set { self[RankKey.self] = newValue }
    }
}

/// A section for these tests, as `Section` in AtomicUI is.
private struct TestSection<Header: View, Content: View>: _RemoveGlobalActorIsolation, View, _SectionProducing {
    let header: Header
    let content: Content
    var body: some View { VStack(spacing: 0) { header; content } }
    var _sectionHeader: any View { header }
    var _sectionContent: any View { content }
    var _sectionFooter: any View { EmptyView() }
}

@ViewBuilder private func mixedContent(show: Bool, extra: Int?) -> some View {
    box(10)
    ForEach(0..<3, id: \.self) { index in box(Double(20 + index)) }
    if show { box(40) } else { box(50) }
    if let extra { box(Double(extra)) }
    EmptyView()
}

@Suite(.serialized) @MainActor
 struct SubviewsInViewsTests {
    @Test func contentSplitsIntoItsSubviews() {
        let found = subviews(of: mixedContent(show: false, extra: nil))
        #expect(found.count == 5)
        #expect(subviews(of: mixedContent(show: true, extra: 7)).count == 6)
        #expect(subviews(of: box(10)).count == 1)
        #expect(subviews(of: AnyView(mixedContent(show: true, extra: nil))).count == 5)
    }

    @Test func subviewIdentitiesAreStableAndDistinct() {
        let first = subviews(of: ForEach([5, 7], id: \.self) { box(Double($0)) })
        let again = subviews(of: ForEach([7, 5], id: \.self) { box(Double($0)) })
        #expect(first[0].id != first[1].id)
        #expect(first[0].id == again[1].id)
        let shown = subviews(of: mixedContent(show: true, extra: nil))[4].id
        let hidden = subviews(of: mixedContent(show: false, extra: nil))[4].id
        #expect(shown != hidden)
    }

    @Test func aGroupCanRearrangeTheSubviews() {
        let content = TupleView((box(10), box(20)))
        let found = rects(Group(subviews: content) { subviews in
            HStack(spacing: 0) {
                subviews[1]
                subviews[0]
            }
        })
        #expect(found.map(\.width) == [20, 10])
        #expect(found.map(\.origin.x) == [0, 20])
    }

    @Test func aCollectionAndItsSlicesDrawTheirSubviews() {
        let content = TupleView((box(10), box(20), box(30)))
        let all = rects(Group(subviews: content) { subviews in VStack(spacing: 0) { subviews } })
        #expect(all.map(\.origin.y) == [0, 10, 20])
        let rest = rects(Group(subviews: content) { subviews in
            VStack(spacing: 0) { subviews[1..<3] }
        })
        #expect(rest.map(\.width) == [20, 30])
    }

    @Test func forEachGoesThroughTheSubviews() {
        let found = rects(VStack(alignment: .leading, spacing: 0) {
            ForEach(subviews: TupleView((box(10), box(20)))) { subview in
                subview.padding(5)
            }
        })
        #expect(found.map(\.origin) == [LayoutPoint(x: 5, y: 5), LayoutPoint(x: 5, y: 25)])
    }

    @Test func containerValuesReachTheSubviews() {
        let content = TupleView((
            box(10).containerValue(\.rank, 2),
            ForEach(0..<2, id: \.self) { _ in box(20) }.containerValue(\.rank, 5),
            box(30)
        ))
        #expect(subviews(of: content).map(\.containerValues.rank) == [2, 5, 5, 0])
        let ordered = rects(Group(subviews: content) { subviews in
            HStack(spacing: 0) {
                ForEach(subviews.sorted { $0.containerValues.rank < $1.containerValues.rank }) { $0 }
            }
        })
        #expect(ordered.map(\.width) == [30, 10, 20, 20])
    }

    @Test func sectionsKeepTheirHeadersAndLooseSubviewsGetSectionsOfTheirOwn() {
        let content = TupleView((
            box(10),
            TestSection(header: box(1), content: TupleView((box(20), box(21)))),
            box(30)
        ))
        let found = sections(of: content)
        #expect(found.count == 3)
        #expect(found.map(\.content.count) == [1, 2, 1])
        #expect(found[1].header.count == 1 && found[0].header.isEmpty && found[1].footer.isEmpty)
        // As subviews, a section gives its content.
        #expect(subviews(of: content).count == 4)
        let drawn = rects(VStack(spacing: 0) {
            ForEach(sections: content) { section in
                HStack(spacing: 0) {
                    section.header
                    section.content
                }
            }
        })
        #expect(drawn.map(\.width) == [10, 1, 20, 21, 30])
        let grouped = rects(Group(sections: content) { sections in
            HStack(spacing: 0) { ForEach(sections) { $0.content[0] } }
        })
        #expect(grouped.map(\.width) == [10, 20, 30])
    }
}
