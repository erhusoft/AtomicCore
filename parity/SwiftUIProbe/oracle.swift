import SwiftUI
import AppKit

// Fixed SwiftUI animation oracle (C9). Scenario: the value starts at 0, changes to 100 at t=0 (linear, 1 s), and
// optionally changes again to `dest` after `delay` seconds (restart). Output: one line per scenario.
// Format: name|dest|delay|samples, samples as "t,v" with t in seconds from the second change (or from the first change
// when there is no restart) and v the animated width.

final class Store: ObservableObject { @Published var target: CGFloat = 0 }

final class Recorder {
    var samples: [(Double, CGFloat)] = []
    var clock = Date()
}

struct AnimatedWidth: AnimatableModifier {
    var value: CGFloat
    let recorder: Recorder
    var animatableData: CGFloat {
        get { value }
        set {
            value = newValue
            recorder.samples.append((Date().timeIntervalSince(recorder.clock), newValue))
        }
    }
    func body(content: Content) -> some View { content }
}

struct Probe: View {
    @ObservedObject var store: Store
    let recorder: Recorder
    var duration: Double = 1
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .modifier(AnimatedWidth(value: store.target, recorder: recorder))
            .animation(.linear(duration: duration), value: store.target)
    }
}

func runScenario(name: String, dest: CGFloat, delay: Double?, duration: Double = 1) -> String {
    let store = Store()
    let recorder = Recorder()
    let hosting = NSHostingView(rootView: Probe(store: store, recorder: recorder, duration: duration).frame(width: 300, height: 20))
    hosting.frame = CGRect(x: 0, y: 0, width: 300, height: 20)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.orderFrontRegardless()
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    recorder.clock = Date()
    recorder.samples.removeAll()
    store.target = 100
    var changeAt = 0.0
    if let delay {
        RunLoop.main.run(until: Date().addingTimeInterval(delay))
        changeAt = Date().timeIntervalSince(recorder.clock)
        store.target = dest
    }
    RunLoop.main.run(until: Date().addingTimeInterval(2.0))

    let fromChange = recorder.samples.filter { $0.0 >= changeAt - 0.001 }
    let body = fromChange.map { String(format: "%.4f,%.3f", $0.0 - changeAt, $0.1) }.joined(separator: " ")
    let delayText = delay.map { String(format: "%.2f", $0) } ?? "none"
    return "\(name)|dest=\(Int(dest))|delay=\(delayText)|duration=\(duration)|\(body)"
}

var lines: [String] = []
lines.append(runScenario(name: "linear-from-rest", dest: 100, delay: nil))
for dest in [200, 100, 50, 20, 0, -50, -100] as [CGFloat] {
    for delay in [0.1, 0.3, 0.5, 0.7, 0.9] {
        lines.append(runScenario(name: "restart", dest: dest, delay: delay))
    }
}
for (duration, delay) in [(0.5, 0.2), (2.0, 0.5), (2.0, 1.0)] {
    lines.append(runScenario(name: "restart-duration", dest: 200, delay: delay, duration: duration))
}
for line in lines {
    print(line)
}
