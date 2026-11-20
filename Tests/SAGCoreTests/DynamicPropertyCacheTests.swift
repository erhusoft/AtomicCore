import Testing
@_spi(Host) @testable import SAGCore
import SwiftAttributeGraph

@Suite("DynamicPropertyCacheTests")
struct DynamicPropertyCacheTests {

    @Test
    func cachesDiscoveryPerTypeAndIgnoresNonDynamicPropertyFields() {
        struct SampleModel: DynamicProperty {
            @State var count: Int = 0
            var plainInt: Int = 42
            var plainText: String = "ignored"
        }

        DynamicPropertyCache.resetForTesting()
        let first = DynamicPropertyCache.fields(for: SampleModel())
        #expect(first.count == 1)
        #expect(first.first?.label == "_count")
        #expect(DynamicPropertyCache.discoveryCountForTesting == 1)

        let second = DynamicPropertyCache.fields(for: SampleModel())
        #expect(second.count == 1)
        #expect(DynamicPropertyCache.discoveryCountForTesting == 1)
    }

    @Test
    func iterativeDiscoveryHandlesTwentyThousandNestedLevelsWithoutStackOverflow() {
        final class DeepNode {
            let next: DeepNode?
            let marker: Int
            init(next: DeepNode?, marker: Int) {
                self.next = next
                self.marker = marker
            }
        }

        struct DeepModel: DynamicProperty {
            let root: DeepNode
            @State var leaf: Int = 7
        }

        var current = DeepNode(next: nil, marker: 0)
        for i in 1...20_000 {
            current = DeepNode(next: current, marker: i)
        }

        DynamicPropertyCache.resetForTesting()
        let fields = DynamicPropertyCache.fields(for: DeepModel(root: current))
        #expect(fields.count == 1)
        #expect(fields.first?.label == "_leaf")
    }
}
