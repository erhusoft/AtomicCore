import Testing
import Foundation
@testable import AtomicCore

@Suite("Detached Views and Drawing Effects Tests")
@MainActor
struct DetachedViewsAndDrawingEffectsTests {

    @Test("_DrawingGroupEffect properties and modifier")
    func drawingGroupEffectBasics() {
        let effect = _DrawingGroupEffect(opaque: true, colorMode: .nonLinear)
        #expect(effect.opaque == true)
        #expect(effect.colorMode == .nonLinear)

        let view = Text("Drawing").modifier(effect)
        #expect(view.modifier.opaque == true)
    }

    @Test("_EnabledScrollClipEffect modifier")
    func enabledScrollClipEffectBasics() {
        let effect = _EnabledScrollClipEffect(isEnabled: true)
        #expect(effect.isEnabled == true)

        let view = Text("Clipped").modifier(effect)
        #expect(view.modifier.isEnabled == true)
    }

    @Test("_DetachedKey, _DetachedPlaceholder, and _EmptyDetached")
    func detachedKeyAndPlaceholderBasics() {
        let placeholder = _DetachedPlaceholder()
        let empty = _EmptyDetached()
        #expect(type(of: placeholder) == _DetachedPlaceholder.self)
        #expect(type(of: empty) == _EmptyDetached.self)

        let key = _DetachedKey(id: 10)
        #expect(key.id == 10)
    }

    @Test("_DetachedView wraps detached subtree")
    func detachedViewBasics() {
        let detached = _DetachedView(content: Text("Detached Content"))
        #expect(detached.body == Text("Detached Content"))
    }
}
