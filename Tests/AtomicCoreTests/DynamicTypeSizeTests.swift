import Testing
@testable import AtomicCore

@Suite("DynamicTypeSizeTests")
@MainActor
struct DynamicTypeSizeTests {
    @Test
    func testDynamicTypeSizeComparisonAndAccessibility() {
        #expect(DynamicTypeSize.xSmall < DynamicTypeSize.small)
        #expect(DynamicTypeSize.small < DynamicTypeSize.medium)
        #expect(DynamicTypeSize.medium < DynamicTypeSize.large)
        #expect(DynamicTypeSize.large < DynamicTypeSize.xLarge)
        #expect(DynamicTypeSize.xLarge < DynamicTypeSize.xxLarge)
        #expect(DynamicTypeSize.xxLarge < DynamicTypeSize.xxxLarge)
        #expect(DynamicTypeSize.xxxLarge < DynamicTypeSize.accessibility1)
        #expect(DynamicTypeSize.accessibility1 < DynamicTypeSize.accessibility5)

        #expect(!DynamicTypeSize.large.isAccessibilitySize)
        #expect(!DynamicTypeSize.xxxLarge.isAccessibilitySize)
        #expect(DynamicTypeSize.accessibility1.isAccessibilitySize)
        #expect(DynamicTypeSize.accessibility5.isAccessibilitySize)
    }

    @Test
    func testContentSizeCategoryAccessibility() {
        #expect(!ContentSizeCategory.large.isAccessibilityCategory)
        #expect(!ContentSizeCategory.extraExtraExtraLarge.isAccessibilityCategory)
        #expect(ContentSizeCategory.accessibilityMedium.isAccessibilityCategory)
        #expect(ContentSizeCategory.accessibilityExtraExtraExtraLarge.isAccessibilityCategory)
    }

    @Test
    func testLegibilityWeight() {
        var env = EnvironmentValues()
        #expect(env.legibilityWeight == nil)
        env.legibilityWeight = .bold
        #expect(env.legibilityWeight == .bold)
    }

    @Test
    func testScaledMetricDefaults() {
        let metric = ScaledMetric(wrappedValue: 16.0)
        #expect(metric.wrappedValue == 16.0) // default env is .large (factor 1.0)
    }

    @Test
    func testDynamicTypeSizeModifiers() {
        let view = Text("Hello").dynamicTypeSize(.xSmall)
        let _ = view

        let rangeView = Text("Hello").dynamicTypeSize(...DynamicTypeSize.large)
        let _ = rangeView
    }
}
