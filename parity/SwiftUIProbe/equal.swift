import SwiftUI
import AppKit

final class Box { var widths: [String: CGFloat] = [:] }

struct Probe: View {
    let box: Box
    var body: some View {
        HStack(spacing: 0) {
            Color.clear
                .frame(minWidth: 10, idealWidth: 60)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { box.widths["a"] = $0 }
            Color.clear
                .frame(minWidth: 10, idealWidth: 60)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { box.widths["b"] = $0 }
        }
    }
}

for width: CGFloat in [80, 200] {
    let box = Box()
    let hosting = NSHostingView(rootView: Probe(box: box).frame(width: width, height: 20))
    hosting.frame = CGRect(x: 0, y: 0, width: width, height: 20)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    print("equal-priority|width=\(width)|a=\(box.widths["a"] ?? -1)|b=\(box.widths["b"] ?? -1)")
}
