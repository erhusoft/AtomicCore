import Testing
import AtomicGraph
#if canImport(Accessibility)
import Accessibility
#endif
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

/// The details of the first item drawn with some.
private func details<V: View>(_ view: V) throws -> _AccessibilityDetails {
    try #require(draw(view).lazy.compactMap(\.accessibilityDetails).first)
}

private func described(_ change: (inout _AccessibilityDetails) -> Void) -> _AccessibilityDetails {
    var details = _AccessibilityDetails()
    change(&details)
    return details
}

#if canImport(Accessibility)
private struct Sales: AXChartDescriptorRepresentable {
    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(title: "Ventas", summary: nil, xAxis: AXNumericDataAxisDescriptor(
            title: "Mes", range: 0...12, gridlinePositions: [], valueDescriptionProvider: { "\($0)" }),
            yAxis: nil, additionalAxes: [], series: [])
    }
}
#endif

@Suite(.serialized) @MainActor
 struct AccessibilityInViewsTests {
    @Test func theDetailsReachEveryItemInside() throws {
        let inner = described {
            $0.value = "3"
            $0.traits = [.isButton]
            $0.headingLevel = .h2
            $0.customContent = [_AccessibilityCustomContent(key: AccessibilityCustomContentKey("Edad"), value: "34")]
        }
        let view = Text("Ana")._accessibilityPresentation(label: nil, hidden: false, details: inner)
        let items = draw(view)
        #expect(items.count == 1)
        #expect(items.first?.accessibilityDetails == inner)
    }

    @Test func outerDetailsWinAndTraitsAndContentGather() throws {
        let inner = described {
            $0.value = "inner"
            $0.hint = "pista"
            $0.traits = [.isButton]
            $0.textContentType = .sourceCode
            $0.customContent = [
                _AccessibilityCustomContent(key: AccessibilityCustomContentKey("Edad"), value: "34"),
                _AccessibilityCustomContent(key: AccessibilityCustomContentKey("Ciudad"), value: "Lima"),
            ]
        }
        let outer = described {
            $0.value = "outer"
            $0.traits = [.isSelected]
            $0.removedTraits = [.isButton]
            $0.headingLevel = .h1
            $0.customContent = [_AccessibilityCustomContent(key: AccessibilityCustomContentKey("Edad"), value: "35",
                                                            isHighImportance: true)]
        }
        let view = Text("Ana")
            ._accessibilityPresentation(label: nil, hidden: false, details: inner)
            ._accessibilityPresentation(label: "Nombre", hidden: false, details: outer)
        let found = try details(view)
        #expect(found.value == "outer")
        #expect(found.hint == "pista")
        #expect(found.traits == [.isButton, .isSelected])
        #expect(found.removedTraits == [.isButton])
        #expect(found.headingLevel == .h1)
        #expect(found.textContentType == .sourceCode)
        #expect(found.customContent.map(\.value) == ["35", "Lima"])
        #expect(found.customContent.first?.isHighImportance == true)
        #expect(draw(view).first?.accessibilityName?.label == "Nombre")
    }

    @Test func theTypesBehaveAsInSwiftUI() {
        var traits: AccessibilityTraits = [.isButton, .isHeader]
        traits.subtract(.isButton)
        #expect(traits == .isHeader)
        #expect(AccessibilityTraits.isToggle.isDisjoint(with: [.isButton, .isLink]))
        #expect(AccessibilityHeadingLevel(rawValue: 3) == .h3)
        #expect(AccessibilityCustomContentKey("Edad") == AccessibilityCustomContentKey(Text("Otra"), id: "Edad"))
        #expect(AccessibilityTextContentType.console != .narrative)
    }

    #if canImport(Accessibility)
    @Test func aChartDescriptorIsMadeWhenAsked() throws {
        let chart = _AccessibilityChart(Sales())
        let view = Color(red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
            ._accessibilityPresentation(label: "Ventas", hidden: false, details: described { $0.chart = chart })
        let found = try details(view)
        #expect(found.chart === chart)
        #expect(found.chart?.makeDescriptor().title == "Ventas")
    }
    #endif
}
