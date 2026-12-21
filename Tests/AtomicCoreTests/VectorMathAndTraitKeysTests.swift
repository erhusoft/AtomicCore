import Testing
import Foundation
@testable import AtomicCore

struct CustomAnimatablePoint: _VectorMath, Equatable {
    var animatableData: AnimatablePair<Double, Double>

    init(x: Double, y: Double) {
        self.animatableData = AnimatablePair(first: x, second: y)
    }
}

enum TestTagTraitKey: _ViewTraitKey {
    static var defaultValue: String { "default" }
}

@Suite("VectorMath, TraitKeys, and AnimatableValues Tests")
@MainActor
struct VectorMathAndTraitKeysTests {

    @Test("VectorMath operations")
    func testVectorMathOperations() {
        var p1 = CustomAnimatablePoint(x: 3.0, y: 4.0)
        #expect(p1.magnitude == 5.0)

        let p2 = CustomAnimatablePoint(x: 1.0, y: 2.0)
        let sum = p1 + p2
        #expect(sum == CustomAnimatablePoint(x: 4.0, y: 6.0))

        let diff = p1 - p2
        #expect(diff == CustomAnimatablePoint(x: 2.0, y: 2.0))

        let scaled = p1 * 2.0
        #expect(scaled == CustomAnimatablePoint(x: 6.0, y: 8.0))

        let divided = scaled / 2.0
        #expect(divided == p1)

        let negated = -p1
        #expect(negated == CustomAnimatablePoint(x: -3.0, y: -4.0))

        p1 += p2
        #expect(p1 == CustomAnimatablePoint(x: 4.0, y: 6.0))

        p1 -= p2
        #expect(p1 == CustomAnimatablePoint(x: 3.0, y: 4.0))

        p1 *= 3.0
        #expect(p1 == CustomAnimatablePoint(x: 9.0, y: 12.0))

        p1 /= 3.0
        #expect(p1 == CustomAnimatablePoint(x: 3.0, y: 4.0))
    }

    @Test("ViewTraitKey and modifiers")
    @MainActor
    func testViewTraitKey() {
        #expect(TestTagTraitKey.defaultValue == "default")

        let view = EmptyView()._trait(TestTagTraitKey.self, "custom_tag")
        #expect(view != nil)

        let conditionalView = EmptyView()._trait(TestTagTraitKey.self, "conditional_tag", isEnabled: true)
        #expect(conditionalView != nil)
    }

    @Test("TextVariantPreference conformances")
    func testTextVariantPreference() {
        let fixed: FixedTextVariant = .fixed
        #expect(fixed._preference is _TextVariantPreference<FixedTextVariant>)

        let sizeDep: SizeDependentTextVariant = .sizeDependent
        #expect(sizeDep._preference is _TextVariantPreference<SizeDependentTextVariant>)
    }

    @Test("_LocalizationInfo equality")
    func testLocalizationInfo() {
        let noneInfo = _LocalizationInfo.none
        #expect(noneInfo == .none)

        let verbatim1 = _LocalizationInfo.verbatim("hello")
        let verbatim2 = _LocalizationInfo.verbatim("hello")
        let verbatim3 = _LocalizationInfo.verbatim("world")
        #expect(verbatim1 == verbatim2)
        #expect(verbatim1 != verbatim3)
        #expect(verbatim1 != noneInfo)

        let loc1 = _LocalizationInfo.localized(key: "TITLE", tableName: "Localizable", bundle: nil, hasFormatting: false)
        let loc2 = _LocalizationInfo.localized(key: "TITLE", tableName: "Localizable", bundle: nil, hasFormatting: false)
        let loc3 = _LocalizationInfo.localized(key: "SUBTITLE", tableName: "Localizable", bundle: nil, hasFormatting: false)
        #expect(loc1 == loc2)
        #expect(loc1 != loc3)
        #expect(loc1 != verbatim1)
    }

    @available(macOS 14.0, iOS 17.0, tvOS 17.0, watchOS 10.0, *)
    @Test("AnimatableValues parameter pack arithmetic")
    func testAnimatableValues() {
        let v1 = AnimatableValues(3.0, 4.0)
        let v2 = AnimatableValues(1.0, 2.0)

        #expect(v1.magnitudeSquared == 25.0)

        let sum = v1 + v2
        #expect(sum == AnimatableValues(4.0, 6.0))

        let diff = v1 - v2
        #expect(diff == AnimatableValues(2.0, 2.0))

        var vMut = v1
        vMut.scale(by: 2.0)
        #expect(vMut == AnimatableValues(6.0, 8.0))

        let zero = AnimatableValues<Double, Double>.zero
        #expect(zero == AnimatableValues(0.0, 0.0))

        let typedInit = AnimatableValues(Double.self, Double.self)
        #expect(typedInit == zero)

        let scaledBy = v1.scaled(by: 3.0)
        #expect(scaledBy == AnimatableValues(9.0, 12.0))
    }
}
