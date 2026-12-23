import Foundation

struct GestureFactory {
    let inputs: GestureInputs
    let make: () -> GestureRunner

    init<Value>(_ recognition: _GestureRecognition<Value>) {
        inputs = recognition.inputs
        make = {
            let machine = recognition.make()
            return GestureRunner(
                step: { machine.step($0)?.actions ?? [] },
                finished: { machine.status.isTerminal },
                deadline: { machine.deadline }
            )
        }
    }
}

struct GestureRunner {
    let step: (GestureInput) -> [() -> Void]
    let finished: () -> Bool
    let deadline: () -> Double?
}

struct GesturePointerSequence {
    let id = UUID()
    let start: LayoutPoint
    let convert: (LayoutPoint, CoordinateSpace) -> LayoutPoint
    var current: LayoutPoint
    var time: Double

    func event(_ phase: _SpatialPointerPhase, inside: Bool) -> GestureInput {
        .pointer(GesturePointerEvent(phase: phase, point: current, start: start, time: time,
                                     id: id, inside: inside, convert: convert))
    }
}

/// Where a trackpad gesture began in the view that hears it.
struct TrackpadStart {
    let location: LayoutPoint
    let anchor: UnitPoint
}

struct GestureSession {
    let id: UInt64
    let runner: GestureRunner
    var pointer: GesturePointerSequence?
    var trackpad: [_TrackpadGestureKind: TrackpadStart] = [:]

    mutating func cancelPointer() -> [() -> Void] {
        guard let pointer else { return [] }
        self.pointer = nil
        return runner.step(pointer.event(.cancelled, inside: false))
    }

    mutating func cancel() -> [() -> Void] {
        let actions = cancelPointer()
        trackpad.removeAll()
        return actions + runner.step(.cancel)
    }
}
