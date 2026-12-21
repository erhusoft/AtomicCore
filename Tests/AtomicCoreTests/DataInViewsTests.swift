import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
    }

    var items: [DisplayListItem] { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }

    /// The widths of the rectangles drawn.
    var widths: [Double] {
        items.compactMap { if case .fillRect? = $0.content { $0.size.width } else { nil } }
    }
}

/// Makes its content wider in dark mode, or when it is not in the key window.
private struct Widening: EnvironmentalModifier {
    func resolve(in environment: EnvironmentValues) -> some ViewModifier {
        _FrameLayoutModifier(width: environment.colorScheme == .dark || environment.controlActiveState != .key ? 30 : 10)
    }
}

private struct _FrameLayoutModifier: ViewModifier {
    let width: Double

    func body(content: Content) -> some View {
        content.frame(width: width, height: 10)
    }
}

/// A value of container that is not sendable.
private final class Badge {
    let text: String
    init(_ text: String) { self.text = text }
}

private struct BadgeKey: ContainerValueKey {
    static var defaultValue: Badge? { nil }
}

extension ContainerValues {
    fileprivate var badge: Badge? {
        get { self[BadgeKey.self] }
        set { self[BadgeKey.self] = newValue }
    }
}

/// Draws a rectangle as wide as each subview's badge is long.
private struct Badges<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            ForEach(subviews: content) { subview in
                Color(red: 1, green: 0, blue: 0).frame(width: Double(subview.containerValues.badge?.text.count ?? 1), height: 4)
            }
        }
    }
}

private struct ActiveProbe: View {
    @Environment(\.controlActiveState) private var state

    var body: some View {
        Color(red: 1, green: 0, blue: 0).frame(width: state == .key ? 1 : state == .active ? 2 : 3, height: 1)
    }
}

/// The data of a view made from a collection, whatever its modifiers.
private func data<V: DynamicViewContent>(of view: V) -> [V.Data.Element] { Array(view.data) }

@Suite(.serialized) @MainActor
 struct DataInViewsTests {
    @Test func anEnvironmentalModifierResolvesInTheEnvironment() {
        let square = Color(red: 1, green: 0, blue: 0).modifier(Widening())
        #expect(Mounted(square).widths == [10])
        #expect(Mounted(square.colorScheme(.dark)).widths == [30])
        #expect(Mounted(square.environment(\.controlActiveState, .inactive)).widths == [30])
    }

    @Test func theControlActiveStateReachesTheViews() {
        #expect(Mounted(ActiveProbe()).widths == [1])
        #expect(Mounted(ActiveProbe().environment(\.controlActiveState, .active)).widths == [2])
        #expect(Mounted(ActiveProbe().environment(\.controlActiveState, .inactive)).widths == [3])
        #expect(ControlActiveState.allCases == [.key, .active, .inactive])
    }

    @Test func thePreferredSchemeIsAskedOfTheWholePresentation() {
        let first = Mounted(VStack {
            Color(red: 1, green: 0, blue: 0).frame(width: 5, height: 5)
            Color(red: 1, green: 0, blue: 0).frame(width: 5, height: 5).preferredColorScheme(.dark)
        })
        #expect(first.host.readRootPreference(PreferredColorSchemeKey.self) == .dark)
        let none = Mounted(Color(red: 1, green: 0, blue: 0).preferredColorScheme(nil))
        #expect(none.host.readRootPreference(PreferredColorSchemeKey.self) ?? nil == nil)
        let both = Mounted(VStack {
            Color(red: 1, green: 0, blue: 0).preferredColorScheme(nil)
            Color(red: 1, green: 0, blue: 0).preferredColorScheme(.light)
            Color(red: 1, green: 0, blue: 0).preferredColorScheme(.dark)
        })
        #expect(both.host.readRootPreference(PreferredColorSchemeKey.self) == .light)
    }

    @Test func containerValuesNeedNotBeSendable() {
        let view = Badges {
            Color(red: 1, green: 0, blue: 0).containerValue(\.badge, Badge("abc"))
            Color(red: 1, green: 0, blue: 0)
            Color(red: 1, green: 0, blue: 0).containerValue(\.badge, Badge("abcdefg"))
        }
        #expect(Mounted(view).widths == [3, 1, 7])
    }

    @Test func dynamicContentKeepsItsDataUnderModifiers() {
        let rows = ForEach(["a", "b", "c"], id: \.self) { Text($0) }
        #expect(data(of: rows) == ["a", "b", "c"])
        #expect(data(of: rows.padding(2).opacity(0.5)) == ["a", "b", "c"])
        #expect(Mounted(VStack { rows.padding(2) }).items.count >= 3)
    }
}
