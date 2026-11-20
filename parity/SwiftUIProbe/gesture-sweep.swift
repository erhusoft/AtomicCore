import SwiftUI
import AppKit
import CoreGraphics

// Live gesture oracle: a visible window with a tap-only area, a drag-only area, and an area with both gestures
// simultaneous. Mouse events are posted as real system events (needs Accessibility permission). Each handler appends
// to a log with a timestamp, so order and cancellation can be read off.
final class Log { var entries: [String] = []; var start = Date() }
let log = Log()
func note(_ s: String) { let line = String(format: "%.3f:%@", Date().timeIntervalSince(log.start), s); log.entries.append(line); print(line); fflush(stdout) }

struct Area: View {
    let name: String
    let drag: Bool
    let tap: Bool
    var body: some View {
        Rectangle().fill(Color.gray.opacity(0.2))
            .frame(width: 200, height: 60)
            .contentShape(Rectangle())
            .overlay(Text(name))
            .applyGestures(name: name, drag: drag, tap: tap)
    }
}

extension View {
    @ViewBuilder func applyGestures(name: String, drag: Bool, tap: Bool) -> some View {
        if tap && drag {
            self
                .onTapGesture { note("\(name).tap") }
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in note("\(name).drag.changed") }
                    .onEnded { _ in note("\(name).drag.ended") })
        } else if tap {
            self.onTapGesture { note("\(name).tap") }
        } else {
            self.gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in note("\(name).drag.changed") }
                .onEnded { _ in note("\(name).drag.ended") })
        }
    }
}

struct Root: View {
    var body: some View {
        VStack(spacing: 10) {
            Area(name: "tapOnly", drag: false, tap: true)
            Area(name: "dragOnly", drag: true, tap: false)
            Area(name: "both", drag: true, tap: true)
        }
        .frame(width: 200, height: 200)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 200, height: 200),
                      styleMask: [.titled], backing: .buffered, defer: false)
window.contentView = NSHostingView(rootView: Root())
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
let frontmost = Process()
frontmost.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
frontmost.arguments = ["-e", "tell application \"System Events\" to set frontmost of first process whose unix id is \(getpid()) to true"]
try? frontmost.run()
frontmost.waitUntilExit()

// Screen point of a view-local point, with the top-left origin used by Core Graphics events.
func screenPoint(x: CGFloat, y: CGFloat) -> CGPoint {
    let frame = window.frame
    let titleHeight = frame.height - window.contentLayoutRect.height
    let contentTop = frame.maxY - titleHeight
    let screenHeight = NSScreen.main?.frame.height ?? 900
    let sx = frame.minX + (window.contentLayoutRect.minX + x)
    let sy = screenHeight - (contentTop - y)
    return CGPoint(x: sx, y: sy)
}

func post(_ type: CGEventType, _ p: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
}

func tap(_ p: CGPoint) { post(.leftMouseDown, p); post(.leftMouseUp, p) }
func drag(from a: CGPoint, to b: CGPoint) {
    post(.leftMouseDown, a)
    for i in 1...6 {
        let t = CGFloat(i) / 6
        post(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
    }
    post(.leftMouseUp, b)
}

func runCase(_ label: String, _ action: () -> Void) {
    log.entries.removeAll(); log.start = Date()
    action()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    print("\(label)|\(log.entries.joined(separator: " "))")
}


// Threshold sweep: a press at the tap area, a travel of `distance` points, then release. Reports whether the tap fired.
func press(_ p: CGPoint) { post(.leftMouseDown, p) }
func travel(to p: CGPoint) { post(.leftMouseDragged, p) }
func release(_ p: CGPoint) { post(.leftMouseUp, p) }

func sweepCase(distance: CGFloat) {
    log.entries.removeAll(); log.start = Date()
    let start = screenPoint(x: 100, y: 30)
    press(start)
    travel(to: CGPoint(x: start.x + distance, y: start.y))
    release(CGPoint(x: start.x + distance, y: start.y))
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    let tapped = log.entries.contains { $0.contains("tapOnly.tap") }
    print("sweep|distance=\(distance)|tapped=\(tapped)")
    fflush(stdout)
}

func appEvent(_ type: NSEvent.EventType, _ p: NSPoint) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                       windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
}

func appSweepCase(distance: CGFloat) {
    log.entries.removeAll(); log.start = Date()
    window.makeKeyAndOrderFront(nil)
    let a = NSPoint(x: 100, y: 170)
    let b = NSPoint(x: 100 + distance, y: 170)
    app.postEvent(appEvent(.leftMouseDown, a), atStart: false)
    app.postEvent(appEvent(.leftMouseDragged, b), atStart: false)
    app.postEvent(appEvent(.leftMouseUp, b), atStart: false)
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    let tapped = log.entries.contains { $0.contains("tapOnly.tap") }
    print("app-sweep|distance=\(distance)|tapped=\(tapped)|events=\(log.entries.count)")
    fflush(stdout)
}

DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    for d in [0, 60] as [CGFloat] { appSweepCase(distance: d) }
    for d in [0, 3, 6, 9, 12, 20, 40, 60] as [CGFloat] { sweepCase(distance: d) }
    print("sweep|done"); fflush(stdout); exit(0)
}
app.run()
