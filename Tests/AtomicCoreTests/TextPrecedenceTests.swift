import AtomicRender
import Testing
@testable import AtomicCore

private let red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)

@Suite struct TextPrecedenceTests {
    // MARK: The setting closest to the text wins

    @Test func theFirstSettingOfATextWins() {
        #expect(Text("a").foregroundStyle(red).foregroundStyle(blue).resolvedColor == red)
        #expect(Text("a").foregroundColor(red).foregroundStyle(blue).resolvedColor == red)
        #expect(Text("a").font(.title).font(.body).fullFont.size == 22)
        #expect(Text("a").kerning(1).kerning(4).textStyle.kerning == 1)
        #expect(Text("a").underline(false).underline().textStyle.isUnderlined == false)
        #expect(Text("a").underline().underline(false).textStyle.isUnderlined)
        #expect(Text("a").strikethrough().strikethrough(false).textStyle.isStrikethrough)
        #expect(Text("a").fontDesign(.serif).fontDesign(.monospaced).fullFont.design == .serif)
        #expect(Text("a").textScale(.secondary).textScale(.default).textStyle.isSecondaryScale)
        #expect(Text("a").bold().bold(false).isBold && Text("a").italic().italic(false).isItalic)
    }

    @Test func nothingIsASettingTooAndKeepsTheOnesAroundOut() {
        #expect(Text("a").font(nil).font(.title).fullFont.size == Font.defaultSize)
        #expect(Text("a").fontWeight(nil).fontWeight(.black).fullFont.weight == .regular)
        #expect(Text("a").font(.headline).fontWeight(nil).fontWeight(.light).fullFont.weight == Font.resolve(.headline).weight)
        var values = EnvironmentValues()
        values._textWeight = .black
        #expect(Text("a").fontWeight(nil).styled(in: values).fullFont.weight == .regular)
        #expect(Text("a").styled(in: values).fullFont.weight == .black)
    }

    @Test func thePartsOfATextWinOverTheWhole() {
        let runs = (Text("a").fontWeight(.light) + Text("b")).fontWeight(.black).runs
        #expect(runs.map(\.weight) == [300])
        #expect((Text("a").kerning(1) + Text("b")).tracking(4).runs.isEmpty == false)
        // Tracking takes the place of kerning, wherever each comes from.
        #expect((Text("a").kerning(1) + Text("b")).tracking(4).runs.first?.kerning == 4)
        #expect((Text("a").tracking(1) + Text("b")).kerning(4).runs.first?.kerning == 1)
    }

    // MARK: Bold

    #if !os(Windows)
    @Test func boldGoesToTheWeightOfTheFont() {
        // A text style has a weight of its own for it.
        #expect(Text("a").font(.body).bold().fullFont.weight == .semibold)
        #expect(Text("a").font(.caption).bold().fullFont.weight == .medium)
        #expect(Text("a").font(.headline).bold().fullFont.weight == .heavy)
        #expect(Text("a").font(.title).bold().fullFont.weight == .bold)
        // A font of a size only changes from regular, and the other designs up to semibold.
        #expect(Text("a").font(.system(size: 13)).bold().fullFont.weight == .bold)
        #expect(Text("a").font(.system(size: 13, weight: .black)).bold().fullFont.weight == .black)
        #expect(Text("a").font(.system(size: 13, weight: .light)).bold().fullFont.weight == .light)
        #expect(Text("a").font(.system(size: 13, weight: .light, design: .serif)).bold().fullFont.weight == .semibold)
        #expect(Text("a").font(.system(size: 13, weight: .heavy, design: .serif)).bold().fullFont.weight == .heavy)
    }

    @Test func theOrderOfBoldAndWeightCounts() {
        #expect(Text("a").font(.body).fontWeight(.light).bold().fullFont.weight == .light)
        #expect(Text("a").font(.body).bold().fontWeight(.light).fullFont.weight == .semibold)
        #expect(Text("a").font(.system(size: 13)).bold().fontWeight(.regular).fullFont.weight == .bold)
        #expect(Text("a").font(.system(size: 13, design: .serif)).fontWeight(.black).bold().fullFont.weight == .semibold)
        var values = EnvironmentValues()
        (values._textWeight, values.textBold, values._isBoldInside) = (.light, true, true)
        #expect(Text("a").font(.body).styled(in: values).fullFont.weight == .semibold)
        values._isBoldInside = false
        #expect(Text("a").font(.body).styled(in: values).fullFont.weight == .light)
    }

    @Test func boldOfAFontIsNotTakenAwayFromTheText() {
        #expect(Text("a").font(.body.bold()).bold(false).fullFont.weight == .semibold)
        #expect(Text("a").font(.body.weight(.heavy)).bold(false).fullFont.weight == .heavy)
        #expect(Text("a").font(.body).bold(false).bold().fullFont.weight == .regular)
    }
    #endif

    @Test func aNamedFontTakesTheSystemsDesigns() {
        let georgia = Font.custom("Georgia", size: 20)
        #expect(Text("a").font(georgia).fullFont.name == "Georgia")
        #expect(Text("a").font(georgia).fontDesign(nil).fullFont.name == "Georgia")
        let serif = Text("a").font(georgia).fontDesign(.serif).fullFont
        #expect(serif.isSystem && serif.design == .serif && serif.size == 20)
        #expect(Text("a").font(georgia).monospaced().fullFont.name == "Menlo")
        #expect(Text("a").font(georgia.monospaced()).fullFont.name == "Menlo")
        #expect(Text("a").font(georgia).monospaced(false).fullFont.name == "Georgia")
    }

    // MARK: Gradients

    private let gradient = LinearGradient(colors: [red, blue], startPoint: .leading, endPoint: .trailing)

    @Test func thePartsOfATextKeepTheirGradients() throws {
        let whole = Text("ab").foregroundStyle(gradient) + Text("c") + Text("d").foregroundStyle(gradient)
        let style = whole.styled(in: EnvironmentValues()).textStyle
        #expect(style.runs.map(\.location) == [0, 3])
        let first = try #require(style.runs.first?.gradient)
        #expect(style.runs.last?.gradient == first)
        // Where a gradient cannot be drawn there is its first color.
        #expect(style.runs.first?.color == RenderColor(red: 1, green: 0, blue: 0, alpha: 1))
        #expect(first.paint(in: RenderRect(x: 10, y: 0, width: 50, height: 20)) == {
            guard case let .linearGradient(stops, _, _) = first.paint else { return first.paint }
            return .linearGradient(stops: stops, start: RenderPoint(x: 10, y: 10), end: RenderPoint(x: 60, y: 10))
        }())
    }

    @Test func aLevelInsideAPartIsOfThePartsStyle() {
        let whole = (Text("a").foregroundStyle(.secondary) + Text("b")).foregroundStyle(red)
        let color = whole.styled(in: EnvironmentValues()).textStyle.runs.first?.color
        #expect(color?.red == 1 && color?.green == 0 && (color?.alpha ?? 1) < 1)
    }

    @Test func anEllipticalGradientFollowsTheSidesOfTheLetters() {
        let style = AnyShapeStyle(EllipticalGradient(colors: [red, blue], startRadiusFraction: 0, endRadiusFraction: 0.5))
        guard case let .radialGradient(_, center, _, end, tall)? = style.textGradient?.paint(in: RenderRect(x: 0, y: 0, width: 100, height: 20)) else {
            Issue.record("expected a radial gradient")
            return
        }
        #expect(center == RenderPoint(x: 50, y: 10) && end == 50 && tall == 0.2)
    }

    // MARK: Raised text

    @Test func aRaisedTextIsARaisedPart() {
        #expect(Text("abc").baselineOffset(3).textStyle.runs == [RenderTextRun(location: 0, length: 3, baselineOffset: 3)])
        let runs = (Text("a") + Text("b").baselineOffset(5)).baselineOffset(2).textStyle.runs
        #expect(runs.map(\.baselineOffset) == [2, 5])
    }
}
