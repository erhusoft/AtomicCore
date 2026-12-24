import AtomicGraph

/// The action that runs when text is submitted.
final class SubmitHandler {
    /// The kinds of submission it hears, as bits, and the one around it, which hears too.
    let triggers: Int
    let outer: SubmitHandler?
    private let own: () -> Void

    init(triggers: Int = 1, outer: SubmitHandler? = nil, _ action: @escaping () -> Void) {
        self.triggers = triggers
        self.outer = outer
        own = action
    }

    func run(_ trigger: Int) {
        if triggers & trigger != 0 { own() }
        outer?.run(trigger)
    }
}

/// The state that several inputs are tied to, each by a value of its own.
public struct _SharedFocus {
    let id: ObjectIdentifier
    /// Whether it has the value of some input, that may not be there.
    let hasValue: () -> Bool
    /// Changes each time the state is written.
    let version: () -> Int
    let clear: () -> Void

    public init(id: ObjectIdentifier, hasValue: @escaping () -> Bool, version: @escaping () -> Int, clear: @escaping () -> Void) {
        self.id = id
        self.hasValue = hasValue
        self.version = version
        self.clear = clear
    }
}

/// What a state shared by several inputs asked for when one of them was drawn.
struct SharedFocusRequest {
    let state: _SharedFocus
    let hasValue: Bool
    let version: Int
    /// Gives the state the value of the input.
    let point: () -> Void
}

/// State that says whether a text input has to have the keyboard.
final class FocusRequest {
    let get: () -> Bool
    let set: (Bool) -> Void
    /// What asks for the keyboard to start with, which counts together with a state set further in.
    let standard: FocusRequest?
    let state: _SharedFocus?

    init(get: @escaping () -> Bool, set: @escaping (Bool) -> Void, standard: FocusRequest? = nil, state: _SharedFocus? = nil) {
        self.state = state
        self.get = get
        self.set = set
        self.standard = standard
    }

    var shared: SharedFocusRequest? {
        state.map { state in
            SharedFocusRequest(state: state, hasValue: state.hasValue(), version: state.version()) { [set] in set(true) }
        }
    }

    /// This one and `other` at once.
    func and(_ other: FocusRequest?, standard: FocusRequest?) -> FocusRequest {
        guard let other else { return FocusRequest(get: get, set: set, standard: standard, state: state) }
        return FocusRequest(get: { [get] in other.get() || get() }, set: { [set] in
            set($0)
            other.set($0)
        }, standard: standard, state: state ?? other.state)
    }
}

extension EnvironmentValues {
    private struct IsEnabledKey: EnvironmentKey {
        static let defaultValue = true
    }

    private struct SubmitTriggerKey: EnvironmentKey {
        static let defaultValue = 1
    }

    var _submitTrigger: Int {
        get { self[SubmitTriggerKey.self] }
        set { self[SubmitTriggerKey.self] = newValue }
    }

    private struct SubmitKey: EnvironmentKey {
        static var defaultValue: SubmitHandler? { nil }
    }

    private struct FocusKey: EnvironmentKey {
        static var defaultValue: FocusRequest? { nil }
    }

    /// Whether the views here answer to the user.
    public var isEnabled: Bool {
        get { self[IsEnabledKey.self] }
        set { self[IsEnabledKey.self] = newValue }
    }

    /// Writing `true` disables; writing `false` leaves what the surroundings decided.
    var disabling: Bool {
        get { !isEnabled }
        set { if newValue { isEnabled = false } }
    }

    var submitHandler: SubmitHandler? {
        get { self[SubmitKey.self] }
        set { self[SubmitKey.self] = newValue }
    }

    var focusRequest: FocusRequest? {
        get { self[FocusKey.self] }
        set { self[FocusKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Stops this view and the ones inside from answering to the user.
    public func disabled(_ disabled: Bool) -> some View {
        environment(\.disabling, disabled)._accessibility { if disabled { $0.isDisabled = true } }
    }

    /// Runs `action` when return is pressed in a text input inside this view.
    public func onSubmit(_ action: @escaping () -> Void) -> some View {
        _onSubmit(triggers: 1, action)
    }

    /// The same for the submissions of `triggers`: bit 0 is text, bit 1 a search.
    public func _onSubmit(triggers: Int, _ action: @escaping () -> Void) -> some View {
        transformEnvironment(\.submitHandler) { $0 = SubmitHandler(triggers: triggers, outer: $0, action) }
    }

    /// Keeps the submissions in this view from the ones that hear them around it (`SwiftUI.View.submitScope(_:)`).
    public func submitScope(_ isBlocking: Bool = true) -> some View {
        transformEnvironment(\.submitHandler) { if isBlocking { $0 = nil } }
    }

    /// Lets the submissions of a view drawn elsewhere, such as in a toolbar, be heard where `values` come from.
    public func _copyingSubmit(from values: EnvironmentValues) -> some View {
        environment(\.submitHandler, values.submitHandler)
    }

    /// Makes the text inputs inside submit a search.
    public func _submitsSearch() -> some View { environment(\._submitTrigger, 2) }

    /// Ties the keyboard of the text inputs inside to some state, both ways. Focus modifiers are built on it.
    public func _focusRequest(get: @escaping () -> Bool, set: @escaping (Bool) -> Void, state: _SharedFocus? = nil) -> some View {
        transformEnvironment(\.focusRequest) {
            $0 = FocusRequest(get: get, set: set, state: state).and($0?.standard, standard: $0?.standard)
        }
    }

    /// The same for a view that asks for the keyboard to start with, whatever the states tied to it say.
    public func _standardFocusRequest(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> some View {
        transformEnvironment(\.focusRequest) {
            let request = FocusRequest(get: get, set: set)
            $0 = request.and($0, standard: request)
        }
    }
}
