import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var change: (() -> Void)?
}

private struct Changing<Content: View>: View {
    @State var changed = false
    let probe: Probe
    let content: (Bool) -> Content

    var body: some View {
        probe.change = { changed = true }
        return content(changed)
    }
}

private struct Run: Equatable {
    var size: Double
    var bold: Bool
    var red: Double
    var frame: LayoutSize
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
    }

    var runs: [Run] {
        host.render(at: Time(seconds: frame)) { _ in }
        frame += 0.1
        return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            guard case let .text(_, _, size, bold, _, red, _, _, _) = $0.content else { return nil }
            return Run(size: size, bold: bold, red: red, frame: $0.size)
        }
    }
}

private let red = Color(red: 1, green: 0, blue: 0)
private let half = Color(red: 0.5, green: 0, blue: 0)

@Suite(.serialized) @MainActor
 struct TextStyleTests {
    @Test func aTextKeepsTheDefaultStyle() {
        #expect(Mounted(Text("ab")).runs == [Run(size: bodyTextSize, bold: false, red: 0, frame: LayoutSize(width: wholePixels(2 * bodyCharacterWidth), height: wholePixels(bodyLineHeight)))])
    }

    @Test func theFontOfATextSizesIt() {
        #expect(Mounted(Text("ab").font(.system(size: 32))).runs
                == [Run(size: 32, bold: false, red: 0, frame: LayoutSize(width: 32, height: 40))])
    }

    @Test func aHeavyFontIsBold() {
        #expect(Mounted(Text("ab").font(.headline)).runs.first?.bold == true)
        #expect(Mounted(Text("ab").font(.system(size: 10, weight: .bold))).runs.first?.bold == true)
    }

    @Test func theColorOfATextIsDrawn() {
        #expect(Mounted(Text("ab").foregroundColor(red)).runs.first?.red == 1)
    }

    @Test func containersPassFontAndColorDown() {
        let view = Mounted(VStack {
            Text("ab")
            Text("cd").foregroundColor(half)
            Text("ef").font(.system(size: 8))
        }.font(.system(size: 24)).foregroundColor(red))
        #expect(view.runs.map(\.size) == [24, 24, 8])
        #expect(view.runs.map(\.red) == [1, 0.5, 1])
    }

    @Test func aForegroundStyleColorsText() {
        #expect(Mounted(HStack { Text("ab") }.foregroundStyle(red)).runs.first?.red == 1)
    }

    @Test func theStyleFollowsState() {
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { changed in
            VStack { Text("ab") }
                .font(.system(size: changed ? 40 : 20))
                .foregroundColor(changed ? red : half)
        })
        #expect(view.runs.first == Run(size: 20, bold: false, red: 0.5, frame: LayoutSize(width: 20, height: 25)))
        probe.change?()
        #expect(view.runs.first == Run(size: 40, bold: false, red: 1, frame: LayoutSize(width: 40, height: 50)))
    }
}
