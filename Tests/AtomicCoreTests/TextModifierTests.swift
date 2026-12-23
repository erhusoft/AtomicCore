import Testing
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> DisplayList {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value ?? DisplayList(items: []) }
}

/// The first text drawn: its string, style and size.
private func text<V: View>(_ view: V) -> (string: String, style: _TextStyle, size: LayoutSize)? {
    for item in draw(view).items {
        if case let .text(string, _, _, _, _, _, _, _, _)? = item.content { return (string, item.textStyle, item.size) }
    }
    return nil
}

@Suite(.serialized) @MainActor
 struct TextModifierTests {
    @Test func aPlainTextHasThePlainStyle() throws {
        #expect(try #require(text(Text("hola"))).style == .plain)
    }

    @Test func textMethodsSetWeightDesignLinesAndSpacing() throws {
        let t = try #require(text(Text("hola").fontWeight(.semibold).fontDesign(.monospaced)
            .underline().strikethrough().kerning(2).tracking(1).monospacedDigit()))
        #expect(t.style.weight == 600)
        #expect(t.style.design == .monospaced)
        #expect(t.style.isUnderlined && t.style.isStrikethrough && t.style.monospacedDigit)
        // Tracking takes the place of kerning.
        #expect(t.style.kerning == 0 && t.style.tracking == 1)
        #expect(try #require(text(Text("hola").kerning(2))).style.kerning == 2)
    }

    @Test func viewModifiersReachTheTextsInside() throws {
        let t = try #require(text(VStack { Text("hola") }
            .fontWeight(.bold).fontDesign(.serif).underline().kerning(1.5)
            .lineLimit(2).lineSpacing(4).multilineTextAlignment(.center).truncationMode(.middle)
            .textCase(.uppercase)))
        #expect(t.string == "HOLA")
        #expect(t.style.weight == 700 && t.style.design == .serif && t.style.isUnderlined && t.style.kerning == 1.5)
        #expect(t.style.lineLimit == 2 && t.style.lineSpacing == 4)
        #expect(t.style.alignment == .center && t.style.truncation == .middle)
    }

    @Test func theTextsOwnSettingsWinOverItsSurroundings() throws {
        let t = try #require(text(VStack { Text("Hola").fontWeight(.light).textCase(nil) }
            .fontWeight(.bold).textCase(.lowercase)))
        #expect(t.style.weight == 300)
        #expect(t.string == "Hola")
        #expect(try #require(text(Text("hola").bold())).style.weight == 700)
        // On the Mac a headline is bold; elsewhere semibold.
        #expect(try #require(text(Text("hola").font(.headline))).style.weight == (bodyTextSize == 13 ? 700 : 600))
    }

    @Test func boldAppliesToDescendantsAndCanBeClearedOnText() throws {
        let items = draw(VStack {
            Text("emphasized")
            Text("regular").bold(false)
        }.bold()).items
        let styles = items.compactMap { item -> Bool? in
            guard case let .text(_, _, _, bold, _, _, _, _, _)? = item.content else { return nil }
            return bold
        }
        #expect(styles == [true, false])
        #expect(items.first?.textStyle.weight == 700)
    }

    @Test func italicAppliesToDescendantsAndCanBeClearedOnText() {
        let styles = draw(HStack {
            Text("italic")
            Text("upright").italic(false)
        }.italic()).items.compactMap { item -> Bool? in
            guard case let .text(_, _, _, _, italic, _, _, _, _)? = item.content else { return nil }
            return italic
        }
        #expect(styles == [true, false])
    }

    @Test func redactedContentKeepsItsLayoutAndUnredactedRestoresTheText() {
        let normal = draw(HStack { Text("Summary"); Image(systemName: "star"); Text("Visible") }).items
        let redacted = draw(HStack {
            Text("Summary").redacted(reason: [])
            Image(systemName: "star")
            Text("Visible").unredacted()
        }.redacted(reason: .placeholder)).items
        #expect(redacted.map(\.frame) == normal.map(\.frame))
        #expect(redacted.map(\.size) == normal.map(\.size))
        #expect(redacted.prefix(2).allSatisfy { if case .roundedRect? = $0.content { true } else { false } })
        #expect(redacted.last?.content == normal.last?.content)
    }

    @Test func aLineLimitCapsTheHeightAndSpacingAddsBetweenLines() throws {
        let long = "una frase que ocupa varias lineas seguro"
        let free = try #require(text(Text(long).frame(width: 40)))
        let capped = try #require(text(Text(long).lineLimit(1).frame(width: 40)))
        let spaced = try #require(text(Text(long).lineSpacing(10).frame(width: 40)))
        #expect(free.size.height > bodyLineHeight)
        #expect(capped.size.height == CGFloat(wholePixels(bodyLineHeight)))
        #expect(spaced.size.height > free.size.height)
    }

    @Test func scaleFactorAndTighteningReachTheTextAndItsRendering() throws {
        let plain = try #require(text(Text("hola")))
        #expect(plain.style.minimumScaleFactor == 1 && !plain.style.allowsTightening)
        let fitted = try #require(text(VStack { Text("hola") }.minimumScaleFactor(0.5).allowsTightening(true)))
        #expect(fitted.style.minimumScaleFactor == 0.5 && fitted.style.allowsTightening)
        let rendered = renderText("hola", "", 13, false, false, .black, fitted.style)
        #expect(rendered.minimumScaleFactor == 0.5 && rendered.allowsTightening)
    }

    @Test func kerningAndTrackingWidenTheText() throws {
        let plain = try #require(text(Text("hola").fixedSize()))
        let kerned = try #require(text(Text("hola").kerning(2).fixedSize()))
        #expect(kerned.size.width == plain.size.width + 8)
    }

    @Test func theStyleReachesTheRenderer() throws {
        let list = try draw(Text("hola").fontWeight(.semibold).underline().kerning(2).lineLimit(1)
            .multilineTextAlignment(.center)).renderDisplayList()
        guard case let .text(text, _)? = list.commands.first(where: { if case .text = $0 { true } else { false } })
        else { Issue.record("no text"); return }
        #expect(text.weight == 600 && text.isUnderlined && text.kerning == 2 && text.lineLimit == 1)
        #expect(text.alignment == .center)
    }
}
