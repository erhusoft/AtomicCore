import Testing
import Foundation
@testable import AtomicCore

@Suite("CustomHoverEffect and HoverEffectContent Protocols Tests")
@MainActor
struct HoverEffectProtocolsTests {

    struct MyCustomHoverEffect: CustomHoverEffect {
        func effectValue(inputs: _CustomHoverEffectInputs) -> _CustomHoverEffectOutputs {
            _CustomHoverEffectOutputs()
        }
    }

    struct MyHoverContent: HoverEffectContent {
        func contentValue(inputs: _HoverEffectContentInputs) -> _HoverEffectContentOutputs {
            _HoverEffectContentOutputs()
        }
    }

    @Test("CustomHoverEffect protocol and EmptyHoverEffect")
    func customHoverEffectBasics() {
        let effect = MyCustomHoverEffect()
        let inputs = _CustomHoverEffectInputs()
        let outputs = effect.effectValue(inputs: inputs)
        #expect(type(of: outputs) == _CustomHoverEffectOutputs.self)

        let emptyEffect = EmptyHoverEffect()
        #expect(type(of: emptyEffect) == EmptyHoverEffect.self)
    }

    @Test("HoverEffectContent and EmptyHoverEffectContent")
    func hoverEffectContentBasics() {
        let content = MyHoverContent()
        let inputs = _HoverEffectContentInputs()
        let outputs = content.contentValue(inputs: inputs)
        #expect(type(of: outputs) == _HoverEffectContentOutputs.self)

        let emptyContent = EmptyHoverEffectContent()
        #expect(type(of: emptyContent) == EmptyHoverEffectContent.self)
    }
}
