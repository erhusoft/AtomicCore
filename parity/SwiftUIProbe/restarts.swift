import SwiftUI
import AppKit

final class Store: ObservableObject { @Published var target: CGFloat = 0 }
final class Samples { var values: [(Double, CGFloat)] = [] }
let start = Date()
let samples = Samples()
let restartDelay = Double(CommandLine.arguments[1]) ?? 0.5
let destination = CGFloat(Double(CommandLine.arguments[2]) ?? 200)
var changeAt: Double = 0

struct Recorder: AnimatableModifier {
    var value: CGFloat
    var animatableData: CGFloat {
        get { value }
        set { value = newValue; samples.values.append((Date().timeIntervalSince(start), newValue)) }
    }
    func body(content: Content) -> some View { content }
}

struct Probe: View {
    @ObservedObject var store: Store
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .modifier(Recorder(value: store.target))
            .animation(.linear(duration: 1), value: store.target)
    }
}

let store = Store()
let hosting = NSHostingView(rootView: Probe(store: store).frame(width: 300, height: 20))
hosting.frame = CGRect(x: 0, y: 0, width: 300, height: 20)
let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
window.contentView = hosting
window.orderFrontRegardless()
hosting.layoutSubtreeIfNeeded()
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
store.target = 100
RunLoop.main.run(until: Date().addingTimeInterval(restartDelay))
changeAt = Date().timeIntervalSince(start)
store.target = destination
RunLoop.main.run(until: Date().addingTimeInterval(2.0))

func slope(_ points: [(Double, CGFloat)]) -> Double {
    guard let a = points.first, let b = points.last, b.0 > a.0 else { return 0 }
    return Double((b.1 - a.1)) / (b.0 - a.0)
}
let s = samples.values
let before = s.filter { $0.0 < changeAt && $0.0 > changeAt - 0.15 }
let vBefore = slope(before)
let vAfter = slope(s.filter { $0.0 >= changeAt && $0.0 <= changeAt + 0.08 })
let vLate = slope(s.filter { $0.0 >= changeAt + 0.4 && $0.0 <= changeAt + 0.5 })
let arrive = s.first { $0.0 >= changeAt && abs($0.1 - destination) < 0.5 }.map { $0.0 - changeAt } ?? -1
let valueAtChange = before.last?.1 ?? 0
print("samples|" + s.filter { $0.0 >= changeAt }.map { String(format: "%.4f,%.3f", $0.0 - changeAt, $0.1) }.joined(separator: " "))
print(String(format: "restart|delay=%.2f|dest=%.0f|valueAtChange=%.1f|vBefore=%.0f|vAfter0-80ms=%.0f|vLate=%.0f|arriveAfter=%.2f", restartDelay, destination, valueAtChange, vBefore, vAfter, vLate, arrive))
