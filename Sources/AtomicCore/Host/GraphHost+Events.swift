import AtomicGraph

/// What the host remembers between pointer events.
struct PointerState {
    /// The region the pointer went down on.
    var pressed: (id: UInt64, tap: TapRecognizer)?
    /// The last tap, to count consecutive ones.
    var lastTap: (id: UInt64, time: Double, count: Int)?
}

extension GraphHost {
    /// Delivers a pointer event, in the coordinates of the drawing, to the region under it. The host must have been
    /// rendered; render again afterwards to see what an action changed.
    ///
    /// - Returns: Whether an action ran.
    @discardableResult
    @_spi(Host) public func send(_ event: PointerEvent) -> Bool {
        let items = readRootOutput(for: DisplayListOutputKey.self)?.items ?? []
        func contains(_ item: DisplayListItem, _ point: LayoutPoint) -> Bool {
            point.x >= item.frame.x && point.x < item.frame.x + item.size.width
                && point.y >= item.frame.y && point.y < item.frame.y + item.size.height
        }

        switch event {
        case let .down(point, _):
            pointerState.pressed = nil
            // The last item drawn is in front.
            for item in items.reversed() {
                if case let .hitRegion(region)? = item.content, contains(item, point) {
                    var tap = TapRecognizer()
                    tap.process(event)
                    pointerState.pressed = (region.id, tap)
                    break
                }
            }
            return false
        case .move:
            pointerState.pressed?.tap.process(event)
            return false
        case let .up(point, time):
            guard var pressed = pointerState.pressed else { return false }
            pointerState.pressed = nil
            pressed.tap.process(event)
            // The view may have moved or gone since the press.
            for item in items.reversed() {
                guard case let .hitRegion(region)? = item.content, region.id == pressed.id else { continue }
                guard contains(item, point) else { return false }
                if case let .tap(count) = region.kind {
                    guard pressed.tap.recognized else { return false }
                    var taps = 1
                    if let last = pointerState.lastTap, last.id == region.id, time - last.time <= 0.5 {
                        taps = last.count + 1
                    }
                    guard taps >= count else {
                        pointerState.lastTap = (region.id, time, taps)
                        return false
                    }
                    pointerState.lastTap = nil
                }
                Update.begin()
                region.action()
                Update.end()
                return true
            }
            return false
        }
    }
}
