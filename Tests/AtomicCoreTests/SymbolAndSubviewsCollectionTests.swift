import Testing
import Foundation
@testable import AtomicCore

@Suite("Symbol and SubviewsCollection Tests")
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

    @Test("SymbolColorRenderingMode basics and values")
    func symbolColorRenderingModeBasics() {
        let automatic = SymbolColorRenderingMode.automatic
        let monochrome = SymbolColorRenderingMode.monochrome
        let palette = SymbolColorRenderingMode.palette
        
        #expect(automatic != monochrome)
        #expect(monochrome != palette)
        #expect(automatic == SymbolColorRenderingMode.automatic)
    }

    @Test("SymbolVariableValueMode basics")
    func symbolVariableValueModeBasics() {
        let continuous = SymbolVariableValueMode.continuous
        let iterative = SymbolVariableValueMode.iterative
        let none = SymbolVariableValueMode.none
        
        #expect(continuous != iterative)
        #expect(iterative != none)
        #expect(continuous == SymbolVariableValueMode.continuous)
    }

    @Test("SubviewsCollection and SubviewsCollectionSlice behavior")
    func subviewsCollectionAndSlice() {
        let sub1 = Subview(id: 1)
        let sub2 = Subview(id: 2)
        let sub3 = Subview(id: 3)
        
        let collection = SubviewsCollection(subviews: [sub1, sub2, sub3])
        #expect(collection.count == 3)
        #expect(!collection.isEmpty)
        #expect(collection[0].id == 1)
        #expect(collection[2].id == 3)
        
        let slice = collection[1..<3]
        #expect(slice.count == 2)
        #expect(slice.first?.id == 2)
        #expect(slice.last?.id == 3)
        
        let reSubviews = SubviewsCollection(slice)
        #expect(reSubviews.count == 2)
        #expect(reSubviews[0].id == 2)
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
        } keyframes: { values in
            // Return some dummy or placeholder keyframe descriptor
            [values]
        }
        
        #expect(animator.initialValue == initial)
        #expect(animator.repeating == true)
        let bodyView = animator.body
        #expect(type(of: bodyView) == AnyView.self)
    }
}
