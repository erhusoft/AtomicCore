import Testing
import Foundation
@testable import AtomicCore

@Suite("Symbol and SubviewsCollection Tests")
@MainActor
struct SymbolAndSubviewsCollectionTests {
    
    @Test("SymbolRenderingMode predefined modes and equality")
    func symbolRenderingModeBasics() {
        let hierarchical = SymbolRenderingMode.hierarchical
        let monochrome = SymbolRenderingMode.monochrome
        let multicolor = SymbolRenderingMode.multicolor
        let palette = SymbolRenderingMode.palette
        
        #expect(hierarchical != monochrome)
        #expect(monochrome != multicolor)
        #expect(multicolor != palette)
        #expect(hierarchical == SymbolRenderingMode.hierarchical)
        
        let custom = SymbolRenderingMode(identifier: "custom.mode")
        #expect(custom.identifier == "custom.mode")
    }

    @Test("Symbol color and variable value modes")
    func symbolModesBasics() {
        #expect(SymbolColorRenderingMode.flat != .gradient)
        #expect(SymbolVariableValueMode.color != .draw)
    }


    @Test("KeyframeAnimator view construction and body evaluation")
    func keyframeAnimatorBasics() {
        struct AnimationValues: Equatable, Sendable {
            var scale: Double = 1.0
            var opacity: Double = 1.0
        }
        
        let initial = AnimationValues()
        let animator = KeyframeAnimator(initialValue: initial, repeating: true) { values in
            Text("Scale: \(values.scale)")
        } keyframes: { _ in
            KeyframeTrack(\AnimationValues.scale) { LinearKeyframe(2.0, duration: 0.1) }
        }
        
        #expect(animator.initialValue == initial)
        #expect(animator.repeating == true)
    }
}
