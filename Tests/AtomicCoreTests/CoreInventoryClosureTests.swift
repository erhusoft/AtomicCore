import Testing
@testable import AtomicCore

@Suite @MainActor
 struct CoreInventoryClosureTests {
    @Test func layoutDirectionBehaviorDistinguishesMirrorsAndFixed() {
        #expect(LayoutDirectionBehavior.mirrors != .fixed)
        let set: Set<LayoutDirectionBehavior> = [.mirrors, .fixed, .mirrors]
        #expect(set.count == 2)
    }

    @Test func pinnedScrollableViewsOptionSetCombinesHeadersAndFooters() {
        let headers = PinnedScrollableViews.sectionHeaders
        let footers = PinnedScrollableViews.sectionFooters
        let both: PinnedScrollableViews = [headers, footers]
        #expect(both.contains(.sectionHeaders))
        #expect(both.contains(.sectionFooters))
        #expect(!PinnedScrollableViews().contains(.sectionHeaders))

        let stack = LazyVStack(pinnedViews: both) {
            Text("Row")
        }
        #expect(stack.pinnedViews == both)
    }
}
