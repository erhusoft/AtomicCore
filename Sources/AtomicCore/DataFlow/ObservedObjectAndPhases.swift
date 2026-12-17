import AtomicGraph
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif

/// A property wrapper that subscribes to an observable object and invalidates a view when the object changes (`SwiftUI.ObservedObject`).
@propertyWrapper
public struct ObservedObject<ObjectType: AnyObject>: DynamicProperty, _DynamicPropertyBox {
    private final class Storage {
        var watch: ObjectWatch?
    }

    private var object: ObjectType
    private var storage = Storage()

    public init(wrappedValue: ObjectType) {
        self.object = wrappedValue
    }

    public var wrappedValue: ObjectType {
        get {
            storage.watch?.read(object)
            return object
        }
        set { object = newValue }
    }

    public var projectedValue: ObjectBindings<ObjectType> {
        ObjectBindings(object: wrappedValue)
    }

    mutating func _detachStorage() {
        storage = Storage()
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        if storage.watch == nil {
            storage.watch = ObjectWatch(in: subgraph, host: host)
        }
        storage.watch?.follow(object)
    }

    mutating func _updateProperty(from cached: Any) {
        guard let cached = cached as? ObservedObject<ObjectType> else { return }
        storage.watch = cached.storage.watch
        storage.watch?.follow(object)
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

    public func callAsFunction(_ url: URL) -> Result {
        handler(url)
    }
}

/// A timeline schedule that updates at regular intervals (`SwiftUI.PeriodicTimelineSchedule`).
///
/// Its dates are `start + k·interval`. The entries begin at the last of them at or before the date asked for.
public struct PeriodicTimelineSchedule: TimelineSchedule, Sendable {
    public var startDate: Date
    public var interval: TimeInterval

    public init(from startDate: Date = Date(), by interval: TimeInterval) {
        self.startDate = startDate
        self.interval = max(0.001, interval)
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode = .normal) -> Entries {
        let elapsed = startDate.timeIntervalSince(self.startDate)
        let first = elapsed <= 0 ? self.startDate
            : self.startDate.addingTimeInterval((elapsed / interval).rounded(.down) * interval)
        return Entries(upcoming: first, interval: interval)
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
public struct PhaseAnimator<Phase: Equatable, Content: View>: View {
    public typealias Body = Never

    private let phases: [Phase]
    private let content: (Phase) -> Content

    public init(
        _ phases: [Phase],
        @ViewBuilder content: @escaping (Phase) -> Content
    ) {
        self.phases = phases
        self.content = content
    }

    public var body: Never {
        fatalError("PhaseAnimator.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _ViewOutputs()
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
