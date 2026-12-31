import Testing
import Foundation
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> [DisplayListItem] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
}

/// The text item drawn for `view`, with its string and whether it is bold.
private func textItem<V: View>(_ view: V) -> (item: DisplayListItem, string: String, isBold: Bool)? {
    for item in draw(view) {
        if case let .text(string, _, _, isBold, _, _, _, _, _)? = item.content {
            // Narrow and no-break spaces, as some locales put before the hour's period, read as spaces.
            let plain = string.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
            return (item, plain, isBold)
        }
    }
    return nil
}

private func run(_ location: Int, _ length: Int, _ change: (inout RenderTextRun) -> Void) -> RenderTextRun {
    var run = RenderTextRun(location: location, length: length)
    change(&run)
    return run
}

private let red = RenderColor(red: 1, green: 0, blue: 0, alpha: 1)
private let english = Locale(identifier: "en_US")
private let utc = TimeZone(identifier: "UTC")!

private struct Metric: View {
    @ScaledMetric var side = 10.0

    var body: some View {
        Color(red: 1, green: 0, blue: 0).frame(width: side, height: side)
    }
}

private struct LanguageProbe: View {
    @Environment(\.typesettingLanguage) private var language
    @Environment(\.sizeCategory) private var category

    var body: some View {
        let width = (language.languageCode == "ja" ? 10.0 : 20.0) + (category == .accessibilityMedium ? 1 : 0)
        return Color(red: 1, green: 0, blue: 0).frame(width: width, height: 10)
    }
}

@Suite(.serialized) @MainActor
 struct TextInViewsTests {
    @Test func concatenatedTextsKeepTheirOwnStyles() throws {
        let text = Text("a").bold() + Text("bc").foregroundColor(Color(red: 1, green: 0, blue: 0)).underline()
            + Text("d").font(.system(size: 30)).baselineOffset(4)
        let found = try #require(textItem(text))
        #expect(found.string == "abcd")
        #expect(!found.isBold)
        #expect(found.item.textStyle.runs == [
            run(0, 1) { $0.weight = 700 },
            run(1, 2) { $0.color = red; $0.isUnderlined = true },
            run(3, 1) {
                $0.fontName = Font.resolve(.system(size: 30)).name
                $0.fontSize = 30
                $0.weight = 400
                $0.design = .default
                $0.baselineOffset = 4
            },
        ])
        // The renderer gets them, and measures the text with them.
        let commands = try DisplayList(items: [found.item]).renderDisplayList().commands
        let drawn = commands.compactMap { if case let .text(text, _) = $0 { text } else { nil } }
        #expect(drawn.first?.runs.count == 3)
        #if os(macOS)
        let plain = NativeMacRenderer.size(of: Text("abcd").renderText, width: nil)
        #expect(NativeMacRenderer.size(of: text.renderText, width: nil).width > plain.width)
        #endif
    }

    @Test func attributedStringsDrawTheirAttributes() throws {
        var string = AttributedString("Hola mundo")
        let world = try #require(string.range(of: "mundo"))
        string[world].foregroundColor = Color(red: 1, green: 0, blue: 0)
        string[world].backgroundColor = Color(red: 0, green: 0, blue: 1)
        string[world].strikethroughStyle = .single
        let hola = try #require(string.range(of: "Hola"))
        string[hola].font = .system(size: 20, weight: .bold)
        string[hola].kern = 2
        let found = try #require(textItem(Text(string)))
        #expect(found.string == "Hola mundo")
        #expect(found.item.textStyle.runs == [
            run(0, 4) { $0.fontName = Font.resolve(.system(size: 20)).name; $0.fontSize = 20; $0.design = .default; $0.weight = 700; $0.kerning = 2 },
            run(5, 5) {
                $0.color = red
                $0.background = RenderColor(red: 0, green: 0, blue: 1, alpha: 1)
                $0.isStrikethrough = true
            },
        ])
        #expect(string.runs.count == 3)
    }

    @Test func markdownInAStringIsDrawn() throws {
        // Foundation reads markdown only on Apple's systems; elsewhere the key is shown as it is, for now.
        #if canImport(Darwin)
        let found = try #require(textItem(Text("Hola **mundo** y *todos*")))
        #expect(found.string == "Hola mundo y todos")
        #expect(found.item.textStyle.runs == [
            run(5, 5) { $0.weight = 700 },
            run(13, 5) { $0.isItalic = true },
        ])
        #endif
        #expect(try #require(textItem(Text("sin marcas"))).item.textStyle.runs.isEmpty)
        #expect(try #require(textItem(Text(verbatim: "**literal**"))).string == "**literal**")
    }

    @Test func datesAreFormattedWhereTheyAreDrawn() throws {
        func shown(_ text: Text) -> String? {
            textItem(text.environment(\.locale, english).environment(\.timeZone, utc))?.string
        }
        let epoch = Date(timeIntervalSince1970: 0)
        #expect(shown(Text(epoch, style: .time)) == "12:00 AM")
        #expect(shown(Text(epoch, style: .date)) == "January 1, 1970")
        let now = Date()
        #expect(shown(Text(now.addingTimeInterval(2 * 3600 + 15 * 60 + 30), style: .relative)) == "2 hr, 15 min")
        #expect(shown(Text(now.addingTimeInterval(-3 * 3600 - 10), style: .offset)) == "+3 hours")
        #expect(shown(Text(now.addingTimeInterval(3 * 3600 + 10), style: .offset)) == "\u{2212}3 hours")
        #expect(shown(Text(now.addingTimeInterval(125.5), style: .timer)) == "2:05")
        #expect(shown(Text(now.addingTimeInterval(2 * 3600 + 5.5), style: .timer)) == "2:00:05")

        let reference = Date(timeIntervalSince1970: 1_000_000)
        #expect(shown(Text(reference.addingTimeInterval(120), format: .offset(to: reference).locale(english)))
            == "2 minutes")
        #expect(shown(Text(reference, format: .reference(to: reference.addingTimeInterval(7200)).locale(english)))
            == "in 2 hours")
    }

    @Test func boldLegibilityAndAlignmentReachTheText() throws {
        #expect(try #require(textItem(Text("x"))).isBold == false)
        #expect(try #require(textItem(Text("x").environment(\.legibilityWeight, .bold))).isBold)
        #expect(try #require(textItem(Text("x").bold(false).environment(\.legibilityWeight, .bold))).isBold == false)
        let centered = try #require(textItem(Text("x").multilineTextAlignment(.center)))
        #expect(centered.item.textStyle.alignment == .center)
        let commands = try DisplayList(items: [centered.item]).renderDisplayList().commands
        #expect(commands.contains { if case let .text(text, _) = $0 { text.alignment == .center } else { false } })
        #expect(try #require(textItem(Text("x").multilineTextAlignment(.trailing))).item.textStyle.alignment
            == .trailing)
    }

    @Test func sizesAndLanguagesOfTheEnvironmentReachTheViews() {
        func width<V: View>(_ view: V) -> CGFloat? {
            draw(view).first { if case .fillRect? = $0.content { true } else { false } }?.size.width
        }
        #expect(width(Metric()) == 10)
        #expect(width(Metric().dynamicTypeSize(.xxxLarge)) == 13.5)
        #expect(width(Metric().environment(\.sizeCategory, .extraSmall)) == 8)
        #expect(width(LanguageProbe()) == 20)
        #expect(width(LanguageProbe().typesettingLanguage(Locale.Language(identifier: "ja"))) == 10)
        #expect(width(LanguageProbe().typesettingLanguage(.explicit(Locale.Language(identifier: "ja")), isEnabled: false))
            == 20)
        #expect(width(LanguageProbe().dynamicTypeSize(.accessibility1)) == 21)
        #expect(DynamicTypeSize(ContentSizeCategory.accessibilityExtraExtraExtraLarge) == .accessibility5)
        #expect(ContentSizeCategory(DynamicTypeSize.xSmall) == .extraSmall)
    }

    @Test func selectableTextDrawsWhatSelectionNeeds() {
        let plain = draw(Text("hola").textSelection(.disabled)).count
        let selectable = draw(Text("hola").textSelection(.enabled)).count
        #expect(selectable > plain)
        #expect(draw(VStack { Text("hola") }.textSelection(.enabled)).count == selectable)
    }
}
