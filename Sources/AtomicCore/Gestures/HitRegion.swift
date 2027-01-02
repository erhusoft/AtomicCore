import AtomicGraph
import AtomicRender

public enum _PointerCursor: Equatable, Sendable {
    case arrow, iBeam, pointingHand, resizeLeftRight, resizeUpDown, openHand, closedHand
    case verticalIBeam, crosshair, zoomIn, zoomOut, hidden
    case resizeLeft, resizeRight, resizeUp, resizeDown
    /// A picture made for the platform.
    case image(_PointerImage)
}

/// The picture of a pointer, as the platform makes it.
public final class _PointerImage: Equatable, @unchecked Sendable {
    public let make: @MainActor () -> AnyObject?
    @MainActor public private(set) lazy var cursor: AnyObject? = make()

    public init(make: @escaping @MainActor () -> AnyObject?) { self.make = make }

    public static func == (one: _PointerImage, other: _PointerImage) -> Bool { one === other }
}

/// An area of the drawing that answers to the pointer. It travels in the display list, so it is laid out, moved and
/// removed together with what is seen.
public final class HitRegion: Equatable, @unchecked Sendable {
    /// What has to happen over the region for its action to run.
    public enum Kind: Equatable, Sendable {
        /// Press and release inside, however long it takes, as a button does.
        case press
        /// This many quick taps.
        case tap(count: Int)
        /// A press held for a duration without moving beyond the allowed distance.
        case longPress(duration: Double, distance: Double)
        /// The pointer is followed from the press to the release, wherever it goes.
        case drag
        /// Takes the keyboard when pressed.
        case textInput
        /// Moves its content when the wheel or the trackpad scrolls over it.
        case scroll
        /// One of the choices of a selection control, chosen by pressing it.
        case option
        /// Hides what was drawn before from the pointer and the keyboard. Pressing it runs its action.
        case barrier
        /// The characters of a text input, which follow the pointer that gave the input the keyboard.
        case cursor(_PointerCursor)
        case recognizedGesture
        case caret
        /// The menu that a secondary click opens.
        case contextMenu
        /// Hears of the pointer being over it, without being pressed.
        case hover
        /// Where `scrollTo` can take a scroll view.
        case scrollTarget
        /// Takes the keyboard when it or a view inside is pressed, or when Tab reaches it. A `scopeEnd` region with
        /// the same id closes the views inside.
        case focusable
        /// Hears the keys that reach the view with the keyboard inside it, until a `scopeEnd` with the same id.
        case keyInput
        /// Whether the views inside answer to the click that brings their window to the front, until a `scopeEnd`.
        case windowActivation(Bool)
        /// Closes the region with the same id: what is between both is inside of it.
        case scopeEnd
        /// Where the views inside answer to the pointer, whatever they draw, until a `scopeEnd` with the same id.
        case contentShape
        /// Where a view would hear the pointer if it was enabled, until a `scopeEnd` with the same id.
        case disabled
        /// Shows its text, kept as the tag, while the pointer rests on it.
        case help
        /// Starts a drag of what it makes when the pointer is pressed on it and moved.
        case dragSource
        /// Something that is dragged with the row of a list it is in, and not by itself, or what is seen of the row.
        case dragPart
        /// Takes what is dropped on it, when it accepts it.
        case dropTarget
    }

    /// How a gesture competes with the gestures of the views inside its view.
    public enum Priority: Equatable, Sendable {
        /// The front one wins: a view inside takes the press before the view around it.
        case normal
        /// Wins over the gestures of the views inside (`highPriorityGesture`).
        case high
        /// Runs together with the gesture that wins, as well as on its own (`simultaneousGesture`).
        case simultaneous
    }

    /// Identifies the view that owns the region across renders.
    public let id: UInt64
    /// How it competes with the regions of the views inside its view.
    let priority: Priority
    public let kind: Kind
    let action: () -> Void
    /// Whether the pointer is being held over a button.
    let pressing: (Bool) -> Void
    /// Where the pointer is, relative to the region, and the size of the region.
    let drag: (LayoutPoint, LayoutSize) -> Void
    let gestureFactory: GestureFactory?
    let virtualScrollTarget: ((AnyHashable) -> LayoutRect?)?
    /// For the views that a lazy stack left out, whether one of their regions, given its `id`, takes the keyboard.
    let hidesKeyboardOwner: ((UInt64) -> Bool)?
    let dragStart: ((LayoutPoint, LayoutSize) -> Void)?
    let usesDragTranslation: Bool
    let focus: (Bool) -> Void
    let input: (TextInputEvent) -> Void
    /// Scrolls by the movement of the content, and returns whether it could.
    let scroll: (Double, Double) -> Bool
    let wheel: ((Double, Double, _ScrollWheelPhase) -> Bool)?
    /// Pulls its content past its ends, at a time: `nil` when it does not scroll that way, and `false` when it does but
    /// stops at its ends.
    var overscroll: ((Double, Double, _ScrollWheelPhase, Double) -> Bool?)?
    /// Whether its content is past its ends, so that the trackpad is for it.
    var holdsWheel: () -> Bool = { false }
    /// Hears each movement of the wheel or the trackpad that it took, and when.
    var followWheel: (Double, Double, _ScrollWheelPhase, Double) -> Void = { _, _, _, _ in }
    /// Hears whether the keyboard is inside the view, whichever view there has it.
    var focusWithin: ((Bool) -> Void)?
    /// Whether a scroll view is on its way to where it was asked to go.
    var isMoving: () -> Bool = { false }
    /// The room at the edges of a scroll view that is behind something else.
    var covered = LayoutInsets.zero
    /// The scroll offset of a `.scroll` region, used by `DisplayListAnimator` to avoid animating scroll translation.
    var scrollPosition: LayoutPoint?
    /// What the view is in the menu it is in.
    var menuItem: MenuItemMark?
    /// Whether it is only where its view draws something, and not anywhere in its frame.
    var isPressedOnContent = false
    /// Whether the pointer that is only over it goes through it, to what is behind: a disabled view does not hear it.
    var letsPointerThrough = false
    /// Whether it runs its action again and again while it is held.
    var repeats = false
    /// Whether it is a control, which takes the click that brings its window to the front too.
    var isControl = false
    /// Whether it follows the pointer in a loop of its own, as the Mac's slider does: a release that is already
    /// waiting when it is pressed is taken before the views are updated.
    var tracksPointer = false
    /// The value an option stands for.
    let tag: AnyHashable?
    /// Where the pointer pressed, with the count of quick clicks, or zero while it is dragged.
    let caret: (LayoutPoint, Int) -> Void
    /// The selected characters of a text input, or `nil` when there is nothing to copy.
    let selection: () -> String?
    /// Selects what a text input holds, when the keyboard reaches it without the pointer, as the Mac's
    /// fields select all when Tab brings them the keyboard.
    let selectsAll: (() -> Void)?
    let isReadOnly: Bool
    /// The keys that run the action.
    let shortcut: _KeyShortcut?
    /// Whether it is the button that cancels what is presented.
    let isCancel: Bool
    /// What Escape does to a barrier, if anything.
    let cancel: (() -> Void)?
    /// Whether a text input does something of its own with Return.
    let takesReturn: Bool
    /// The entries of a context menu or a submenu, as they are now.
    let menu: () -> [_MenuEntry]
    /// Where the pointer is over the region, or `nil` when it has left, and whether it just came or went.
    let hover: (LayoutPoint?, _ changed: Bool) -> Void
    var hoverSpace = CoordinateSpace.local
    /// Whether the state tied to a text input asks for the keyboard, or `nil` when there is none.
    let wantsFocus: Bool?
    let sharedFocus: SharedFocusRequest?
    /// Hears a key, and returns whether it took it.
    let keyInput: (_KeyInput) -> Bool
    /// What a drag from it carries, or `nil` when there is nothing to drag.
    let dragPayload: () -> _DragPayload?
    /// What is seen of a drag from it instead of its view, if anything, and the environment it is in.
    var dragPreview: () -> (view: AnyView, environment: EnvironmentValues)? = { nil }
    /// The row of a list that a drag source is, or that a part is what is seen of.
    var dragRow: _DragRow?
    /// What a drop target does with what is dragged over it.
    let dropTarget: _DropTarget?
    /// For a tap, the ways it can end, the one it prefers first. Empty for one that ends after its count with `action`.
    let taps: [_TapAlternative]

    /// The ways a tap can end, the one it prefers first.
    var tapAlternatives: [_TapAlternative] {
        guard taps.isEmpty else { return taps }
        guard case let .tap(count) = kind else { return [] }
        return [_TapAlternative(count: count, fire: action)]
    }

    init(
        id: UInt64,
        kind: Kind,
        action: @escaping () -> Void = {},
        pressing: @escaping (Bool) -> Void = { _ in },
        drag: @escaping (LayoutPoint, LayoutSize) -> Void = { _, _ in },
        gestureFactory: GestureFactory? = nil,
        virtualScrollTarget: ((AnyHashable) -> LayoutRect?)? = nil,
        hidesKeyboardOwner: ((UInt64) -> Bool)? = nil,
        dragStart: ((LayoutPoint, LayoutSize) -> Void)? = nil,
        usesDragTranslation: Bool = false,
        focus: @escaping (Bool) -> Void = { _ in },
        input: @escaping (TextInputEvent) -> Void = { _ in },
        wantsFocus: Bool? = nil,
        sharedFocus: SharedFocusRequest? = nil,
        scroll: @escaping (Double, Double) -> Bool = { _, _ in false },
        wheel: ((Double, Double, _ScrollWheelPhase) -> Bool)? = nil,
        tag: AnyHashable? = nil,
        caret: @escaping (LayoutPoint, Int) -> Void = { _, _ in },
        selection: @escaping () -> String? = { nil },
        selectsAll: (() -> Void)? = nil,
        isReadOnly: Bool = false,
        shortcut: _KeyShortcut? = nil,
        isCancel: Bool = false,
        cancel: (() -> Void)? = nil,
        takesReturn: Bool = false,
        menu: @escaping () -> [_MenuEntry] = { [] },
        hover: @escaping (LayoutPoint?, Bool) -> Void = { _, _ in },
        hoverSpace: CoordinateSpace = .local,
        keyInput: @escaping (_KeyInput) -> Bool = { _ in false },
        dragPayload: @escaping () -> _DragPayload? = { nil },
        dropTarget: _DropTarget? = nil,
        taps: [_TapAlternative] = [],
        priority: Priority = .normal
    ) {
        self.taps = taps
        self.dragPayload = dragPayload
        self.dropTarget = dropTarget
        self.keyInput = keyInput
        self.priority = priority
        self.hover = hover
        self.hoverSpace = hoverSpace
        self.menu = menu
        self.shortcut = shortcut
        self.isCancel = isCancel
        self.cancel = cancel
        self.takesReturn = takesReturn
        self.caret = caret
        self.selection = selection
        self.selectsAll = selectsAll
        self.isReadOnly = isReadOnly
        self.scroll = scroll
        self.wheel = wheel
        self.tag = tag
        self.wantsFocus = wantsFocus
        self.sharedFocus = sharedFocus
        self.id = id
        self.kind = kind
        self.action = action
        self.pressing = pressing
        self.drag = drag
        self.dragStart = dragStart
        self.usesDragTranslation = usesDragTranslation
        self.gestureFactory = gestureFactory
        self.virtualScrollTarget = virtualScrollTarget
        self.hidesKeyboardOwner = hidesKeyboardOwner
        self.focus = focus
        self.input = input
    }

    /// The same button, doing `action` or taking `shortcut`.
    func pressing(shortcut: _KeyShortcut?, action: @escaping () -> Void) -> HitRegion {
        let button = HitRegion(id: id, kind: kind, action: action, pressing: pressing, shortcut: shortcut, isCancel: isCancel)
        button.menuItem = menuItem
        return button
    }

    public static func == (lhs: HitRegion, rhs: HitRegion) -> Bool {
        lhs === rhs
    }
}

/// A key with modifiers that presses a control.
public struct _KeyShortcut: Equatable, Sendable {
    public let key: Character
    public let modifiers: EventModifiers

    public init(_ key: Character, modifiers: EventModifiers) {
        // Shift gives the capital of a letter.
        self.key = key.lowercased().first ?? key
        self.modifiers = modifiers.intersection([.command, .shift, .option, .control])
    }

    /// Return, without modifiers.
    static let accept = _KeyShortcut("\r", modifiers: [])
    /// Escape, without modifiers.
    static let cancel = _KeyShortcut("\u{1b}", modifiers: [])
}

/// A key pressed, repeated or released, as the views around the one with the keyboard hear it.
public struct _KeyInput: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case down
        case `repeat`
        case up
    }

    /// The key, without the modifiers: the arrows and other special keys are characters of the private use area.
    public var key: Character
    /// What the key types, with the modifiers.
    public var characters: String
    public var modifiers: EventModifiers
    public var phase: Phase

    public init(key: Character, characters: String, modifiers: EventModifiers, phase: Phase) {
        self.key = key
        self.characters = characters
        self.modifiers = modifiers
        self.phase = phase
    }
}

/// What the keyboard asks of the view that has it.
public enum TextInputEvent: Equatable, Sendable {
    case insert(String)
    case paste(String)
    case deleteBackward
    /// Deletes what lies between the cursor and where `movement` would take it.
    case delete(TextMovement)
    case move(TextMovement, extending: Bool)
    case selectAll
    /// Return was pressed.
    case submit
    case focusNext
    case focusPrevious
    case undo
    case redo
}

/// Where the cursor of a text input can be taken.
public enum TextMovement: Equatable, Sendable {
    case left
    case right
    case wordLeft
    case wordRight
    /// The start of the line.
    case start
    case end
    case up
    case down
    case documentStart
    case documentEnd
}

extension HitRegion {
    /// Whether the pointer goes to it when pressed. The others wait for something else.
    var takesPresses: Bool {
        switch kind {
        case .recognizedGesture: gestureFactory?.inputs.takesPointer == true
        case .cursor, .scroll, .caret, .contextMenu, .hover, .scrollTarget, .keyInput, .windowActivation, .scopeEnd, .contentShape,
             .disabled, .help, .dropTarget, .dragPart: false
        default: true
        }
    }

    /// Whether it matters what is inside of it, and a `scopeEnd` follows it.
    var isClosed: Bool {
        switch kind {
        case .recognizedGesture, .contextMenu, .hover, .keyInput, .windowActivation, .disabled, .dragPart: true
        default: takesPresses
        }
    }

    /// Whether the views inside look for it around them.
    var isScope: Bool {
        switch kind {
        case .focusable, .keyInput, .windowActivation: true
        default: false
        }
    }

    /// Whether a `scopeEnd` follows it though nothing is inside. A content shape without one would go on being the shape of
    /// all that is drawn after it.
    var needsEnd: Bool { isScope || kind == .contentShape }

    /// Whether it is only where its view draws something, as gestures are, and not anywhere in its frame.
    var needsContent: Bool {
        switch kind {
        case .tap, .longPress, .recognizedGesture, .contextMenu, .focusable, .dragSource: true
        default: isPressedOnContent
        }
    }
}

/// `items` inside of `region`, which is where its view is.
func inside(_ region: DisplayListItem, _ items: [DisplayListItem]) -> [DisplayListItem] {
    guard case .hitRegion(let hit)? = region.content, !items.isEmpty || hit.needsEnd else { return [region] + items }
    var all: [DisplayListItem] = []
    all.reserveCapacity(items.count + 2)
    all.append(region)
    all += items
    all.append(hitItem(HitRegion(id: hit.id, kind: .scopeEnd), frame: LayoutRect(origin: region.frame, size: region.size),
                       identity: region.identity))
    return all
}

/// The item that puts `region` over `frame`.
func hitItem(_ region: HitRegion, frame: LayoutRect, identity: UInt32) -> DisplayListItem {
    DisplayListItem(
        frame: frame.origin,
        size: frame.size,
        version: DisplayVersion(value: 1),
        identity: identity,
        payload: 4,
        content: .hitRegion(region))
}

/// Gives a view a hit region the size of its frame. It goes behind the view's own items, so that the regions of the
/// views inside are found first.
func addHitRegion<Value>(
    _ outputs: inout ViewOutputs,
    inputs: ViewInputs,
    source: Attribute<Value>,
    environment: Attribute<EnvironmentValues>,
    accessibility: ((Value, HitRegion, _ isEnabled: Bool) -> _AccessibilityScope?)? = nil,
    region: @escaping (Value, _ identity: UInt64) -> HitRegion?
) {
    wrapNode(&outputs, in: inputs) { child in
        let identity = UInt64(source.id.rawValue)
        guard let hit = region(source.value, identity) else { return child.redrawing { child.items(in: $0) } }
        let scope = accessibility?(source.value, hit, environment.value.isEnabled)
        func described(_ items: [DisplayListItem], in frame: LayoutRect) -> [DisplayListItem] {
            scope.map { items.described(by: $0, in: frame) } ?? items
        }
        // A disabled view does not hear the pointer either, which goes on to what is behind, as in SwiftUI of macOS 15.8.3
        // [O: AtomicUI/Probes, `hits`].
        if !environment.value.isEnabled, hit.kind == .hover {
            let disabled = HitRegion(id: identity, kind: .disabled)
            disabled.letsPointerThrough = true
            let unplaced = hitItem(disabled, frame: LayoutRect(size: .zero), identity: displayIdentity(identity))
            return child.redrawing { described(inside(unplaced.placed(in: $0), child.items(in: $0)), in: $0) }
        }
        guard environment.value.isEnabled else {
            // Each control says how it looks when it is disabled: a style of the app may want nothing to change.
            guard hit.takesPresses else { return child.redrawing { described(child.items(in: $0), in: $0) } }
            let disabled = HitRegion(id: identity, kind: .disabled)
            disabled.isPressedOnContent = hit.needsContent
            let unplaced = hitItem(disabled, frame: LayoutRect(size: .zero), identity: displayIdentity(identity))
            return child.redrawing { described(inside(unplaced.placed(in: $0), child.items(in: $0)), in: $0) }
        }
        let unplaced = hitItem(hit, frame: LayoutRect(size: .zero), identity: displayIdentity(identity))
        return child.redrawing { frame in
            var item = unplaced.placed(in: frame)
            if hit.gestureFactory != nil || hit.hoverSpace != .local { item.gestureCoordinateSpaces = DrawingCoordinateSpaces.current }
            for shape in child.contentHitShapes {
                item.contentHitShapes.append(ContentHitShape(modifier: shape, frame: frame, relativeTo: item.frame))
            }
            let items = child.items(in: frame)
            return described(hit.isClosed ? inside(item, items) : [item] + items, in: frame)
        }
    }
}

/// The modifier with which controls mark the area that activates them.
public struct _PressModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: () -> Void
    /// Whether it cancels what is presented, so that Escape presses it there.
    public var isCancel: Bool
    /// Hears whether the pointer is being held over the view.
    public var pressing: (Bool) -> Void
    /// Whether it is a button for assistive technologies.
    public var isButton: Bool
    /// Whether only what the view draws is pressed, and not anywhere in its frame.
    public var isOnContent: Bool
    /// Whether it runs its action again and again while it is held.
    public var repeats = false

    public init(action: @escaping () -> Void, isCancel: Bool = false, isButton: Bool = true, isOnContent: Bool = false,
                pressing: @escaping (Bool) -> Void = { _ in }) {
        self.action = action
        self.isOnContent = isOnContent
        self.isCancel = isCancel
        self.isButton = isButton
        self.pressing = pressing
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PressModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment,
                     accessibility: { $0.isButton ? .press($1, isEnabled: $2) : nil }) {
            let region = HitRegion(id: $1, kind: .press, action: $0.action, pressing: $0.pressing, isCancel: $0.isCancel)
            region.isPressedOnContent = $0.isOnContent
            region.repeats = $0.repeats
            region.isControl = $0.isButton
            return region
        }
        return outputs
    }
}

/// The modifier with which a view has a menu on a secondary click.
public struct _ContextMenuModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var source: _MenuSource

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ContextMenuModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let environment = inputs.base.environment
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: environment,
                     accessibility: { modifier, region, isEnabled in
            guard isEnabled, let present = environment.value._actionMenuPresenter else { return nil }
            var details = _AccessibilityDetails()
            details.actions = [_AccessibilityAction(.showMenu) { present(modifier.source.entries()) }]
            return _AccessibilityScope(identity: displayIdentity(region.id), details: details)
        }) {
            let source = $0.source
            return HitRegion(id: $1, kind: .contextMenu, menu: { source.entries() })
        }
        return outputs
    }
}

/// The modifier with which a view hears of the pointer being over it.
public struct _HoverModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: (LayoutPoint?, _ changed: Bool) -> Void
    /// What the places are measured from.
    public var coordinateSpace = CoordinateSpace.local

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_HoverModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            HitRegion(id: $1, kind: .hover, hover: $0.action, hoverSpace: $0.coordinateSpace)
        }
        return outputs
    }
}

/// The modifier with which a view takes the keyboard.
public struct _TextInputModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var focus: (Bool) -> Void
    public var input: (TextInputEvent) -> Void
    public var selection: () -> String?
    /// Whether Return is typed into the input, as in a text of several lines, rather than submitting it.
    public var takesReturn: Bool
    /// Selects what the input holds when the keyboard reaches it without the pointer.
    public var selectsAll: (() -> Void)?
    /// What the input is for assistive technologies, which are told of what is inside when it says nothing.
    @_spi(Host) public var accessibility: _AccessibilityDetails?

    public init(focus: @escaping (Bool) -> Void, input: @escaping (TextInputEvent) -> Void,
                selection: @escaping () -> String? = { nil }, takesReturn: Bool = false,
                selectsAll: (() -> Void)? = nil) {
        self.takesReturn = takesReturn
        self.selection = selection
        self.focus = focus
        self.input = input
        self.selectsAll = selectsAll
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_TextInputModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let environment = inputs.base.environment
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: environment,
                     accessibility: { modifier, region, isEnabled in
            guard var details = modifier.accessibility else { return nil }
            if isEnabled { details.keyboardRegion = region.id } else {
                details.isDisabled = true
                details.setValue = nil
            }
            return _AccessibilityScope(identity: displayIdentity(region.id), details: details, children: .replaced)
        }) {
            let values = environment.value
            let request = values.focusRequest
            let submit = values.submitHandler, trigger = values._submitTrigger
            let modifier = $0
            return HitRegion(
                id: $1,
                kind: .textInput,
                focus: { focused in
                    request?.set(focused)
                    modifier.focus(focused)
                },
                input: { event in
                    // A field takes what was typed in it before anyone hears that it was submitted.
                    modifier.input(event)
                    if event == .submit, let submit, !modifier.takesReturn { submit.run(trigger) }
                },
                wantsFocus: request?.get(),
                sharedFocus: request?.shared,
                selection: modifier.selection,
                selectsAll: modifier.selectsAll,
                takesReturn: modifier.takesReturn || submit != nil)
        }
        return outputs
    }
}

/// The track and thumb of a slider, which reports the fraction of the track that is pointed at.
public struct _SliderTrack: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var fraction: Double
    public var onChange: (Double) -> Void
    /// Hears when the pointer takes the thumb and when it lets it go.
    public var onEditingChanged: (Bool) -> Void = { _ in }
    /// The platform's own slider, drawn in place of the track's shapes.
    public var native: RenderControl?
    /// The height of the track, and the width of its thumb, which the pointer moves the middle of.
    public var height: Double
    public var thumb: Double

    public init(fraction: Double, onChange: @escaping (Double) -> Void) {
        self.fraction = fraction
        self.onChange = onChange
        self.native = nil
        self.height = 20
        self.thumb = 16
    }

    /// A track drawn as `native`, the platform's slider, `height` tall with a thumb `thumb` wide.
    public init(fraction: Double, native: RenderControl, height: Double, thumb: Double,
                onChange: @escaping (Double) -> Void) {
        self.fraction = fraction
        self.onChange = onChange
        self.native = native
        self.height = height
        self.thumb = thumb
    }

    public var body: Never {
        fatalError("_SliderTrack.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(view: _GraphValue<_SliderTrack>, inputs: _ViewInputs) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let track = source.value
            let thumb = track.thumb, height = track.height
            let values = environment.value
            let enabled = values.isEnabled
            let palette = _ControlPalette(values.colorScheme)
            let identity = UInt64(source.id.rawValue)
            let region = HitRegion(id: identity, kind: .drag, pressing: { track.onEditingChanged($0) }, drag: { point, size in
                let travel = max(1, size.width - thumb)
                track.onChange(min(1, max(0, (point.x - thumb / 2) / travel)))
            })
            region.isControl = true
            region.tracksPointer = true
            let fraction = track.fraction.isFinite ? min(1, max(0, track.fraction)) : 0
            return LayoutEngineBox(
                measure: { proposal in
                    let width = proposal.width ?? 0
                    return LayoutSize(width: width, height: height)
                },
                draw: { frame in
                    let small = displayIdentity(identity)
                    let knob = frame.origin.x + (frame.width - thumb) * fraction
                    let top = frame.origin.y + (height - thumb) / 2
                    let line = frame.origin.y + (height - 4) / 2
                    func item(_ x: Double, _ y: Double, _ width: Double, _ height: Double,
                              _ content: DisplayListContent) -> DisplayListItem {
                        DisplayListItem(
                            frame: LayoutPoint(x: x, y: y), size: LayoutSize(width: width, height: height),
                            version: DisplayVersion(value: 1), identity: small, payload: 4, content: content)
                    }
                    if track.native != nil, values._isInToolbar {
                        let look = _ToolbarLook(values), fade = enabled ? 1 : disabledOpacity
                        func shade(_ opacity: Double) -> (Double, Double) { (look.isDark ? 1 : 0, opacity * fade) }
                        let (white, filled) = shade(0.35), (_, empty) = shade(0.09), (_, ring) = shade(0.31)
                        let start = Double(frame.minX) + 2, end = Double(frame.maxX) - 2, right = knob + thumb
                        let drawn = [
                            item(start, line, max(0, knob - start), 4, .capsule(colorRed: white, colorGreen: white, colorBlue: white, colorAlpha: filled)),
                            item(right, line, max(0, end - right), 4, .capsule(colorRed: white, colorGreen: white, colorBlue: white, colorAlpha: empty)),
                            item(knob + 0.5, top + 0.5, thumb - 1, thumb - 1, .strokeEllipse(
                                colorRed: white, colorGreen: white, colorBlue: white, colorAlpha: ring, lineWidth: 1)),
                        ]
                        return enabled ? [hitItem(region, frame: frame, identity: small)] + drawn : drawn.passingThrough
                    }
                    if var native = track.native {
                        native.value = fraction
                        let control = item(frame.origin.x, frame.origin.y, frame.width, height,
                                           .control(native.resolved(in: values)))
                        return enabled ? [hitItem(region, frame: frame, identity: small), control] : [control].passingThrough
                    }
                    let drawn = [
                        item(frame.origin.x, line, knob + thumb / 2 - frame.origin.x, 4,
                             .capsule(colorRed: 0, colorGreen: 0.48, colorBlue: 1, colorAlpha: 1)),
                        item(knob + thumb / 2, line, frame.origin.x + frame.width - knob - thumb / 2, 4,
                             .capsule(colorRed: palette.emptyTrack.red, colorGreen: palette.emptyTrack.green, colorBlue: palette.emptyTrack.blue, colorAlpha: palette.emptyTrack.opacity)),
                        item(knob, top, thumb, thumb, .ellipse(colorRed: 1, colorGreen: 1, colorBlue: 1, colorAlpha: 1)),
                        item(knob, top, thumb, thumb, .strokeEllipse(
                            colorRed: 0.75, colorGreen: 0.75, colorBlue: 0.75, colorAlpha: 1, lineWidth: 1)),
                    ]
                    guard enabled else { return drawn.faded(by: disabledOpacity).passingThrough }
                    return [hitItem(region, frame: frame, identity: small)] + drawn
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_SliderTrack>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private extension Array where Element == DisplayListItem {
    /// A disabled slider lets presses through to what is behind, as in SwiftUI of macOS 15.8.3, where a disabled button
    /// does not [O: AtomicUI/Probes, `hits`].
    var passingThrough: [DisplayListItem] {
        map { item in
            var item = item
            item.allowsHitTesting = false
            return item
        }
    }
}

extension ModifiedContent where Modifier == _TextInputModifier {
    /// Says what the input is to assistive technologies.
    @_spi(Host) public func _accessible(as details: _AccessibilityDetails) -> Self {
        var input = self
        input.modifier.accessibility = details
        return input
    }
}

nonisolated extension View {
    /// Gives this view the keyboard when it is pressed. Text fields are built on it.
    nonisolated public func _onTextInput(
        focus: @escaping (Bool) -> Void,
        input: @escaping (TextInputEvent) -> Void,
        selection: @escaping () -> String? = { nil },
        takesReturn: Bool = false,
        selectsAll: (() -> Void)? = nil
    ) -> ModifiedContent<Self, _TextInputModifier> {
        modifier(_TextInputModifier(focus: focus, input: input, selection: selection, takesReturn: takesReturn,
                                    selectsAll: selectsAll))
    }

    /// Tells `action` where the pointer is while it is over this view, and `nil` once when it leaves.
    nonisolated public func _onHover(in coordinateSpace: CoordinateSpace = .local,
                                     perform action: @escaping (LayoutPoint?, _ changed: Bool) -> Void)
        -> ModifiedContent<Self, _HoverModifier> {
        modifier(_HoverModifier(action: action, coordinateSpace: coordinateSpace))
    }

    /// Opens the items of `source` on a secondary click on this view. `_menuSource` fills it.
    nonisolated public func _contextMenu(_ source: _MenuSource) -> ModifiedContent<Self, _ContextMenuModifier> {
        modifier(_ContextMenuModifier(source: source))
    }

    /// Runs `action` when the pointer is pressed and released on this view. Controls are built on it.
    nonisolated public func _onPress(
        isCancel: Bool = false,
        isButton: Bool = true,
        isOnContent: Bool = false,
        repeats: Bool = false,
        pressing: @escaping (Bool) -> Void = { _ in },
        perform action: @escaping () -> Void
    ) -> ModifiedContent<Self, _PressModifier> {
        var press = _PressModifier(action: action, isCancel: isCancel, isButton: isButton, isOnContent: isOnContent, pressing: pressing)
        press.repeats = repeats
        return modifier(press)
    }

    /// Calls `action` with the local pointer position and view size on press, drag, and release.
    nonisolated public func _onPointerDrag(
        perform action: @escaping (LayoutPoint, LayoutSize) -> Void
    ) -> ModifiedContent<Self, _PointerDragModifier> {
        modifier(_PointerDragModifier(action: action))
    }
}

nonisolated extension View {
    /// Separates the initial press from the drag updates and final release.
    nonisolated public func _onPointerDrag(
        onStart: @escaping (LayoutPoint, LayoutSize) -> Void,
        perform action: @escaping (LayoutPoint, LayoutSize) -> Void
    ) -> ModifiedContent<Self, _PointerDragModifier> {
        modifier(_PointerDragModifier(action: action, onStart: onStart))
    }

    /// Reports displacement in the hit region's coordinate system at the start of the drag.
    nonisolated public func _onPointerDrag(
        onStart: @escaping () -> Void,
        onTranslation: @escaping (LayoutPoint) -> Void
    ) -> ModifiedContent<Self, _PointerDragModifier> {
        modifier(_PointerDragModifier(action: { translation, _ in onTranslation(translation) },
                                      onStart: { _, _ in onStart() }, usesTranslation: true))
    }

    /// Reports displacement as above, and when the pointer is let go.
    nonisolated public func _onPointerDrag(
        onStart: @escaping () -> Void,
        onTranslation: @escaping (LayoutPoint) -> Void,
        onEnd: @escaping () -> Void
    ) -> ModifiedContent<Self, _PointerDragModifier> {
        modifier(_PointerDragModifier(action: { translation, _ in onTranslation(translation) },
                                      onStart: { _, _ in onStart() }, usesTranslation: true, onEnd: onEnd))
    }
}

/// A modifier that registers a `HitRegion` of kind `.drag` over its content.
public struct _PointerDragModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: (LayoutPoint, LayoutSize) -> Void
    var onStart: ((LayoutPoint, LayoutSize) -> Void)? = nil
    var usesTranslation = false
    var onEnd: (() -> Void)? = nil

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PointerDragModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            let onEnd = $0.onEnd
            return HitRegion(id: $1, kind: .drag, pressing: { if !$0 { onEnd?() } }, drag: $0.action,
                             dragStart: $0.onStart, usesDragTranslation: $0.usesTranslation)
        }
        return outputs
    }
}

/// Puts `region` before the items of a view and a `scopeEnd` region with the same id after them, so the host can tell
/// which regions are inside. A disabled view has none.
private func addScopedRegion<Value>(
    _ outputs: inout ViewOutputs,
    inputs: ViewInputs,
    source: Attribute<Value>,
    environment: Attribute<EnvironmentValues>,
    region: @escaping (Value, _ identity: UInt64) -> HitRegion?
) {
    wrapNode(&outputs, in: inputs) { child in
        let identity = UInt64(source.id.rawValue)
        guard environment.value.isEnabled, let start = region(source.value, identity) else {
            return child.redrawing { child.items(in: $0) }
        }
        return child.redrawing { frame in
            inside(hitItem(start, frame: frame, identity: displayIdentity(identity)), child.items(in: frame))
        }
    }
}

/// The modifier with which a view that is not a text input takes the keyboard.
public struct _FocusableModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var isFocusable: Bool
    public var focus: (Bool) -> Void

    public init(isFocusable: Bool, focus: @escaping (Bool) -> Void) {
        self.isFocusable = isFocusable
        self.focus = focus
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_FocusableModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let environment = inputs.base.environment
        addScopedRegion(&outputs, inputs: inputs, source: modifier.value, environment: environment) {
            guard $0.isFocusable else { return nil }
            let request = environment.value.focusRequest
            let modifier = $0
            return HitRegion(
                id: $1, kind: .focusable,
                focus: { focused in
                    request?.set(focused)
                    modifier.focus(focused)
                },
                wantsFocus: request?.get(),
                sharedFocus: request?.shared)
        }
        return outputs
    }
}

/// The modifier with which a view hears the keys of the view with the keyboard inside it.
public struct _KeyInputModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var handler: (_KeyInput) -> Bool
    var focusWithin: ((Bool) -> Void)?

    public init(handler: @escaping (_KeyInput) -> Bool) {
        self.init(handler: handler, focusWithin: nil)
    }

    init(handler: @escaping (_KeyInput) -> Bool, focusWithin: ((Bool) -> Void)?) {
        self.handler = handler
        self.focusWithin = focusWithin
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_KeyInputModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addScopedRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            let region = HitRegion(id: $1, kind: .keyInput, keyInput: $0.handler)
            region.focusWithin = $0.focusWithin
            return region
        }
        return outputs
    }
}

private struct _WindowActivationModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let allows: Bool?

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addScopedRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            // Without a value of its own it does what the views around say.
            HitRegion(id: $1, kind: $0.allows.map { .windowActivation($0) } ?? .keyInput)
        }
        return outputs
    }
}

nonisolated extension View {
    /// Says whether the views inside answer to the click that brings their window to the front, which otherwise only
    /// does that (`SwiftUI.View.allowsWindowActivationEvents(_:)`).
    nonisolated public func allowsWindowActivationEvents(_ value: Bool? = true) -> some View {
        modifier(_WindowActivationModifier(allows: value))
    }
}

/// The modifier with which a view shows a text while the pointer rests on it.
public struct _HelpModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var text: String

    public init(text: String) {
        self.text = text
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_HelpModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let identity = UInt64(source.id.rawValue)
            let text = source.value.text
            // A disabled view still explains itself.
            guard !text.isEmpty else { return child.redrawing { child.items(in: $0) } }
            let region = HitRegion(id: identity, kind: .help, tag: text)
            var details = _AccessibilityDetails()
            details.hint = text
            let scope = _AccessibilityScope(identity: displayIdentity(identity), details: details)
            return child.redrawing { frame in
                ([hitItem(region, frame: frame, identity: displayIdentity(identity))] + child.items(in: frame))
                    .described(by: scope, in: frame)
            }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Lets this view take the keyboard when it or a view inside is pressed, or when Tab reaches it, and tells
    /// `focus` when it gains or loses it. Focusable views are built on it.
    nonisolated public func _focusable(_ isFocusable: Bool = true, focus: @escaping (Bool) -> Void)
        -> ModifiedContent<Self, _FocusableModifier> {
        modifier(_FocusableModifier(isFocusable: isFocusable, focus: focus))
    }

    /// Lets `handler` hear the keys of the view with the keyboard, when it is this view or one inside; it returns
    /// whether it took the key, or lets the views around hear it. Key press handlers are built on it.
    nonisolated public func _onKeyInput(_ handler: @escaping (_KeyInput) -> Bool)
        -> ModifiedContent<Self, _KeyInputModifier> {
        modifier(_KeyInputModifier(handler: handler))
    }

    /// Tells `action` when the keyboard comes to this view or one inside, and when it leaves.
    nonisolated public func _onFocusWithin(_ action: @escaping (Bool) -> Void) -> ModifiedContent<Self, _KeyInputModifier> {
        modifier(_KeyInputModifier(handler: { _ in false }, focusWithin: action))
    }

    /// Shows `text` while the pointer rests on this view; an empty text shows nothing.
    nonisolated public func _help(_ text: String) -> ModifiedContent<Self, _HelpModifier> {
        modifier(_HelpModifier(text: text))
    }
}

/// What is dragged. Core only carries it: the platform layer makes it and reads it.
public struct _DragPayload: @unchecked Sendable {
    public var items: [Any]

    public init(items: [Any]) {
        self.items = items
    }
}

/// A row of a list, which is dragged whole and with others.
public struct _DragRow {
    /// A row that goes in a drag.
    public struct Companion {
        public var id: AnyHashable
        /// What it carries besides what the views in it do.
        public var items: [Any]
        /// What the views in it would carry, for a row that is not on the screen.
        public var unseen: () -> [Any]

        public init(id: AnyHashable, items: [Any], unseen: @escaping () -> [Any]) {
            self.id = id
            self.items = items
            self.unseen = unseen
        }
    }

    public var id: AnyHashable
    /// The rows of a drag that begins in this one, in the order of the list.
    public var companions: () -> [Companion]

    public init(id: AnyHashable, companions: @escaping () -> [Companion]) {
        self.id = id
        self.companions = companions
    }
}

/// A drag that begins, for the platform to carry it on with what is seen of it.
@_spi(Host) public struct _DragSession {
    /// All that is dragged.
    public var payload: _DragPayload { _DragPayload(items: parts.flatMap(\.payload.items)) }
    /// The view that is dragged, or each of the rows.
    public let parts: [_DragPart]
    /// Whether it is of the rows of a list.
    public let isOfRows: Bool
}

/// Something that is dragged, with what is seen of it.
@_spi(Host) public struct _DragPart {
    public let payload: _DragPayload
    /// What the dragged view takes of the drawing.
    public let frame: LayoutRect
    /// What the view draws, without what is around it, and where it was laid out.
    public let items: [DisplayListItem]
    public let bounds: LayoutRect
    /// What is seen instead of the view, and the environment it is in.
    public let preview: (view: AnyView, environment: EnvironmentValues)?
}

/// What a drop target does with what is dragged over it.
public struct _DropTarget: @unchecked Sendable {
    /// The type identifiers it takes from other apps.
    public var types: [String]
    public var accepts: (_DragPayload) -> Bool
    /// Hears whether an accepted drag is over it.
    public var targeted: (Bool) -> Void
    /// Hears where an accepted drag is, from its corner.
    public var moved: (LayoutPoint) -> Void
    /// Takes the payload dropped at a point from its corner, and returns whether it did.
    public var perform: (_DragPayload, LayoutPoint) -> Bool

    public init(
        types: [String],
        accepts: @escaping (_DragPayload) -> Bool,
        targeted: @escaping (Bool) -> Void,
        moved: @escaping (LayoutPoint) -> Void,
        perform: @escaping (_DragPayload, LayoutPoint) -> Bool
    ) {
        self.types = types
        self.accepts = accepts
        self.targeted = targeted
        self.moved = moved
        self.perform = perform
    }
}

/// A drag from another app, as the platform layer passes it on.
public enum _DragEvent: @unchecked Sendable {
    case moved(_DragPayload, LayoutPoint)
    case exited
    case dropped(_DragPayload, LayoutPoint)
}

/// The modifier with which a view can be dragged.
public struct _DragSourceModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var payload: () -> _DragPayload?
    /// What follows the pointer instead of the view.
    public var preview: AnyView?
    /// Whether it is the row of a list around it that is dragged.
    public var isInRow = false

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_DragSourceModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let environment = WeakAttribute(inputs.base.environment)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            let region = HitRegion(id: $1, kind: $0.isInRow ? .dragPart : .dragSource, dragPayload: $0.payload)
            if let preview = $0.preview { region.dragPreview = { environment.attribute.map { (preview, $0.value) } } }
            return region
        }
        return outputs
    }
}

/// The modifier with which the row of a list can be dragged.
public struct _DragRowModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var row: _DragRow
    /// Whether it only says what is seen of the row, which is dragged by a view around.
    public var isPicture = false

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_DragRowModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            let region = HitRegion(id: $1, kind: $0.isPicture ? .dragPart : .dragSource)
            region.dragRow = $0.row
            return region
        }
        return outputs
    }
}

/// The modifier with which a view takes what is dropped on it.
public struct _DropTargetModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var target: _DropTarget

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_DropTargetModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            HitRegion(id: $1, kind: .dropTarget, dropTarget: $0.target)
        }
        return outputs
    }
}

nonisolated extension View {
    /// Lets this view be dragged when the pointer is pressed on it and moved; `payload` makes what it carries.
    /// Draggable views are built on it. The view itself follows the pointer, unless there is a `preview`.
    /// `isInRow` is whether it goes with the row of a list around it, by `_dragRow`, and cannot be dragged by itself.
    nonisolated public func _onDragSource(preview: AnyView? = nil, isInRow: Bool = false, _ payload: @escaping () -> _DragPayload?)
        -> ModifiedContent<Self, _DragSourceModifier> {
        modifier(_DragSourceModifier(payload: payload, preview: preview, isInRow: isInRow))
    }

    /// Lets this view be dragged as a row of a list, or says that it is what is seen of the row when `isPicture`.
    nonisolated public func _dragRow(_ row: _DragRow, isPicture: Bool = false) -> ModifiedContent<Self, _DragRowModifier> {
        modifier(_DragRowModifier(row: row, isPicture: isPicture))
    }

    /// Lets this view take what is dropped on it. Drop destinations are built on it.
    nonisolated public func _onDropTarget(_ target: _DropTarget) -> ModifiedContent<Self, _DropTargetModifier> {
        modifier(_DropTargetModifier(target: target))
    }
}

public struct _PointerCursorModifier: _RemoveGlobalActorIsolation, ViewModifier {
    var cursor: _PointerCursor

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment) {
            HitRegion(id: $1, kind: .cursor($0.cursor))
        }
        return outputs
    }
}

nonisolated extension View {
    nonisolated public func _pointerCursor(_ cursor: _PointerCursor) -> ModifiedContent<Self, _PointerCursorModifier> {
        modifier(_PointerCursorModifier(cursor: cursor))
    }
}
