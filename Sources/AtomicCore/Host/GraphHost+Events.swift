import AtomicGraph

/// What the host remembers between pointer events.
struct PointerState {
    /// The region the pointer went down on.
    var pressed: (id: UInt64, tap: TapRecognizer)?
    /// The last tap, to count consecutive ones.
    var lastTap: (id: UInt64, time: Double, count: Int)?
    /// The region that has the keyboard.
    var focused: UInt64?
}

extension GraphHost {
    /// Delivers a pointer event, in the coordinates of the drawing, to the region under it. The host must have been
    /// rendered; render again afterwards to see what an action changed.
    ///
    /// - Returns: Whether anything was told about it.
    @discardableResult
    @_spi(Host) public func send(_ event: PointerEvent) -> Bool {
        let regions = hitRegions()
        func contains(_ item: DisplayListItem, _ point: LayoutPoint) -> Bool {
            point.x >= item.frame.x && point.x < item.frame.x + item.size.width
                && point.y >= item.frame.y && point.y < item.frame.y + item.size.height
        }
        func relative(_ point: LayoutPoint, to item: DisplayListItem) -> LayoutPoint {
            LayoutPoint(x: point.x - item.frame.x, y: point.y - item.frame.y)
        }
        /// The pressed region as it is drawn now: it may have moved or gone since the press.
        func pressedRegion() -> (item: DisplayListItem, region: HitRegion)? {
            guard let id = pointerState.pressed?.id else { return nil }
            return regions.last { $0.region.id == id }
        }
        func update(_ body: () -> Void) {
            Update.begin()
            body()
            Update.end()
        }

        switch event {
        case let .down(point, _):
            pointerState.pressed = nil
            // The last item drawn is in front.
            let hit = regions.last { contains($0.item, point) }
            var told = false
            let focused = hit?.region.kind == .textInput ? hit?.region.id : nil
            if focused != pointerState.focused {
                let previous = regions.last { $0.region.id == pointerState.focused }
                pointerState.focused = focused
                update {
                    previous?.region.focus(false)
                    if focused != nil { hit?.region.focus(true) }
                }
                told = previous != nil || focused != nil
            }
            if let hit {
                var tap = TapRecognizer()
                tap.process(event)
                pointerState.pressed = (hit.region.id, tap)
                if hit.region.kind == .drag {
                    update { hit.region.drag(relative(point, to: hit.item), hit.item.size) }
                    told = true
                }
            }
            return told
        case let .move(point, _):
            pointerState.pressed?.tap.process(event)
            guard let current = pressedRegion(), current.region.kind == .drag else { return false }
            update { current.region.drag(relative(point, to: current.item), current.item.size) }
            return true
        case let .up(point, time):
            pointerState.pressed?.tap.process(event)
            let current = pressedRegion()
            let recognized = pointerState.pressed?.tap.recognized ?? false
            pointerState.pressed = nil
            guard let (item, region) = current else { return false }
            switch region.kind {
            case .drag:
                update { region.drag(relative(point, to: item), item.size) }
                return true
            case .textInput:
                return false
            case .press:
                guard contains(item, point) else { return false }
            case let .tap(count):
                guard recognized, contains(item, point) else { return false }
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
            update { region.action() }
            return true
        }
    }

    /// Delivers what was typed to the region that has the keyboard. Render after each one before sending the next.
    ///
    /// - Returns: Whether there was such a region.
    @discardableResult
    @_spi(Host) public func send(_ input: TextInputEvent) -> Bool {
        guard let focused = pointerState.focused,
              let target = hitRegions().last(where: { $0.region.id == focused }) else { return false }
        Update.begin()
        target.region.input(input)
        Update.end()
        return true
    }

    /// The regions of the drawing, back to front.
    private func hitRegions() -> [(item: DisplayListItem, region: HitRegion)] {
        (readRootOutput(for: DisplayListOutputKey.self)?.items ?? []).compactMap { item in
            guard case let .hitRegion(region)? = item.content else { return nil }
            return (item, region)
        }
    }
}
