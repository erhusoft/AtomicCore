import Testing
import Foundation
@testable import AtomicCore

@Suite("Styling and Spacing Types Tests")
@MainActor
struct StylingAndSpacingTypesTests {

    @Test("SymbolVariants operations and pre-defined variants")
    func symbolVariantsBasics() {
        let none = SymbolVariants.none
        let fill = SymbolVariants.fill
        let slash = SymbolVariants.slash
        let circle = SymbolVariants.circle
        let rectangle = SymbolVariants.rectangle

        #expect(none != fill)
        #expect(fill.contains(.fill))
        #expect(!none.contains(.fill))

        var combined = fill
        combined.formUnion(circle)
        #expect(combined.contains(.fill))
        #expect(combined.contains(.circle))
        #expect(!combined.contains(.slash))
    }

    @Test("TintShapeStyle basics")
    func tintShapeStyleBasics() {
        let tint = TintShapeStyle()
        let tint2 = TintShapeStyle()
        #expect(tint == tint2)
    }

    @Test("TypesettingLanguage initialization and predefined instances")
    func typesettingLanguageBasics() {
        let explicitLang = TypesettingLanguage(languageCode: "ja")
        #expect(explicitLang.languageCode == "ja")

        let explicitWithScript = TypesettingLanguage(languageCode: "zh", scriptCode: "Hans")
        #expect(explicitWithScript.languageCode == "zh")
        #expect(explicitWithScript.scriptCode == "Hans")
    }

    @Test("UnevenRoundedRectangle path and corner radii calculation")
    func unevenRoundedRectangleBasics() {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 10,
            bottomLeadingRadius: 5,
            bottomTrailingRadius: 15,
            topTrailingRadius: 20,
            style: .circular
        )

        #expect(shape.topLeadingRadius == 10)
        #expect(shape.bottomLeadingRadius == 5)
        #expect(shape.bottomTrailingRadius == 15)
        #expect(shape.topTrailingRadius == 20)
        #expect(shape.style == .circular)

        let path = shape.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
    }

    @Test("ViewSpacing combinations and edges")
    func viewSpacingBasics() {
        let zero = ViewSpacing.zero
        #expect(zero.distance(to: zero, along: .horizontal) == 0)
        #expect(zero.distance(to: zero, along: .vertical) == 0)

        let customSpacing = ViewSpacing(top: 8, leading: 12, bottom: 16, trailing: 20)
        #expect(customSpacing.top == 8)
        #expect(customSpacing.leading == 12)
        #expect(customSpacing.bottom == 16)
        #expect(customSpacing.trailing == 20)

        var combined = customSpacing
        let other = ViewSpacing(top: 10, leading: 5, bottom: 20, trailing: 15)
        combined.formUnion(other)
        #expect(combined.top == 10)
        #expect(combined.leading == 12)
        #expect(combined.bottom == 20)
        #expect(combined.trailing == 20)
    }
}
