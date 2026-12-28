import AtomicGraph
import Foundation

/// A property wrapper that subscribes to an observable object and invalidates a view when the object changes (`SwiftUI.ObservedObject`).
@propertyWrapper
public struct ObservedObject<ObjectType: AnyObject>: DynamicProperty, _DynamicPropertyBox {
    private final class Storage: ComparedByContent {
        /// A property tells itself apart once it is in the view tree.
        var comparedContent: Any? { watch }

        var watch: ObjectWatch?
    }

    private var object: ObjectType
    /// Allocated lazily on graph installation so fresh view copies share identical bytes on cold graph comparisons
    /// [O: AtomicUI/Probes, `restaurant-app`].
    private var storage: Storage?

    public init(wrappedValue: ObjectType) {
        self.object = wrappedValue
    }

    public var wrappedValue: ObjectType {
        get {
            storage?.watch?.read(object)
            return object
        }
        set { object = newValue }
    }

    public var projectedValue: ObjectBindings<ObjectType> {
        ObjectBindings(object: wrappedValue)
    }

    mutating func _detachStorage() {
        storage = nil
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        let storage = self.storage ?? Storage()
        self.storage = storage
        if storage.watch == nil {
            storage.watch = ObjectWatch(in: subgraph, host: host)
        }
        storage.watch?.follow(object)
    }

    var _mark: Any? { storage?.watch?.mark }

    mutating func _updateProperty(from cached: Any) {
        guard let cached = cached as? ObservedObject<ObjectType> else { return }
        storage = cached.storage
        storage?.watch?.read(object)
    }
}

/// A transition that animates opacity changes during view insertions and removals (`SwiftUI.OpacityTransition`).
public struct OpacityTransition: Equatable, Sendable {
    public init() {}
}

/// An action that opens a URL (`SwiftUI.OpenURLAction`).
public struct OpenURLAction: Sendable {
    /// What became of a URL (`SwiftUI.OpenURLAction.Result`).
    public struct Result: Sendable, Equatable {
        enum Kind: Sendable, Equatable {
            case handled
            case discarded
            case systemAction(URL?)
        }

        let kind: Kind

        /// The action opened the URL itself.
        public static let handled = Result(kind: .handled)
        /// The action chose not to open the URL.
        public static let discarded = Result(kind: .discarded)
        /// The system should open the URL.
        public static let systemAction = Result(kind: .systemAction(nil))

        /// The system should open `url` instead.
        public static func systemAction(_ url: URL) -> Result {
            Result(kind: .systemAction(url))
        }

        /// The URL the system should open for a request to open `original`, or nil when it opens none.
        public func urlForSystem(opening original: URL) -> URL? {
            guard case let .systemAction(url) = kind else { return nil }
            return url ?? original
        }
    }

    private let handler: @Sendable (URL) -> Result

    /// An action that hands each URL to `handler` (`OpenURLAction(handler:)`).
    public init(handler: @escaping @Sendable (URL) -> Result) {
        self.handler = handler
    }

    /// What the action says of `url`. Opening it when the system should is up to who asks, as this module has no way to.
    @_spi(Host) public func result(of url: URL) -> Result {
        handler(url)
    }
}

/// A timeline schedule that updates at regular intervals (`SwiftUI.PeriodicTimelineSchedule`).
///
/// Its dates are `start + k·interval`, before the start too. The entries begin at the one next to the date asked for, on
/// the side of the start.
public struct PeriodicTimelineSchedule: TimelineSchedule, Sendable {
    public var startDate: Date
    public var interval: TimeInterval

    public init(from startDate: Date = Date(), by interval: TimeInterval) {
        self.startDate = startDate
        self.interval = max(0.001, interval)
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> Entries {
        let steps = (startDate.timeIntervalSince(self.startDate) / interval).rounded(.towardZero)
        return Entries(upcoming: self.startDate.addingTimeInterval(steps * interval), interval: interval)
    }

    /// An endless sequence of evenly spaced dates.
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        var upcoming: Date
        let interval: TimeInterval

        public mutating func next() -> Date? {
            defer { upcoming = upcoming.addingTimeInterval(interval) }
            return upcoming
        }
    }
}

/// A shape representing concentric rectangles with inner and outer dimensions (`SwiftUI.ConcentricRectangle`).
public struct ConcentricRectangle: Shape, Equatable, Sendable {
    public var inset: Double

    public init(inset: Double = 0) {
        self.inset = inset
    }

    public func path(in rect: LayoutRect) -> Path {
        let insetRect = LayoutRect(
            origin: LayoutPoint(x: rect.origin.x + inset, y: rect.origin.y + inset),
            size: LayoutSize(width: max(0, rect.size.width - inset * 2), height: max(0, rect.size.height - inset * 2))
        )
        return Rectangle().path(in: insetRect)
    }
}

/// A view that animates its content through an array of phases (`SwiftUI.PhaseAnimator`).
///
/// Without a trigger it goes round the phases for as long as it is shown. With one it stays in the first phase and,
/// each time the trigger changes, goes through the others once and back to the first. Each phase is reached with the
/// animation `animation` gives for it, and the next one starts when that animation ends.
public struct PhaseAnimator<Phase: Equatable, Content: View>: _RemoveGlobalActorIsolation, View {
    private let phases: [Phase]
    private let trigger: _PhaseTrigger?
    private let content: (Phase) -> Content
    private let animation: (Phase) -> Animation?

    public init(
        _ phases: some Sequence<Phase>,
        @ViewBuilder content: @escaping (Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) {
        self.phases = Array(phases)
        self.trigger = nil
        self.content = content
        self.animation = animation
    }

    public init(
        _ phases: some Sequence<Phase>,
        trigger: some Equatable,
        @ViewBuilder content: @escaping (Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) {
        self.phases = Array(phases)
        self.trigger = _PhaseTrigger(trigger)
        self.content = content
        self.animation = animation
    }

    public var body: some View {
        _PhaseRunner(phases: phases, trigger: trigger, content: content, animation: animation)
    }
}

/// A trigger value of any equatable type.
struct _PhaseTrigger: Equatable {
    let value: Any
    private let isEqual: (Any) -> Bool

    init<T: Equatable>(_ value: T) {
        self.value = value
        self.isEqual = { ($0 as? T) == value }
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.isEqual(rhs.value) }
}

/// Holds the current phase and moves it on from a task.
private struct _PhaseRunner<Phase: Equatable, Content: View>: _RemoveGlobalActorIsolation, View {
    let phases: [Phase]
    let trigger: _PhaseTrigger?
    let content: (Phase) -> Content
    let animation: (Phase) -> Animation?
    @State private var index = 0
    /// The trigger the last run was started for; the first one only records it.
    @State private var started = _PhaseRunStart()

    var body: some View {
        let current = phases.indices.contains(index) ? phases[index] : phases.first
        if let current {
            content(current).task(id: trigger) {
                await run()
            }
        }
    }

    nonisolated(nonsending) private func run() async {
        let count = phases.count
        guard count > 1 else { return }
        if trigger != nil {
            guard started.hasAppeared else { started.hasAppeared = true; return }
            for step in 1...count where !Task.isCancelled {
                await move(to: step % count)
            }
        } else {
            var next = (index + 1) % count
            while !Task.isCancelled {
                await move(to: next)
                next = (next + 1) % count
            }
        }
    }

    /// Reaches phase `next` with its animation and waits for the animation to end.
    nonisolated(nonsending) private func move(to next: Int) async {
        let animation = animation(phases[next])
        withAnimation(animation) { index = next }
        // A phase reached without animation still lasts a frame, so a loop never spins.
        let seconds = max(animation?.duration ?? 0, 1.0 / 60)
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// Whether a phase animator with a trigger has been shown, kept in state so it survives updates.
private final class _PhaseRunStart {
    var hasAppeared = false
}

nonisolated extension View {
    /// Goes round `phases` for as long as this view is shown, handing each one to `content` with this view
    /// (`SwiftUI.View.phaseAnimator(_:content:animation:)`).
    nonisolated public func phaseAnimator<Phase: Equatable>(
        _ phases: some Sequence<Phase>,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) -> some View {
        let placeholder = PlaceholderContentView<Self>(self)
        return PhaseAnimator(phases, content: { content(placeholder, $0) }, animation: animation)
    }

    /// Goes through `phases` once each time `trigger` changes, handing each one to `content` with this view
    /// (`SwiftUI.View.phaseAnimator(_:trigger:content:animation:)`).
    nonisolated public func phaseAnimator<Phase: Equatable>(
        _ phases: some Sequence<Phase>,
        trigger: some Equatable,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) -> some View {
        let placeholder = PlaceholderContentView<Self>(self)
        return PhaseAnimator(phases, trigger: trigger, content: { content(placeholder, $0) }, animation: animation)
    }
}

extension EnvironmentValues {
    private struct OpenURLActionKey: EnvironmentKey {
        static let defaultValue = OpenURLAction { _ in .systemAction }
    }

    /// The action used to open URLs in this environment.
    public var openURL: OpenURLAction {
        get { self[OpenURLActionKey.self] }
        set { self[OpenURLActionKey.self] = newValue }
    }
}
