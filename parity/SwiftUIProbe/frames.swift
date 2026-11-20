import SwiftUI
import AppKit

final class Log { var entries: [String] = [] }
let log = Log()

struct Record: Layout {
    let name: String
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width.map { String(describing: $0) } ?? "nil"
        let h = proposal.height.map { String(describing: $0) } ?? "nil"
        log.entries.append("\(name) proposal=(\(w),\(h))")
        return CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for s in subviews { s.place(at: bounds.origin, proposal: proposal) }
    }
}

func run<V: View>(_ label: String, _ view: V, width: CGFloat, height: CGFloat) {
    log.entries.removeAll()
    let hosting = NSHostingView(rootView: view)
    hosting.frame = CGRect(x: 0, y: 0, width: width, height: height)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    print("\(label)|host=\(width)x\(height)|\(log.entries.joined(separator: " ; "))|fitting=\(hosting.fittingSize)")
}

run("frame-width50-in-nil", Record(name: "inner") { Color.clear }.frame(width: 50), width: 200, height: 40)
run("frame-width50-height-nil", Record(name: "inner") { Color.clear }.frame(width: 50, height: nil), width: 200, height: 40)
run("frame-maxwidth50", Record(name: "inner") { Color.clear }.frame(maxWidth: 50), width: 200, height: 40)
run("frame-minwidth50", Record(name: "inner") { Color.clear }.frame(minWidth: 50), width: 200, height: 40)
run("frame-height30", Record(name: "inner") { Color.clear }.frame(height: 30), width: 200, height: 40)
