import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// The x of each text, drawn in a viewport of 300 by 200.
private func textX<V: View>(_ view: V) -> [String: Double] {
    let host = GraphHost(sharedGraph: Graph())
    host.setViewportSize(LayoutSize(width: 300, height: 200))
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    var found: [String: Double] = [:]
    for item in items {
        if case let .text(string, _, _, _, _, _, _, _, _) = item.content { found[string] = item.frame.x }
    }
    return found
}

private func row() -> some View {
    HStack { Text("a"); Spacer(); Text("b") }
}

@Suite(.serialized) @MainActor
 struct SpacerInFrameTests {
    /// A spacer in what a geometry change reads goes up and down, as in SwiftUI of macOS 15.8.3: in a row it takes no
    /// width, and the views at its sides keep their gap to it [O: AtomicUI/Probes, `stacks`].
    @Test func aSpacerUnderAGeometryChangeGoesUpAndDownInARow() {
        let plain = textX(HStack { Text("a"); Text("b") })
        let read = textX(HStack {
            Text("a")
            Spacer(minLength: 0).onGeometryChange(for: Int.self, of: { _ in 0 }) { _ in }
            Text("b")
        })
        let gap = (plain["b"] ?? 0) - (plain["a"] ?? 0)
        #expect((read["b"] ?? 0) - (read["a"] ?? 0) == gap + 8)
    }

    @Test func aSpacerFillsTheRowAtTheRoot() {
        #expect((textX(row())["b"] ?? 0) > 280)
    }

    @Test func aSpacerFillsAFrameOfInfiniteWidth() {
        #expect((textX(row().frame(maxWidth: .infinity))["b"] ?? 0) > 280)
    }

    @Test func aSpacerFillsAPaddedFrameInsideALeadingStack() {
        let view = VStack(alignment: .leading) {
            row().padding(6).frame(maxWidth: .infinity, alignment: .leading)
        }
        #expect((textX(view)["b"] ?? 0) > 270)
    }

    @Test func aSpacerFillsAFrameInsideAStackInsideAFrame() {
        let view = VStack(alignment: .leading, spacing: 2) {
            row().padding(6).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        #expect((textX(view)["b"] ?? 0) > 260)
    }

    @Test func aSpacerFillsAFrameInsideAVerticalScroll() {
        let view = VStack {
            VStack(alignment: .leading) { row().frame(maxWidth: .infinity) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        ._scrollable(.vertical, showsIndicators: true, offset: LayoutPoint(x: 0, y: 0)) { _ in }
        #expect((textX(view)["b"] ?? 0) > 280, "\(textX(view))")
    }

    @Test func aSpacerFillsAFrameOfAnErasedView() {
        let view = VStack(alignment: .leading) { AnyView(row()).frame(maxWidth: .infinity) }
        #expect((textX(view)["b"] ?? 0) > 280, "\(textX(view))")
    }

    @Test func aSpacerFillsAFrameWithABackground() {
        let view = VStack(alignment: .leading) {
            row().padding(6).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color(red: 0, green: 0, blue: 0).opacity(0)))
                .background(AnyView(EmptyView()))
                .onTapGesture {}
        }
        #expect((textX(view)["b"] ?? 0) > 270, "\(textX(view))")
    }

    @Test func aSpacerInsideAnIfFillsTheRow() {
        let shown: Bool = true
        let optional: String? = "b"
        let withIf = HStack { Text("a"); if shown { Spacer(); Text("b") } }
        let withIfLet = HStack { Text("a"); if let optional { Spacer(); Text(optional) } }
        let withElse = HStack { Text("a"); if shown { Spacer(); Text("b") } else { Text("c") } }
        #expect((textX(withIf)["b"] ?? 0) > 280, "\(textX(withIf))")
        #expect((textX(withIfLet)["b"] ?? 0) > 280, "\(textX(withIfLet))")
        #expect((textX(withElse)["b"] ?? 0) > 280, "\(textX(withElse))")
    }

    @Test func aSpacerWithoutMinimumLengthFillsTheRow() {
        let view = HStack(spacing: 6) { Text("a"); Spacer(minLength: 0); Text("b") }
        #expect((textX(view)["b"] ?? 0) > 280, "\(textX(view))")
    }

    @Test func aSpacerWithoutMinimumLengthInAColumnFillsIt() {
        let view = VStack(spacing: 0) { Text("a"); Spacer(minLength: 0); Text("b") }.frame(height: 200)
        let items = render(view)
        #expect((items["b"] ?? 0) > 170, "\(items)")
    }
}

/// The y of each text, drawn in a viewport of 300 by 200.
private func render<V: View>(_ view: V) -> [String: Double] {
    let host = GraphHost(sharedGraph: Graph())
    host.setViewportSize(LayoutSize(width: 300, height: 200))
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    var found: [String: Double] = [:]
    for item in items {
        if case let .text(string, _, _, _, _, _, _, _, _) = item.content { found[string] = item.frame.y }
    }
    return found
}
