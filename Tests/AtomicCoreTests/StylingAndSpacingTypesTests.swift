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

        #expect(shape.cornerRadii.topLeading == 10)
        #expect(shape.cornerRadii.bottomLeading == 5)
        #expect(shape.cornerRadii.bottomTrailing == 15)
        #expect(shape.cornerRadii.topTrailing == 20)
        #expect(shape.style == .circular)

        let path = shape.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
    }

    @Test("ViewSpacing combinations and edges")
    func viewSpacingBasics() {
        let zero = ViewSpacing.zero
        #expect(zero.distance(to: zero, along: .horizontal) == 0)
        #expect(zero.distance(to: zero, along: .vertical) == 0)

        // As measured in SwiftUI.
        let standard = ViewSpacing()
        #expect(standard.distance(to: standard, along: .horizontal) == 8)
        #expect(standard.distance(to: standard, along: .vertical) == 8)
        #expect(standard.distance(to: zero, along: .horizontal) == 0)
        #expect(zero.distance(to: standard, along: .vertical) == 0)
        #expect(zero.union(standard).distance(to: standard, along: .vertical) == 0)

        let text = ViewSpacing(.text(TextSpacing(above: 7, below: 9, leading: 1)))
        #expect(text.distance(to: text, along: .vertical) == 1)
        #expect(text.distance(to: ViewSpacing(NodeSpacing()), along: .vertical) == 9)
        #expect(text.distance(to: standard, along: .vertical) == 8)
        #expect(text.distance(to: standard.union(text), along: .vertical) == 1)
        var onTop = standard
        onTop.formUnion(text, edges: .top)
        #expect(text.distance(to: onTop, along: .vertical) == 1)
        #expect(onTop.distance(to: text, along: .vertical) == 8)
    }
}
