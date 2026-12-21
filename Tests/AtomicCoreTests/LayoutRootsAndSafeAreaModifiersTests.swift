import Testing
import Foundation
@testable import AtomicCore

@Suite("Layout Roots, Safe Area, and Trait Modifiers Tests")
@MainActor
struct LayoutRootsAndSafeAreaModifiersTests {

    @Test("_SafeAreaIgnoringLayout edges")
    func safeAreaIgnoringLayoutBasics() {
        let layout = _SafeAreaIgnoringLayout(edges: .all)
        #expect(layout.edges == .all)

        let view = Text("IgnoreSafe").modifier(layout)
        #expect(view.modifier.edges == .all)
    }

    @Test("_SafeAreaRegionsIgnoringLayout regions and edges")
    func safeAreaRegionsIgnoringLayoutBasics() {
        let layout = _SafeAreaRegionsIgnoringLayout(regions: .all, edges: .top)
        #expect(layout.regions == .all)
        #expect(layout.edges == .top)

        let view = Text("Regions").modifier(layout)
        #expect(view.modifier.regions == .all)
    }

    @Test("_ScrollLayout axes")
    func scrollLayoutBasics() {
        let layout = _ScrollLayout(axes: .vertical)
        #expect(layout.axes == .vertical)

        let view = Text("Scroll").modifier(layout)
        #expect(view.modifier.axes == .vertical)
    }

    @Test("_LayoutRoot creation")
    func layoutRootBasics() {
        let root = _LayoutRoot()
        let view = Text("Root").modifier(root)
        #expect(type(of: view.modifier) == _LayoutRoot.self)
    }

    @Test("_LayoutTrait and _LayoutTraits")
    func layoutTraitsBasics() {
        let trait = _LayoutTrait(name: "priority", value: 1.0)
        #expect(trait.name == "priority")
        #expect(trait.value == 1.0)

        var traits = _LayoutTraits()
        traits.append(trait)
        #expect(traits.count == 1)
        #expect(traits.traits.first?.name == "priority")
    }

    @Test("_TagTraitWritingModifier value")
    func tagTraitWritingModifierBasics() {
        let modifier = _TagTraitWritingModifier(tag: "myTag")
        #expect(modifier.tag == "myTag")

        let view = Text("Tagged").modifier(modifier)
        #expect(view.modifier.tag == "myTag")
    }

    @Test("_ValueActionModifier action execution")
    func valueActionModifierBasics() {
        var observed = ""
        let modifier = _ValueActionModifier(value: "hello") { val in
            observed = val
        }
        modifier.perform()
        #expect(observed == "hello")

        let view = Text("ValAction").modifier(modifier)
        #expect(view.modifier.value == "hello")
    }

    @Test("_ValueTransactionModifier transaction mutation")
    func valueTransactionModifierBasics() {
        let modifier = _ValueTransactionModifier(value: 42) { val, t in
            if val == 42 {
                t.disablesAnimations = true
            }
        }
        var trans = Transaction()
        modifier.apply(to: &trans)
        #expect(trans.disablesAnimations == true)
    }
}
