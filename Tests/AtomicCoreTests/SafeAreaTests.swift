import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct Fill: Equatable, CustomStringConvertible {
    var color: String
    var x, y, width, height: Double

    var description: String { "\(color)(\(x), \(y), \(width), \(height))" }
}

/// The colored rectangles `view` draws, in drawing order.
private func fills<V: View>(_ view: V) -> [Fill] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 1)) { _ in }
    return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap { item in
        guard case let .fillRect(red, green, blue, _)? = item.content else { return nil }
        let color = red == 1 ? "red" : green == 1 ? "green" : blue == 1 ? "blue" : "other"
        return Fill(color: color, x: item.frame.x, y: item.frame.y, width: item.size.width, height: item.size.height)
    }
}

private let red = Color(red: 1, green: 0, blue: 0)
private let green = Color(red: 0, green: 1, blue: 0)
private let blue = Color(red: 0, green: 0, blue: 1)

@Suite @MainActor
 struct SafeAreaPaddingTests {
    @Test func theContentStaysInsideThePadding() {
        #expect(fills(red.safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 10, y: 10, width: 80, height: 80)])
    }

    @Test func onlyTheEdgesGivenArePadded() {
        #expect(fills(red.safeAreaPadding(.horizontal, 10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 10, y: 0, width: 80, height: 100)])
        #expect(fills(red.safeAreaPadding(EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4))
            .frame(width: 100, height: 100))
            == [Fill(color: "red", x: 2, y: 1, width: 94, height: 96)])
    }

    @Test func itAddsToTheSizeLikePadding() {
        let view = HStack(spacing: 0) {
            red.frame(width: 10, height: 10).safeAreaPadding(5)
            green.frame(width: 10, height: 10)
        }
        #expect(fills(view).last == Fill(color: "green", x: 20, y: 5, width: 10, height: 10))
    }
}

@Suite @MainActor
 struct IgnoresSafeAreaTests {
    @Test func aViewCanReachUnderThePadding() {
        #expect(fills(red.ignoresSafeArea().safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 0, y: 0, width: 100, height: 100)])
        #expect(fills(red.edgesIgnoringSafeArea(.all).safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 0, y: 0, width: 100, height: 100)])
    }

    @Test func onlyTheEdgesGivenAreIgnored() {
        #expect(fills(red.ignoresSafeArea(edges: .top).safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 10, y: 0, width: 80, height: 90)])
    }

    @Test func ignoringOnlyTheKeyboardChangesNothingHere() {
        #expect(fills(red.ignoresSafeArea(.keyboard).safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 10, y: 10, width: 80, height: 80)])
    }

    @Test func onlyViewsAtTheEdgeOfTheSafeAreaReachOut() {
        let view = VStack(spacing: 0) {
            red.ignoresSafeArea(edges: .top).frame(height: 20)
            Spacer()
            green.ignoresSafeArea().frame(height: 20)
        }
        #expect(fills(view.safeAreaPadding(10).frame(width: 100, height: 100)) == [
            Fill(color: "red", x: 10, y: 0, width: 80, height: 30),
            Fill(color: "green", x: 0, y: 70, width: 100, height: 30),
        ])
    }

    @Test func nestedSafeAreasAddUp() {
        #expect(fills(red.ignoresSafeArea().safeAreaPadding(5).safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 0, y: 0, width: 100, height: 100)])
    }

    @Test func plainPaddingIsNotSafeArea() {
        #expect(fills(red.ignoresSafeArea().padding(5).safeAreaPadding(10).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 15, y: 15, width: 70, height: 70)])
        #expect(fills(red.ignoresSafeArea().padding(5).frame(width: 100, height: 100))
            == [Fill(color: "red", x: 5, y: 5, width: 90, height: 90)])
    }

    @Test func ignoringDoesNotChangeTheSize() {
        let view = HStack(spacing: 0) {
            red.frame(width: 10, height: 10).ignoresSafeArea()
            green.frame(width: 10, height: 10)
        }
        #expect(fills(view).last == Fill(color: "green", x: 10, y: 0, width: 10, height: 10))
    }
}

@Suite @MainActor
 struct SafeAreaInsetTests {
    @Test func theInsetSitsAtItsEdgeAndTheContentAboveIt() {
        let view = red.safeAreaInset(edge: .bottom) { blue.frame(height: 20) }
        #expect(fills(view.frame(width: 100, height: 100)) == [
            Fill(color: "red", x: 0, y: 0, width: 100, height: 80),
            Fill(color: "blue", x: 0, y: 80, width: 100, height: 20),
        ])
    }

    @Test func spacingAndAlignmentArePlacedAsAsked() {
        let view = red.safeAreaInset(edge: .top, alignment: .trailing, spacing: 5) {
            blue.frame(width: 30, height: 20)
        }
        #expect(fills(view.frame(width: 100, height: 100)) == [
            Fill(color: "red", x: 0, y: 25, width: 100, height: 75),
            Fill(color: "blue", x: 70, y: 0, width: 30, height: 20),
        ])
    }

    @Test func aSideInsetTakesItsWidth() {
        let view = red.safeAreaInset(edge: .leading, spacing: 0) { blue.frame(width: 20) }
        #expect(fills(view.frame(width: 100, height: 100)) == [
            Fill(color: "red", x: 20, y: 0, width: 80, height: 100),
            Fill(color: "blue", x: 0, y: 0, width: 20, height: 100),
        ])
    }

    @Test func theContentCanReachUnderTheInset() {
        let view = red.ignoresSafeArea().safeAreaInset(edge: .bottom) { blue.frame(height: 20) }
        #expect(fills(view.frame(width: 100, height: 100)) == [
            Fill(color: "red", x: 0, y: 0, width: 100, height: 100),
            Fill(color: "blue", x: 0, y: 80, width: 100, height: 20),
        ])
    }

    @Test func theInsetCountsInTheSize() {
        let view = VStack(spacing: 0) {
            red.frame(width: 10, height: 10).safeAreaInset(edge: .bottom, spacing: 0) {
                blue.frame(width: 10, height: 4)
            }
            green.frame(width: 10, height: 10)
        }
        #expect(fills(view).last == Fill(color: "green", x: 0, y: 14, width: 10, height: 10))
    }
}
