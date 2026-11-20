import SwiftUI
import AppKit

final class Store: ObservableObject {
    @Published var target: CGFloat = 0
}

final class Samples { var values: [(Double, CGFloat)] = [] }
let start = Date()
var changeAt: Double = 0
let samples = Samples()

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
        Color.clear
            .frame(width: 10, height: 10)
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
RunLoop.main.run(until: Date().addingTimeInterval(0.5))
store.target = 200
changeAt = Date().timeIntervalSince(start)
RunLoop.main.run(until: Date().addingTimeInterval(1.3))
let first = samples.values
print("linear-1s|count=\(first.count)|first=\(first.first.map { String(format: "%.2f:%.1f", $0.0, $0.1) } ?? "-")|last=\(first.last.map { String(format: "%.2f:%.1f", $0.0, $0.1) } ?? "-")")
let mid = first.first(where: { $0.1 > 45 && $0.1 < 55 }).map { String(format: "%.2f:%.1f", $0.0, $0.1) } ?? "-"
print("linear-1s-midpoint|\(mid)")
let t0 = first.first?.0 ?? 0
let pts = first.enumerated().filter { $0.offset % 12 == 0 || $0.offset == first.count - 1 }.map { String(format: "%.2f:%.1f", $0.element.0 - t0, $0.element.1) }
print("linear-1s-curve|\(pts.joined(separator: " "))")
let restartAt = changeAt
let after = first.filter { $0.0 >= restartAt - 0.1 }
let trail = zip(after, after.dropFirst()).map { a, b in String(format: "%.3f:%.0f", b.0 - t0, (b.1 - a.1) / max(0.0001, b.0 - a.0)) }
print("restart-velocity|\(trail.joined(separator: " "))")
