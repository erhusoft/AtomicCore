import Testing
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

/// What a canvas draws is one piece for all that is around it.
@Suite struct DrawnPictureTests {
    private func items<V: View>(_ view: V) -> [DisplayListItem] {
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    }

    private func commands(_ items: [DisplayListItem]) throws -> [RenderCommand] {
        try DisplayList(items: items).renderDisplayList(pixelScale: 2).commands
    }

    private func squares(_ count: Int) -> some View {
        Canvas { context, _ in
            for index in 0..<count {
                context.fill(Path(LayoutRect(x: Double(index) * 10, y: 0, width: 10, height: 10)), with: .color(.red))
            }
        }.frame(width: 100, height: 20)
    }

    /// A picture of one rectangle, `width` wide.
    private func picture(_ width: Double) -> DrawnPicture {
        DrawnPicture(items: [DisplayListItem(frame: .zero, size: LayoutSize(width: width, height: 5), version: DisplayVersion(value: 1),
                                             identity: 0, payload: 0,
                                             content: .fillRect(colorRed: 1, colorGreen: 0, colorBlue: 0, colorAlpha: 1))])
    }

    private func item(_ picture: DrawnPicture, x: Double = 0) -> DisplayListItem {
        DisplayListItem(frame: LayoutPoint(x: x, y: 0), size: LayoutSize(width: 50, height: 20), version: DisplayVersion(value: 1),
                        identity: 1, payload: 6, content: .picture(picture))
    }

    @Test(arguments: [0, 1, 1000]) func aCanvasIsOneItemWhateverItDraws(count: Int) throws {
        let items = items(squares(count))
        #expect(items.count == 1)
        guard case .picture(let picture)? = items.first?.content else {
            Issue.record("No picture")
            return
        }
        #expect(picture.items.count == count)
        #expect(try commands(items).filter { if case .fill = $0 { true } else { false } }.count == count)
    }

    @Test func aPictureIsDrawnFromItsCorner() throws {
        let made = picture(10)
        for x in [0.0, 30, 30, 7] {
            let paths = try commands([item(made, x: x)]).compactMap { if case .fill(let path, _, _) = $0 { path } else { nil } }
            #expect(paths == [.rect(RenderRect(x: x, y: 0, width: 10, height: 5))])
        }
    }

    @Test func theEffectsAroundACanvasApplyToTheWhole() throws {
        let faded = try commands(items(squares(3).opacity(0.5)))
        #expect(faded.contains { if case .beginLayer(0.5, _, _) = $0 { true } else { false } })
        #expect(faded.filter { $0 == .endLayer }.count == 1)
        let blended = try commands(items(squares(3).blendMode(.multiply)))
        #expect(blended.filter { $0 == .endLayer }.count == 1)
        // Nothing around it, nothing apart.
        #expect(try !commands(items(squares(3))).contains(.endLayer))
    }

    @Test func aShadowIsOfTheWholePicture() throws {
        let commands = try commands(items(squares(4).shadow(radius: 3)))
        #expect(commands.filter { if case .beginLayer(_, .some, _) = $0 { true } else { false } }.count == 1)
        #expect(commands.filter { if case .fill = $0 { true } else { false } }.count == 4)
    }

    @Test func aPictureOutOfSightIsNotDrawn() throws {
        func drawn(_ width: Double) throws -> Bool {
            var begin = item(picture(1)), end = begin
            begin.content = .beginClip(cornerRadius: 0, isEllipse: false)
            end.content = .endEffect
            return try commands([begin, item(picture(width), x: -500), end]).contains { if case .fill = $0 { true } else { false } }
        }
        #expect(try !drawn(100))
        // A canvas may draw outside of its frame.
        #expect(try drawn(520))
    }

    @Test func whatACanvasDrawsChangesAtOnce() {
        let animation = Animation.linear(duration: 1), before = picture(10), after = picture(40)
        var animator = DisplayListAnimator()
        _ = animator.items(for: [item(before)], animation: nil, at: 0)
        let changed = animator.items(for: [item(after)], animation: animation, at: 0)
        #expect(changed.map(\.content) == [.picture(after)])
        #expect(!animator.isAnimating)
        // Where the canvas is still goes there little by little.
        _ = animator.items(for: [item(after, x: 100)], animation: animation, at: 1)
        let halfway = animator.items(for: [item(before, x: 100)], animation: nil, at: 1.5)
        #expect(halfway.map(\.content) == [.picture(before)])
        #expect(halfway.map(\.frame.x) == [50])
    }

    @Test func aCanvasIsDrawnAgainInEachSizeOnItsWay() {
        func item(_ width: Double) -> DisplayListItem {
            items(Canvas { context, size in
                context.fill(Path(LayoutRect(x: size.width - 10, y: 0, width: 10, height: 10)), with: .color(.red))
            }.frame(width: width, height: 10))[0]
        }
        var last = item(120)
        last.identity = 1
        var first = item(20)
        first.identity = 1
        var animator = DisplayListAnimator()
        _ = animator.items(for: [first], animation: nil, at: 0)
        _ = animator.items(for: [last], animation: .linear(duration: 1), at: 0)
        for (time, end) in [(0.5, 60.0), (1, 110)] {
            guard case .picture(let picture)? = animator.items(for: [last], animation: nil, at: time)[0].content else { continue }
            #expect(picture.items.map { Double($0.frame.x) } == [end])
        }
    }

    @Test func theTextsOfACanvasAreNotReadByThemselves() {
        let canvas = Canvas { context, _ in context.draw(Text("drawn"), at: LayoutPoint(x: 20, y: 10)) }.frame(width: 60, height: 20)
        let nodes = _AccessibilityTree(items(VStack { canvas; Text("read") }), symbolLabel: { $0 }).nodes
        #expect(nodes.map(\.label) == ["read"])
    }
}
