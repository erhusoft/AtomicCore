import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var widths: [Double] = []
    var changes: [String] = []
    var grow: (() -> Void)?
}

private struct Watched: View {
    @State private var width = 40.0
    @State private var seen = 0.0
    let probe: Probe

    var body: some View {
        probe.grow = { width = 90 }
        return VStack(alignment: .leading, spacing: 0) {
            Color(red: 1, green: 0, blue: 0).frame(width: width, height: 10)
                .onGeometryChange(for: Double.self, of: { $0.size.width }) { newWidth in
                    probe.widths.append(newWidth)
                    seen = newWidth
                }
                .onGeometryChange(for: Double.self, of: { $0.size.width }) { old, new in
                    probe.changes.append("\(Int(old))→\(Int(new))")
                }
            Text("seen \(Int(seen))")
        }
    }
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

    /// Renders until the transactions that the actions start have been applied.
    func settled() -> [String] {
        render(); render()
        return render()
    }

    @discardableResult func render() -> [String] {
        frame += 0.1
        host.render(at: Time(seconds: frame)) { _ in }
        return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
        }
    }
}

@Suite(.serialized) struct GeometryChangeTests {
    @Test func theActionHearsTheFirstValueAndEachChange() {
        let probe = Probe()
        let view = Mounted(Watched(probe: probe))
        #expect(view.settled() == ["seen 40"])
        #expect(probe.widths == [40])
        view.render()
        #expect(probe.widths == [40])
        probe.grow?()
        #expect(view.settled() == ["seen 90"])
        #expect(probe.widths == [40, 90])
        #expect(probe.changes == ["40→90"])
    }
}
