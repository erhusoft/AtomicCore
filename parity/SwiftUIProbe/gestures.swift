import SwiftUI
import AppKit

final class Log { var entries: [String] = [] }
let log = Log()

struct Probe: View {
    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { log.entries.append("tap") }
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if log.entries.last != "drag-changed" { log.entries.append("drag-changed") } }
                    .onEnded { _ in log.entries.append("drag-ended") })
        }
        .frame(width: 200, height: 200)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let hosting = NSHostingView(rootView: Probe())
hosting.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled], backing: .buffered, defer: false)
window.contentView = hosting
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
RunLoop.main.run(until: Date().addingTimeInterval(0.5))

func event(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                       windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
}

func send(_ e: NSEvent) { app.sendEvent(e); RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }

log.entries.removeAll()
send(event(.leftMouseDown, 100, 100)); send(event(.leftMouseUp, 100, 100))
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
print("in-place-tap|\(log.entries.joined(separator: ","))")

log.entries.removeAll()
send(event(.leftMouseDown, 50, 100)); send(event(.leftMouseDragged, 80, 100)); send(event(.leftMouseDragged, 110, 100)); send(event(.leftMouseUp, 110, 100))
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
print("drag|\(log.entries.joined(separator: ","))")
