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

/// The rects of the colors drawn, in order.
private func rects<V: View>(_ view: V) -> [LayoutRect] {
    draw(view).compactMap { item in
        if case .fillRect? = item.content { LayoutRect(origin: item.frame, size: item.size) } else { nil }
    }
}

private func box(_ width: Double, _ height: Double) -> some View {
    Color(red: 1, green: 0, blue: 0).frame(width: width, height: height)
}

private enum MiddleOfTop: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height / 4 }
}

private struct Diagonal: Layout {
    var anchor: UnitPoint = .topLeading

    func sizeThatFits(proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Void) -> LayoutSize {
        subviews.reduce(LayoutSize(width: 0, height: 0)) { total, subview in
            let size = subview.sizeThatFits(.unspecified)
            return LayoutSize(width: total.width + size.width, height: total.height + size.height)
        }
    }

    func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
                       cache: inout Void) {
        var point = bounds.origin
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            subview.place(at: LayoutPoint(x: point.x + anchor.x * size.width, y: point.y + anchor.y * size.height),
                          anchor: anchor, proposal: .unspecified)
            point = LayoutPoint(x: point.x + size.width, y: point.y + size.height)
        }
    }
}

private struct Rank: LayoutValueKey {
    static let defaultValue = 0
}

/// Places its subviews left to right by rank, lowest first, and fills the height it is offered.
private struct ByRank: Layout {
    func sizeThatFits(proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Void) -> LayoutSize {
        LayoutSize(width: subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width },
                   height: proposal.height ?? 10)
    }

    func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
                       cache: inout Void) {
        var x = bounds.origin.x
        for subview in subviews.sorted(by: { $0[Rank.self] < $1[Rank.self] }) {
            subview.place(at: LayoutPoint(x: x, y: bounds.origin.y), proposal: .unspecified)
            x += subview.sizeThatFits(.unspecified).width
        }
    }
}

/// Offers its first subview the whole container and places the others after its bottom-right corner.
private struct Stretch: Layout {
    func sizeThatFits(proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Void) -> LayoutSize {
        LayoutSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }

    func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
                       cache: inout Void) {
        guard let first = subviews.first else { return }
        let size = first.sizeThatFits(ProposedLayoutSize(width: bounds.width - 10, height: bounds.height))
        first.place(at: bounds.origin, proposal: ProposedLayoutSize(width: size.width, height: size.height))
        for subview in subviews.dropFirst() {
            subview.place(at: LayoutPoint(x: bounds.origin.x + size.width, y: bounds.origin.y + size.height),
                          proposal: .unspecified)
        }
    }
}

@Suite(.serialized) @MainActor
 struct AlignmentGuidesInViewsTests {
    @Test func aGuideMovesAViewInAStack() {
        let found = rects(VStack(alignment: .leading, spacing: 0) {
            box(20, 10).alignmentGuide(.leading) { _ in 10 }
            box(40, 10)
        })
        #expect(found == [LayoutRect(x: 0, y: 0, width: 20, height: 10), LayoutRect(x: 10, y: 10, width: 40, height: 10)])
    }

    @Test func aGuideCanReadTheDefaultItReplaces() {
        let found = rects(HStack(alignment: .top, spacing: 0) {
            box(10, 40)
            box(10, 10).alignmentGuide(.top) { d in d[.top] - 15 }
        })
        #expect(found.map(\.origin.y) == [0, 15])
    }

    @Test func aCustomAlignmentUsesItsDefaultAndTheGuidesViewsSet() {
        let middle = VerticalAlignment(MiddleOfTop.self)
        #expect(middle == VerticalAlignment(MiddleOfTop.self) && middle != .center)
        // By default the guide is a quarter of the way down each view.
        let byDefault = rects(HStack(alignment: middle, spacing: 0) { box(10, 40); box(10, 20) })
        #expect(byDefault.map(\.origin.y) == [0, 5])
        let set = rects(HStack(alignment: middle, spacing: 0) {
            box(10, 40)
            box(10, 20).alignmentGuide(middle) { d in d.height }
        })
        #expect(set.map(\.origin.y) == [10, 0])
    }

    @Test func textAlignsByItsBaselineEvenWhenPadded() {
        let items = draw(HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("A").font(.system(size: 20)).padding(5)
            box(10, 10)
        })
        let text = items.first { if case .text? = $0.content { true } else { false } }
        let color = items.first { if case .fillRect? = $0.content { true } else { false } }
        // The text's baseline is 19 below its top, the padding adds 5; the box's baseline is its bottom.
        #expect(text?.frame.y == 5)
        #expect(color?.frame.y == 14)
    }

    @Test func aZStackLinesUpGuidesAndGrowsToHoldThem() {
        let found = rects(ZStack(alignment: .topLeading) {
            box(40, 40)
            box(10, 10).alignmentGuide(.leading) { _ in -5 }.alignmentGuide(.top) { _ in 50 }
        }.fixedSize())
        #expect(found[1].origin.x == 5)
        #expect(found[0].origin.y == 50 && found[1].origin.y == 0)
    }

    @Test func viewDimensionsKnowWhichGuidesAreExplicit() {
        var dimensions = ViewDimensions(width: 20, height: 10)
        #expect(dimensions[.trailing] == 20 && dimensions[.bottom] == 10 && dimensions[.firstTextBaseline] == 10)
        #expect(dimensions[explicit: .leading] == nil)
        dimensions.explicitGuides[HorizontalAlignment.leading.guide] = { $0[.leading] + 3 }
        #expect(dimensions[explicit: .leading] == 3 && dimensions[.leading] == 3)
    }

    @Test func centeredInnerStackDoesNotLeakLeadingGuideIntoOuterStack() {
        let view = VStack(alignment: .leading, spacing: 0) {
            box(40, 10)
            VStack(alignment: .leading, spacing: 0) {
                box(60, 20)
            }
            .frame(width: 60, height: 20)
            .frame(maxWidth: .infinity, alignment: .center)
            box(100, 10)
        }
        let found = rects(view.frame(width: 200, height: 100, alignment: .topLeading))
        #expect(found.count == 3)
        // Outer leading items stay at x == 0; the inner 60pt stack is centered at x == 70 within 200pt.
        #expect(found[0].origin.x == 0)
        #expect(found[1].origin.x == 70)
        #expect(found[2].origin.x == 0)
    }
}

@Suite(.serialized) @MainActor
 struct CustomLayoutInViewsTests {
    @Test func aLayoutPlacesEachSubview() {
        let found = rects(Diagonal { box(10, 10); box(20, 10); box(10, 10) }.fixedSize())
        #expect(found.map(\.origin) == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 10, y: 10), LayoutPoint(x: 30, y: 20)])
    }

    @Test func placingByTheCenterAnchorGivesTheSameDiagonal() {
        let found = rects(Diagonal(anchor: .center) { box(10, 10); box(20, 10) }.fixedSize())
        #expect(found.map(\.origin) == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 10, y: 10)])
    }

    @Test func aSingleViewIsTheLayoutsOnlySubview() {
        #expect(rects(Diagonal { box(10, 10) }.padding(5)).first?.origin == LayoutPoint(x: 5, y: 5))
    }

    @Test func subviewsOfAForEachAndOfACompositeViewAreSeparate() {
        let found = rects(Diagonal { ForEach(0..<3, id: \.self) { _ in box(10, 10) } }.fixedSize())
        #expect(found.count == 3 && found[2].origin == LayoutPoint(x: 20, y: 20))
    }

    @Test func layoutValuesReachTheLayout() {
        let found = rects(ByRank {
            box(10, 10).layoutValue(key: Rank.self, value: 2)
            box(20, 10).layoutValue(key: Rank.self, value: 1)
            box(30, 10)
        }.frame(height: 10))
        #expect(found.map(\.origin.x) == [50, 30, 0])
    }

    @Test func aSpacerTakesWhatTheLayoutOffersInBothAxes() {
        // Measured without a proposal the spacer takes its minimum, 8; the 18 points are centered in the 60.
        let found = rects(ByRank { Spacer(); box(10, 10) }.frame(width: 60, height: 10))
        #expect(found.first?.origin.x == 29)
        let grows = rects(Stretch { Spacer(); box(10, 10) }.frame(width: 60, height: 30))
        #expect(grows.first?.origin == LayoutPoint(x: 50, y: 30))
    }

    @Test func stackLayoutsAndAnyLayoutBehaveLikeStacks() {
        #expect(rects(HStackLayout(alignment: .top) { box(10, 20); box(10, 10) }).map(\.origin)
            == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 18, y: 0)])
        #expect(rects(AnyLayout(VStackLayout(spacing: 2)) { box(10, 10); box(10, 10) }).map(\.origin)
            == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 0, y: 12)])
        #expect(rects(ZStackLayout(alignment: .bottomTrailing) { box(20, 20); box(10, 10) }).map(\.origin)
            == [LayoutPoint(x: 0, y: 0), LayoutPoint(x: 10, y: 10)])
    }

    @Test func subviewsReportTheirSpacingPriorityAndDimensions() {
        let engine = LayoutEngineBox { _ in LayoutSize(width: 30, height: 10) }
        let subview = LayoutSubview(engine: engine)
        #expect(subview.priority == 0)
        #expect(subview.dimensions(in: .unspecified)[.trailing] == 30)
        #expect(subview.spacing.distance(to: subview.spacing, along: .horizontal) == 8)
        var cache: Void = ()
        // A layout that says nothing takes the spacing of what it holds.
        let spacing = Diagonal().spacing(subviews: LayoutSubviews(subviews: [subview]), cache: &cache)
        #expect(spacing.distance(to: subview.spacing, along: .horizontal) == 8)
    }
}
