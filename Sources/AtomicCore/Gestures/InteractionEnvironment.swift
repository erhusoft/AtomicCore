import AtomicGraph

/// The action that runs when text is submitted.
final class SubmitHandler {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
}

/// State that says whether a text input has to have the keyboard.
final class FocusRequest {
    let get: () -> Bool
    let set: (Bool) -> Void

    init(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) {
        self.get = get
        self.set = set
    }
}

extension EnvironmentValues {
    private struct IsEnabledKey: EnvironmentKey {
        static let defaultValue = true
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

extension View {
    /// Stops this view and the ones inside from answering to the user.
    public func disabled(_ disabled: Bool) -> some View {
        environment(\.disabling, disabled)
    }

    /// Runs `action` when return is pressed in a text input inside this view.
    public func onSubmit(_ action: @escaping () -> Void) -> some View {
        environment(\.submitHandler, SubmitHandler(action))
    }

    /// Ties the keyboard of the text inputs inside to some state, both ways. Focus modifiers are built on it.
    public func _focusRequest(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> some View {
        environment(\.focusRequest, FocusRequest(get: get, set: set))
    }
}
