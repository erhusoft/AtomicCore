import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct LimitReader: View {
    @Environment(\.lineLimit) private var limit
    var body: some View { Text("limit \(limit.map(String.init) ?? "none")") }
}

private func readLineLimit<V: View>(_ view: V) -> String? {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    return items.compactMap {
        if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
    }.first
}

private struct TintReader: View {
    @Environment(\._tint) private var tint
    var body: some View { Text(tint == Color(red: 1, green: 0, blue: 0) ? "red" : "other") }
}

@Suite("Environment, Fixed Layout, and Foreground Modifiers Tests")
@MainActor
struct EnvironmentFixedLayoutAndForegroundModifiersTests {

    @Test("_EnvironmentKeyTransformModifier transforms environment values")
    func environmentKeyTransformModifierBasics() {
        struct MockKey: EnvironmentKey {
            static let defaultValue: Int = 10
        }

        let modifier = _EnvironmentKeyTransformModifier(keyPath: \EnvironmentValues.lineLimit) { limit in
            limit = (limit ?? 0) + 1
        }
        let view = Text("Hello").modifier(modifier)
        #expect(view.modifier.keyPath == \EnvironmentValues.lineLimit)
    }

    @Test("accentColor sets the tint")
    func accentColorSetsTheTint() {
        #expect(readLineLimit(TintReader().accentColor(Color(red: 1, green: 0, blue: 0))) == "red")
        #expect(readLineLimit(TintReader()) == "other")
    }

    @Test("transformEnvironment changes the value set further out")
    func transformEnvironmentChangesTheOuterValue() {
        #expect(readLineLimit(LimitReader().transformEnvironment(\.lineLimit) { $0 = ($0 ?? 0) + 1 }
            .environment(\.lineLimit, 4)) == "limit 5")
        #expect(readLineLimit(LimitReader().transformEnvironment(\.lineLimit) { $0 = ($0 ?? 0) + 1 }) == "limit 1")
        #expect(readLineLimit(LimitReader().transformEnvironment(\.lineLimit) { _ in }
            .environment(\.lineLimit, 4)) == "limit 4")
    }

    @Test("_EnvironmentBackgroundStyleModifier creation")
    func environmentBackgroundStyleModifierBasics() {
        let modifier = _EnvironmentBackgroundStyleModifier()
        let view = Text("Bg").modifier(modifier)
        #expect(type(of: view.modifier) == _EnvironmentBackgroundStyleModifier.self)
    }

    @Test("_FixedSizeLayout proposals and axes")
    func fixedSizeLayoutBasics() {
        let fixed = _FixedSizeLayout(horizontal: true, vertical: false)
        #expect(fixed.horizontal == true)
        #expect(fixed.vertical == false)

        let view = Text("Fixed").modifier(fixed)
        #expect(view.modifier.horizontal == true)
    }

    @Test("_ForegroundColorModifier color assignment")
    func foregroundColorModifierBasics() {
        let modifier = _ForegroundColorModifier(color: Color.red)
        #expect(modifier.color == Color.red)

        let view = Text("Red").modifier(modifier)
        #expect(view.modifier.color == Color.red)
    }

    @Test("_ForegroundLayerColorMatrixEffect matrix assignment")
    func foregroundLayerColorMatrixEffectBasics() {
        let matrix = _ColorMatrix.identity
        let effect = _ForegroundLayerColorMatrixEffect(matrix: matrix)
        #expect(effect.matrix == matrix)
    }

    @Test("_EventDebugTriggers options and flags")
    func eventDebugTriggersBasics() {
        var triggers = _EventDebugTriggers()
        #expect(triggers.flags == 0)

        triggers.enableHover = true
        #expect(triggers.enableHover == true)
        #expect(triggers.flags != 0)
    }
}
