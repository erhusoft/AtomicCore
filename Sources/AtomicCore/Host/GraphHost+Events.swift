import AtomicGraph

/// What a secondary click asks for.
@_spi(Host) public enum SecondaryClick {
    case menu([(title: String, action: () -> Void)])
    case textInput
}

/// What the host remembers between pointer events.
struct PointerState {
    /// The region the pointer went down on.
    var pressed: (id: UInt64, tap: TapRecognizer)?
    /// The button held down, and whether the pointer is over it.
    var held: (region: HitRegion, isInside: Bool)?
    /// The last tap, to count consecutive ones.
    var lastTap: (id: UInt64, time: Double, count: Int)?
    /// The region that has the keyboard, as it was when last seen.
    var focused: HitRegion?
    /// What the state tied to each text input asked for the last time.
    var requested: [UInt64: Bool] = [:]
    /// The characters that follow the pointer until it is released.
    var selecting: UInt64?
    /// The last press on characters, to count consecutive ones.
    var lastClick: (id: UInt64, time: Double, count: Int)?
    /// Where the pointer is while it is over the drawing.
    var hoverPoint: LayoutPoint?
    /// The regions it is over, as they were when last seen.
    var hovered: [HitRegion] = []
    /// How many times in a row drawing alone has changed them.
    var hoverChanges = 0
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
            return regions.last { $0.region.id == id }.map { ($0.item, $0.region) }
        }
        func update(_ body: () -> Void) {
            Update.begin()
            body()
            Update.end()
        }

        /// Tells the held button whether the pointer is over it, when that changes.
        func hold(_ isInside: Bool) -> Bool {
            guard let held = pointerState.held, held.isInside != isInside else { return false }
            pointerState.held?.isInside = isInside
            let current = regions.last { $0.region.id == held.region.id }?.region ?? held.region
            update { current.pressing(isInside) }
            return true
        }

        switch event {
        case let .down(point, time):
            // A release may have been lost.
            let released = hold(false)
            pointerState.held = nil
            pointerState.pressed = nil
            pointerState.selecting = nil
            // The last item drawn is in front.
            let hit = regions.last { $0.takesPresses && $0.visible(point) }
            var told = setFocus(hit?.region.kind == .textInput ? hit?.region : nil, among: regions) || released
            if let hit {
                var tap = TapRecognizer()
                tap.process(event)
                pointerState.pressed = (hit.region.id, tap)
                if hit.region.kind == .press {
                    pointerState.held = (hit.region, false)
                    told = hold(true)
                }
                if hit.region.kind == .drag {
                    update { hit.region.drag(relative(point, to: hit.item), hit.item.size) }
                    told = true
                }
                if hit.region.kind == .textInput,
                   let characters = regions.last(where: { $0.region.kind == .caret && $0.visible(point) }) {
                    var clicks = 1
                    if let last = pointerState.lastClick, last.id == characters.region.id, time - last.time <= 0.5 {
                        clicks = last.count + 1
                    }
                    pointerState.lastClick = (characters.region.id, time, clicks)
                    pointerState.selecting = characters.region.id
                    update { characters.region.caret(relative(point, to: characters.item), clicks) }
                    told = true
                }
            }
            return told
        case let .move(point, _):
            pointerState.pressed?.tap.process(event)
            if let id = pointerState.selecting,
               let characters = regions.last(where: { $0.region.id == id && $0.region.kind == .caret }) {
                update { characters.region.caret(relative(point, to: characters.item), 0) }
                return true
            }
            if let held = pointerState.held {
                return hold(regions.last { $0.region.id == held.region.id }.map { contains($0.item, point) } ?? false)
            }
            guard let current = pressedRegion(), current.region.kind == .drag else { return false }
            update { current.region.drag(relative(point, to: current.item), current.item.size) }
            return true
        case let .up(point, time):
            pointerState.pressed?.tap.process(event)
            let current = pressedRegion()
            let recognized = pointerState.pressed?.tap.recognized ?? false
            pointerState.pressed = nil
            pointerState.selecting = nil
            let released = hold(false)
            pointerState.held = nil
            guard let (item, region) = current else { return released }
            switch region.kind {
            case .drag:
                update { region.drag(relative(point, to: item), item.size) }
                return true
            case .textInput:
                return false
            case .scroll, .caret, .contextMenu, .hover, .scrollTarget:
                return false
            case .press, .option, .barrier:
                guard contains(item, point) else { return released }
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

    /// Tells the views under the pointer where it is, and those it has left that it is gone. `nil` means that it is
    /// over none of them.
    ///
    /// - Returns: Whether any view was told.
    @discardableResult
    @_spi(Host) public func send(hoverAt point: LayoutPoint?) -> Bool {
        pointerState.hoverPoint = point
        pointerState.hoverChanges = 0
        return updateHover(moved: true)
    }

    /// Tells the views that have come under or gone from under a pointer that has not moved. Call it after rendering.
    ///
    /// - Returns: Whether any view was told.
    @discardableResult
    @_spi(Host) public func reconcileHover() -> Bool {
        updateHover(moved: false)
    }

    private func updateHover(moved: Bool) -> Bool {
        guard pointerState.hoverPoint != nil || !pointerState.hovered.isEmpty else { return false }
        let regions = hitRegions()
        let inside = pointerState.hoverPoint.map { point in
            regions.filter { $0.region.kind == .hover && $0.visible(point) }
        } ?? []
        var calls: [() -> Void] = []
        for old in pointerState.hovered where !inside.contains(where: { $0.region.id == old.id }) {
            let current = regions.last { $0.region.id == old.id && $0.region.kind == .hover }?.region ?? old
            calls.append { current.hover(nil, true) }
        }
        for placed in inside {
            let entered = !pointerState.hovered.contains { $0.id == placed.region.id }
            guard entered || moved, let point = pointerState.hoverPoint else { continue }
            let place = LayoutPoint(x: point.x - placed.item.frame.x, y: point.y - placed.item.frame.y)
            calls.append { placed.region.hover(place, entered) }
        }
        // A view that moves away from under the pointer because it is over it, and back, would do so for ever. After
        // a few changes with nothing quiet in between, it is left as it is until the pointer moves.
        if !moved {
            if calls.isEmpty {
                pointerState.hoverChanges = 0
            } else {
                guard pointerState.hoverChanges < 4 else { return false }
                pointerState.hoverChanges += 1
            }
        }
        pointerState.hovered = inside.map(\.region)
        guard !calls.isEmpty else { return false }
        Update.begin()
        for call in calls { call() }
        Update.end()
        return true
    }

    /// What a secondary click at `point` is for: the menu of a view, or else the text input there, which takes the
    /// keyboard so that the host can offer to edit it.
    @_spi(Host) public func secondaryClick(at point: LayoutPoint) -> SecondaryClick? {
        let regions = hitRegions()
        let menu = regions.lastIndex { $0.region.kind == .contextMenu && $0.visible(point) }
        // A text input inside a view with a menu keeps its own.
        if let front = regions.lastIndex(where: { $0.takesPresses && $0.visible(point) }),
           regions[front].region.kind == .textInput, front > menu ?? -1 {
            setFocus(regions[front].region, among: regions)
            return .textInput
        }
        guard let menu else { return nil }
        let items = regions[menu].region.menu()
        return items.isEmpty ? nil : .menu(items)
    }

    /// Scrolls what is under `point` by a movement of its content, in the coordinates of the drawing: a negative
    /// `deltaY` shows what is further down. The innermost view that can still move takes it.
    ///
    /// - Returns: Whether anything moved.
    @discardableResult
    @_spi(Host) public func send(scrollAt point: LayoutPoint, deltaX: Double, deltaY: Double) -> Bool {
        for hit in hitRegions().reversed() where hit.region.kind == .scroll && hit.visible(point) {
            Update.begin()
            let moved = hit.region.scroll(deltaX, deltaY)
            Update.end()
            if moved { return true }
        }
        return false
    }

    /// Delivers what was typed to the region that has the keyboard.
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
            if input == .submit, perform(_KeyShortcut.accept) { return true }
            guard let target = regions.last(where: { $0.region.id == pointerState.focused?.id }) else { return false }
            Update.begin()
            target.region.input(input)
            Update.end()
            return true
        }
    }

    /// Presses the button that has `shortcut`, or cancels what is presented when it is Escape. A text input with
    /// the keyboard keeps the keys it types with, and Return when it does something with it.
    ///
    /// - Returns: Whether the keys were taken.
    @discardableResult
    @_spi(Host) public func perform(_ shortcut: _KeyShortcut) -> Bool {
        let regions = hitRegions().map(\.region)
        if let focused = regions.last(where: { $0.id == pointerState.focused?.id && $0.kind == .textInput }) {
            if shortcut == .accept {
                if focused.takesReturn { return false }
            } else if shortcut != .cancel && shortcut.modifiers.subtracting(.shift).isEmpty {
                return false
            }
        }
        var action = regions.first { $0.kind == .press && $0.shortcut == shortcut }?.action
        if action == nil, shortcut == .cancel, let barrier = regions.first(where: { $0.kind == .barrier }) {
            action = regions.first { $0.kind == .press && $0.isCancel }?.action ?? barrier.cancel
        }
        guard let action else { return false }
        Update.begin()
        action()
        Update.end()
        return true
    }

    /// Whether a text input has the keyboard.
    @_spi(Host) public var hasKeyboardFocus: Bool { pointerState.focused != nil }

    /// The characters selected in the input that has the keyboard, to copy them.
    @_spi(Host) public func selectedText() -> String? {
        hitRegions().last { $0.region.id == pointerState.focused?.id && $0.region.kind == .textInput }?.region.selection()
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
    private func setFocus(_ target: HitRegion?, among regions: [PlacedRegion]) -> Bool {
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

    /// The regions of the drawing, back to front, each with the part of the drawing that clips leave of it.
    private func hitRegions() -> [PlacedRegion] {
        var regions: [PlacedRegion] = []
        // What each open effect lets through, `nil` standing for everything.
        var clips: [LayoutRect?] = [nil]
        for item in readRootOutput(for: DisplayListOutputKey.self)?.items ?? [] {
            switch item.content {
            case .hitRegion(let region)?:
                if region.kind == .barrier { regions.removeAll() }
                regions.append(PlacedRegion(item: item, region: region, clip: clips[clips.count - 1]))
            case .beginClip?:
                var x = item.frame.x
                var y = item.frame.y
                var right = x + item.size.width
                var bottom = y + item.size.height
                if let outer = clips[clips.count - 1] {
                    x = max(x, outer.origin.x)
                    y = max(y, outer.origin.y)
                    right = min(right, outer.origin.x + outer.width)
                    bottom = min(bottom, outer.origin.y + outer.height)
                }
                clips.append(LayoutRect(x: x, y: y, width: max(0, right - x), height: max(0, bottom - y)))
            case .beginShadow?, .beginOpacity?, .beginScale?, .beginAnimation?, .beginTransition?:
                clips.append(clips[clips.count - 1])
            case .endEffect?:
                if clips.count > 1 { clips.removeLast() }
            default:
                break
            }
        }
        return regions
    }
}

/// A hit region where it is drawn.
private struct PlacedRegion {
    let item: DisplayListItem
    let region: HitRegion
    let clip: LayoutRect?

    /// Whether the pointer goes to it when pressed. The others wait for something else.
    var takesPresses: Bool {
        switch region.kind {
        case .scroll, .caret, .contextMenu, .hover, .scrollTarget: false
        default: true
        }
    }

    /// Whether `point` is on a part of the region that can be seen.
    func visible(_ point: LayoutPoint) -> Bool {
        func inside(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Bool {
            point.x >= x && point.x < x + width && point.y >= y && point.y < y + height
        }
        guard inside(item.frame.x, item.frame.y, item.size.width, item.size.height) else { return false }
        return clip.map { inside($0.origin.x, $0.origin.y, $0.width, $0.height) } ?? true
    }
}
