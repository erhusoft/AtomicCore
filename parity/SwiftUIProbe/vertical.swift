import SwiftUI
import AppKit

final class Box { var values: [String: CGFloat] = [:] }

struct VProbe: View {
    let box: Box
    let spacing: CGFloat
    var body: some View {
        VStack(spacing: spacing) {
            Color.clear
                .frame(minHeight: 10, idealHeight: 60)
                .layoutPriority(0)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { box.values["low"] = $0 }
            Color.clear
                .frame(minHeight: 10, idealHeight: 60)
                .layoutPriority(1)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { box.values["high"] = $0 }
        }
    }
}

struct EqualProbe: View {
    let box: Box
    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(minHeight: 10, idealHeight: 60)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { box.values["a"] = $0 }
            Color.clear
                .frame(minHeight: 10, idealHeight: 60)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { box.values["b"] = $0 }
        }
    }
}

struct CenterProbe: View {
    let box: Box
    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 10, height: 20)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("stack")).minY } action: { box.values["c0"] = $0 }
            Color.clear.frame(width: 10, height: 6)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("stack")).minY } action: { box.values["c1"] = $0 }
        }
        .coordinateSpace(name: "stack")
    }
}

func run<V: View>(_ label: String, _ make: (Box) -> V, width: CGFloat, height: CGFloat) {
    let box = Box()
    let hosting = NSHostingView(rootView: make(box).frame(width: width, height: height))
    hosting.frame = CGRect(x: 0, y: 0, width: width, height: height)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    print("\(label)|h=\(height)|\(box.values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ","))")
}

for h: CGFloat in [80, 200] {
    run("vertical-priority", { VProbe(box: $0, spacing: 0) }, width: 40, height: h)
}
for h: CGFloat in [80, 200] {
    run("vertical-equal", { EqualProbe(box: $0) }, width: 40, height: h)
}
run("center-stack-tallest-20", { CenterProbe(box: $0) }, width: 60, height: 40)
