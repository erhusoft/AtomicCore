import Testing
import Foundation
@testable import AtomicCore

@Suite("Variadic and Transitions Tests")
@MainActor
struct VariadicAndTransitionsTests {
    // MARK: - TransactionKey Tests
    struct CustomTransactionTagKey: TransactionKey {
        static let defaultValue: String = "default"
    }

    @Test("TransactionKey storage and equality")
    func testTransactionKey() {
        var tx = Transaction(id: 101)
        #expect(tx[CustomTransactionTagKey.self] == "default")

        tx[CustomTransactionTagKey.self] = "custom-tag"
        #expect(tx[CustomTransactionTagKey.self] == "custom-tag")
    }

    // MARK: - Transition Protocol Tests
    struct TestSlideTransition: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content.opacity(phase.isIdentity ? 1.0 : 0.0)
        }
    }

    @Test("Transition protocol implementation")
    @MainActor
    func testTransitionProtocol() {
        let transition = TestSlideTransition()
        #expect(TestSlideTransition.properties == TransitionProperties())
        let content = PlaceholderContentView<TestSlideTransition>()
        let body = transition.body(content: content, phase: .identity)
        #expect(body != nil)
    }

    // MARK: - VisualEffect Protocol Tests
    @Test("VisualEffect protocol and view modifier")
    func testVisualEffect() {
        let effect = EmptyVisualEffect()
        #expect(effect.animatableData is EmptyAnimatableData)

        let view = Text("Effect").visualEffect { empty, proxy in
            empty
        }
        #expect(view != nil)
    }

    @Test
    func visualEffectSizeAndScalarOverloadsBuildTheSameGeometry() {
        let effect = EmptyVisualEffect()
        let sized = effect.offset(CGSize(width: -8, height: 5))
            .scaleEffect(CGSize(width: 2, height: 0.5), anchor: .bottomTrailing)
        let scalar = effect.offset(x: -8, y: 5)
            .scaleEffect(x: 2, y: 0.5, anchor: .bottomTrailing)
        #expect(sized == scalar)
        #expect(effect.scaleEffect(1.5) == effect.scaleEffect(x: 1.5, y: 1.5))
    }

    // MARK: - _VariadicView Tests
    struct CustomRoot: _VariadicView_MultiViewRoot {}

    @Test("_VariadicView Tree container and Children")
    func testVariadicView() {
        let root = CustomRoot()
        let tree = _VariadicView.Tree(root) {
            Text("A")
            Text("B")
        }
        #expect(tree != nil)

        let children = _VariadicView_Children(elements: [AnyView(Text("1")), AnyView(Text("2"))])
        #expect(children.count == 2)
    }

    // MARK: - _ViewDebug Tests
    @Test("_ViewDebug properties OptionSet")
    func testViewDebugProperties() {
        let props: _ViewDebug.Properties = [.type, .size, .displayList]
        #expect(props.contains(.type))
        #expect(props.contains(.size))
        #expect(props.contains(.displayList))
        #expect(!props.contains(.environment))
        #expect(_ViewDebug.Properties.all.contains(.layoutComputer))
    }
}
