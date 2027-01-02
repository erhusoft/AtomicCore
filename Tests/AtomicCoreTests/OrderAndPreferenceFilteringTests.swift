import Testing
import AtomicGraph
@_spi(Host) import AtomicCore

@Suite("OrderAndPreferenceFilteringTests")
@MainActor
struct OrderAndPreferenceFilteringTests {
    private struct UnreadKey: PreferenceKey {
        static let defaultValue = 0
        static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
    }

    private struct CountKey: PreferenceKey {
        static let defaultValue = 0
        static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
    }

    private final class Log: @unchecked Sendable {
        var events: [String] = []
        func note(_ event: String) { events.append(event) }
    }

    private struct RecordingLayout: Layout {
        let log: Log
        let value: Int

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            log.note("size")
            return CGSize(width: 40 + Double(value), height: 40)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            log.note("place")
            for subview in subviews {
                subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            }
        }
    }

    private struct RecordingShape: Shape {
        let log: Log
        let label: String

        func path(in rect: CGRect) -> Path {
            log.note(label)
            return Path(rect)
        }
    }

    private struct DeferredAppearView: View {
        let log: Log
        @State private var value = 0

        var body: some View {
            RecordingShape(log: log, label: "path \(value)")
                .onAppear { value = 10 }
        }
    }

    @Test func unreadPreferenceTransformIsNotEvaluatedWhenHostRestrictsKeys() throws {
        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        let view = RecordingLayout(log: log, value: 0) {
            RecordingShape(log: log, label: "path")
        }.transformPreference(UnreadKey.self) { value in
            log.note("say")
            value = 1
        }
        host.onInstantiateOutputs = { h in
            h.makeRootView(view) { v, inputs in
                type(of: view)._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["size", "place", "path"])
    }

    @Test func hostPreferencesEvaluateAfterLayoutAndBeforeDeferredShapePathOnRedraw() throws {
        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])

        final class Box { var value = 0 }
        let box = Box()

        struct Root: View {
            let log: Log
            let value: Int
            var body: some View {
                RecordingLayout(log: log, value: value) {
                    RecordingShape(log: log, label: "path")
                }.transformPreference(PreferredColorSchemeKey.self) { _ in
                    log.note("ask")
                    _ = value
                }
            }
        }

        var rootInput: Attribute<Root>?
        host.onInstantiateOutputs = { h in
            h.makeRootView(Root(log: log, value: box.value)) { v, inputs in
                rootInput = v.value
                return Root._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["ask", "size", "place", "path"])

        // On redraw, layout runs first, then host preferences, then deferred shape path.
        log.events.removeAll()
        box.value = 1
        host.asyncTransaction { _ in rootInput?.value = Root(log: log, value: 1) }
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["size", "place", "ask", "path"])
    }

    @Test func siblingPreferenceReadersEvaluateInReverseCreationOrder() {
        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        let view = VStack {
            Color.red
                .transformPreference(CountKey.self) { v in log.note("say 1"); v = 1 }
                .onPreferenceChange(CountKey.self) { _ in log.note("hear 1") }
            Color.red
                .transformPreference(CountKey.self) { v in log.note("say 2"); v = 2 }
                .onPreferenceChange(CountKey.self) { _ in log.note("hear 2") }
        }
        host.onInstantiateOutputs = { h in
            h.makeRootView(view) { v, inputs in
                type(of: view)._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(log.events == ["say 2", "say 1", "hear 2", "hear 1"])
    }

    @Test func customShapePathIsDeferredUntilDisplayListConversion() throws {
        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        let view = DeferredAppearView(log: log)
        host.onInstantiateOutputs = { h in
            h.makeRootView(view) { v, inputs in
                DeferredAppearView._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        if host.processLifecycle() {
            host.render(at: Time(seconds: 0)) { _ in }
        }
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["path 10"])
    }

    @Test func lifecycleModifierDoesNotInvalidateUnchangedLayoutOrDrawingOnHostPreferenceUpdate() throws {
        struct Root: View {
            let log: Log
            let value: Int
            var body: some View {
                RecordingLayout(log: log, value: 0) {
                    RecordingShape(log: log, label: "path")
                }
                .transformPreference(PreferredColorSchemeKey.self) { _ in
                    log.note("ask \(value)")
                }
                .onAppear { _ = value }
            }
        }

        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        var rootInput: Attribute<Root>?
        host.onInstantiateOutputs = { h in
            h.makeRootView(Root(log: log, value: 0)) { v, inputs in
                rootInput = v.value
                return Root._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["ask 0", "size", "place", "path"])

        // Updating only the host preference and onAppear closure must not re-run layout or shape drawing.
        log.events.removeAll()
        host.asyncTransaction { _ in rootInput?.value = Root(log: log, value: 1) }
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["ask 1"])
    }

    @Test func customDeferredShapeUpdatesEvenWhenLifecycleMarkerIsReused() throws {
        struct Root: View {
            let log: Log
            let value: Int
            var body: some View {
                RecordingShape(log: log, label: "path \(value)")
                    .onAppear { _ = value }
            }
        }

        let log = Log()
        let host = GraphHost()
        var rootInput: Attribute<Root>?
        host.onInstantiateOutputs = { h in
            h.makeRootView(Root(log: log, value: 0)) { v, inputs in
                rootInput = v.value
                return Root._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["path 0"])

        log.events.removeAll()
        host.asyncTransaction { _ in rootInput?.value = Root(log: log, value: 1) }
        host.render(at: Time(seconds: 0)) { _ in }
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["path 1"])
    }

    @Test func viewPreferenceActionInterleavesWithLayoutOnInitialAndRedraw() throws {
        struct Root: View {
            let log: Log
            let value: Int
            var body: some View {
                RecordingLayout(log: log, value: value) {
                    RecordingShape(log: log, label: "path")
                }
                .transformPreference(CountKey.self) {
                    log.note("say")
                    $0 = value
                }
                .onPreferenceChange(CountKey.self) { _ in
                    log.note("hear")
                }
            }
        }

        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        var rootInput: Attribute<Root>?
        host.onInstantiateOutputs = { h in
            h.makeRootView(Root(log: log, value: 0)) { v, inputs in
                rootInput = v.value
                return Root._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["size", "place", "say", "hear", "path"])

        log.events.removeAll()
        host.asyncTransaction { _ in rootInput?.value = Root(log: log, value: 1) }
        host.render(at: Time(seconds: 0)) { _ in }
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["say", "size", "place", "hear", "path"])
    }

    @Test func overlayFromPreferenceIsMadeBetweenMeasuringAndPlacingOnRedraw() throws {
        struct Root: View {
            let log: Log
            let value: Int
            var body: some View {
                RecordingLayout(log: log, value: value) {
                    RecordingShape(log: log, label: "path")
                }
                .transformPreference(CountKey.self) {
                    log.note("say")
                    $0 = value
                }
                .overlayPreferenceValue(CountKey.self) { _ in
                    log.note("over")
                    return RecordingShape(log: log, label: "path over")
                }
            }
        }

        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        var rootInput: Attribute<Root>?
        host.onInstantiateOutputs = { h in
            h.makeRootView(Root(log: log, value: 0)) { v, inputs in
                rootInput = v.value
                return Root._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["size", "place", "say", "over", "path", "path over"])

        for value in [1, 2] {
            log.events.removeAll()
            host.asyncTransaction { _ in rootInput?.value = Root(log: log, value: value) }
            host.render(at: Time(seconds: 0)) { _ in }
            if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
                _ = try list.renderDisplayList()
            }
            #expect(log.events == ["size", "say", "over", "place", "path", "path over"])
        }
    }

    @Test func hostAndViewPreferencesEvaluateIndependentlyRegardlessOfNesting() throws {
        struct Root: View {
            let log: Log
            let value: Int
            var body: some View {
                RecordingLayout(log: log, value: value) {
                    RecordingShape(log: log, label: "path")
                }
                .transformPreference(PreferredColorSchemeKey.self) { _ in
                    log.note("ask")
                    _ = value
                }
                .transformPreference(CountKey.self) {
                    log.note("say")
                    $0 = value
                }
                .onPreferenceChange(CountKey.self) { _ in
                    log.note("hear")
                }
            }
        }

        let log = Log()
        let host = GraphHost()
        host.registerHostPreferences([ObjectIdentifier(PreferredColorSchemeKey.self)])
        var rootInput: Attribute<Root>?
        host.onInstantiateOutputs = { h in
            h.makeRootView(Root(log: log, value: 0)) { v, inputs in
                rootInput = v.value
                return Root._makeView(view: v, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["ask", "size", "place", "say", "hear", "path"])

        log.events.removeAll()
        host.asyncTransaction { _ in rootInput?.value = Root(log: log, value: 1) }
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.readRootPreference(PreferredColorSchemeKey.self)
        if let list = host.readRootOutput(for: DisplayListOutputKey.self) {
            _ = try list.renderDisplayList()
        }
        #expect(log.events == ["say", "size", "place", "hear", "ask", "path"])
    }
}
