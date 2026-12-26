import AtomicGraph

/// A node drawn over the whole window, after everything else. It travels in the display list from the view that
/// presents it until the root draws it, so that no clip or effect around the presenter applies to it.
public final class WindowOverlay: Equatable, @unchecked Sendable {
    let draw: (_ source: LayoutRect, _ window: LayoutSize) -> [DisplayListItem]

    init(draw: @escaping (LayoutRect, LayoutSize) -> [DisplayListItem]) {
        self.draw = draw
    }

    public static func == (lhs: WindowOverlay, rhs: WindowOverlay) -> Bool {
        lhs === rhs
    }
}

extension Array where Element == DisplayListItem {
    /// The items with every overlay drawn at the end, filling `area`. An overlay inside another goes over it.
    func drawingOverlays(in area: LayoutSize) -> [DisplayListItem] {
        guard contains(where: { if case .overlay? = $0.content { true } else { false } }) else { return self }
        var drawn: [DisplayListItem] = []
        var overlays: [(WindowOverlay, LayoutRect)] = []
        func take(_ items: [DisplayListItem]) {
            for item in items {
                if case .overlay(let overlay)? = item.content {
                    overlays.append((overlay, LayoutRect(origin: item.frame, size: item.size)))
                } else {
                    drawn.append(item)
                }
            }
        }
        take(self)
        var next = 0
        while next < overlays.count {
            let (overlay, source) = overlays[next]
            take(overlay.draw(source, area))
            next += 1
        }
        return drawn
    }
}

/// Takes its content out of the layout and draws it over the window.
public struct _WindowOverlayModifier: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_WindowOverlayModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var overlayInputs = inputs
        overlayInputs.isInScrollView = false
        var outputs = body(_Graph(), overlayInputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let identity = displayIdentity(UInt64(value.id.rawValue))
            return LayoutEngineBox(measure: { _ in .zero }, draw: { frame in
                [DisplayListItem(
                    frame: frame.origin, size: .zero, version: DisplayVersion(value: 1), identity: identity,
                    payload: 4, content: .overlay(WindowOverlay { _, area in child.items(in: LayoutRect(size: area)) }))]
            })
        }
        return outputs
    }
}

/// Adds an overlay whose position depends on the source frame and the available window space.
@_spi(Host) public struct _AnchoredWindowOverlay<Panel: View, Backdrop: View>: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    let panel: Panel?
    let backdrop: Backdrop
    let position: (LayoutRect, LayoutSize, LayoutSize) -> LayoutPoint
    let chrome: ((LayoutRect, LayoutRect, LayoutSize) -> [DisplayListItem])?

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        var overlayInputs = inputs.arranged(nil)
        overlayInputs.isInScrollView = false
        let panel = Optional<Panel>._makeView(view: modifier[\.panel], inputs: overlayInputs)
        let backdrop = Backdrop._makeView(view: modifier[\.backdrop], inputs: overlayInputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { source in
            guard value.value.panel != nil else { return source }
            let front = childEngine(panel[LayoutOutputKey.self])
            let back = childEngine(backdrop[LayoutOutputKey.self])
            let place = value.value.position
            let drawChrome = value.value.chrome
            let id = displayIdentity(value.id)
            return source.redrawing { frame in
                let overlay = WindowOverlay { anchor, area in
                    let size = front.size(.unspecified)
                    let origin = place(anchor, size, area)
                    let panelRect = LayoutRect(origin: origin, size: size)
                    let chromeItems = drawChrome?(anchor, panelRect, area) ?? []
                    return back.items(in: LayoutRect(size: area)) + chromeItems + front.items(in: panelRect)
                }
                let marker = DisplayListItem(frame: frame.origin, size: frame.size, version: .init(value: 1),
                                             identity: id, payload: 4, content: .overlay(overlay))
                return source.items(in: frame) + [marker]
            }
        }
        return outputs
    }
}

/// Keeps the pointer and the keyboard from everything drawn before its view.
public struct _BarrierModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: () -> Void
    public var cancel: (() -> Void)?

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_BarrierModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            HitRegion(id: $1, kind: .barrier, action: $0.action, cancel: $0.cancel)
        }
        return outputs
    }
}

/// Runs something more after any button inside is pressed, as the buttons of an alert close it.
public struct _AfterPressModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: () -> Void

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_AfterPressModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let after = value.value.action
            return child.redrawing { frame in
                child.items(in: frame).map { item in
                    guard case .hitRegion(let region)? = item.content, region.kind == .press else { return item }
                    var item = item
                    item.content = .hitRegion(region.pressing(shortcut: region.shortcut) {
                        region.action()
                        after()
                    })
                    return item
                }
            }
        }
        return outputs
    }
}

/// Gives the buttons inside a shortcut. The first one drawn is the one it presses.
public struct _ShortcutModifier: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    public var shortcut: _KeyShortcut?

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ShortcutModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let shortcut = value.value.shortcut
            return child.redrawing { frame in
                child.items(in: frame).map { item in
                    // A shortcut set further in stays.
                    guard case .hitRegion(let region)? = item.content, region.kind == .press,
                          region.shortcut == nil else { return item }
                    var item = item
                    item.content = .hitRegion(region.pressing(shortcut: shortcut, action: region.action))
                    return item
                }
            }
        }
        return outputs
    }
}

nonisolated extension View {
    nonisolated public func _keyShortcut(_ shortcut: _KeyShortcut?) -> ModifiedContent<Self, _ShortcutModifier> {
        modifier(_ShortcutModifier(shortcut: shortcut))
    }

    nonisolated public func _windowOverlay() -> ModifiedContent<Self, _WindowOverlayModifier> {
        modifier(_WindowOverlayModifier())
    }

    /// Places a transient panel over the window and draws the backdrop underneath it.
    @_spi(Host) nonisolated public func _anchoredWindowOverlay<Panel: View, Backdrop: View>(
        panel: Panel?,
        backdrop: Backdrop,
        position: @escaping (LayoutRect, LayoutSize, LayoutSize) -> LayoutPoint,
        chrome: ((LayoutRect, LayoutRect, LayoutSize) -> [DisplayListItem])? = nil
    ) -> some View {
        modifier(_AnchoredWindowOverlay(panel: panel, backdrop: backdrop, position: position, chrome: chrome))
    }

    nonisolated public func _barrier(cancel: (() -> Void)? = nil, perform action: @escaping () -> Void)
        -> ModifiedContent<Self, _BarrierModifier> {
        modifier(_BarrierModifier(action: action, cancel: cancel))
    }

    nonisolated public func _afterPress(perform action: @escaping () -> Void) -> ModifiedContent<Self, _AfterPressModifier> {
        modifier(_AfterPressModifier(action: action))
    }
}
