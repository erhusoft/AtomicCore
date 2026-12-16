import AtomicGraph

/// What the host remembers between pointer events.
struct PointerState {
    /// The region the pointer went down on.
    var pressed: (id: UInt64, tap: TapRecognizer)?
    /// The last tap, to count consecutive ones.
    var lastTap: (id: UInt64, time: Double, count: Int)?
    /// The region that has the keyboard, as it was when last seen.
    var focused: HitRegion?
    /// What the state tied to each text input asked for the last time.
    var requested: [UInt64: Bool] = [:]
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
            var told = setFocus(hit?.region.kind == .textInput ? hit?.region : nil, among: regions)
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
        let regions = hitRegions()
        switch input {
        case .focusNext, .focusPrevious:
            let fields = regions.map(\.region).filter { $0.kind == .textInput }
            guard !fields.isEmpty else { return false }
            let step = input == .focusNext ? 1 : -1
            let current = fields.firstIndex { $0.id == pointerState.focused?.id }
            let next = current.map { ($0 + step + fields.count) % fields.count }
                ?? (step > 0 ? 0 : fields.count - 1)
            setFocus(fields[next], among: regions)
            return true
        default:
            guard let target = regions.last(where: { $0.region.id == pointerState.focused?.id }) else { return false }
            Update.begin()
            target.region.input(input)
            Update.end()
            return true
        }
    }

    /// Moves the keyboard as the state tied to the text inputs asks, and takes it from an input that is gone. Call it
    /// after rendering.
    ///
    /// - Returns: Whether the focus moved, so that it has to be rendered again.
    @discardableResult
    @_spi(Host) public func reconcileFocus() -> Bool {
        let regions = hitRegions()
        let fields = regions.map(\.region).filter { $0.kind == .textInput }
        var target = pointerState.focused.flatMap { focused in fields.last { $0.id == focused.id } }
        var requested: [UInt64: Bool] = [:]
        for field in fields {
            guard let wants = field.wantsFocus else { continue }
            requested[field.id] = wants
            guard wants != pointerState.requested[field.id] else { continue }
            if wants {
                target = field
            } else if pointerState.requested[field.id] == true, target?.id == field.id {
                target = nil
            }
        }
        pointerState.requested = requested
        return setFocus(target, among: regions)
    }

    /// Gives the keyboard to `target` and tells both inputs.
    ///
    /// - Returns: Whether the focus moved.
    @discardableResult
    private func setFocus(_ target: HitRegion?, among regions: [(item: DisplayListItem, region: HitRegion)]) -> Bool {
        guard target?.id != pointerState.focused?.id else { return false }
        // The one that had it may be gone or disabled; what was last seen of it still has to hear.
        let previous = regions.last { $0.region.id == pointerState.focused?.id }?.region ?? pointerState.focused
        pointerState.focused = target
        Update.begin()
        previous?.focus(false)
        target?.focus(true)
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
