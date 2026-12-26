import Foundation

// MARK: - _OverlayPreferenceModifier

/// An internal view modifier producing overlay views based on preference values.
public struct _OverlayPreferenceModifier<Key: PreferenceKey, OverlayContent: View>: _RemoveGlobalActorIsolation, ViewModifier {
    public var key: Key.Type
    public var alignment: Alignment
    public var transform: (Key.Value) -> OverlayContent

    public init(key: Key.Type, alignment: Alignment = .center, transform: @escaping (Key.Value) -> OverlayContent) {
        self.key = key
        self.alignment = alignment
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _OverlayPreferenceModifier: @unchecked Sendable {}

// MARK: - _PreferenceActionModifier

/// An internal view modifier invoking an action whenever a preference value updates.
public struct _PreferenceActionModifier<Key: PreferenceKey>: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    public var key: Key.Type
    public var action: (Key.Value) -> Void

    public init(key: Key.Type, action: @escaping (Key.Value) -> Void) {
        self.key = key
        self.action = action
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _PreferenceActionModifier: @unchecked Sendable {}

// MARK: - _PreferenceReadingView

/// An internal view reading a preference value and producing content.
public struct _PreferenceReadingView<Key: PreferenceKey, Content: View>: _RemoveGlobalActorIsolation, View {
    public var key: Key.Type
    public var content: (Key.Value) -> Content
    @State private var value: Key.Value = Key.defaultValue

    public init(key: Key.Type, content: @escaping (Key.Value) -> Content) {
        self.key = key
        self.content = content
    }

    public var body: some View {
        content(value)
    }
}

extension _PreferenceReadingView: @unchecked Sendable {}

// MARK: - _PreferenceTransformModifier

/// An internal view modifier transforming an existing preference value.
public struct _PreferenceTransformModifier<Key: PreferenceKey>: _RemoveGlobalActorIsolation, ViewModifier {
    public var key: Key.Type
    public var transform: (inout Key.Value) -> Void

    public init(key: Key.Type, transform: @escaping (inout Key.Value) -> Void) {
        self.key = key
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _PreferenceTransformModifier: @unchecked Sendable {}

// MARK: - _PreferenceValue

/// An internal container wrapping a typed preference value.
public struct _PreferenceValue<Key: PreferenceKey>: Sendable where Key.Value: Sendable {
    public var value: Key.Value

    public init(value: Key.Value) {
        self.value = value
    }
}

extension _PreferenceValue: Equatable where Key.Value: Equatable {}

// MARK: - _PushPopTransactionModifier

/// An internal view modifier scoped to pushing and restoring transaction state.
public struct _PushPopTransactionModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var transform: (inout Transaction) -> Void

    public init(transform: @escaping (inout Transaction) -> Void) {
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _PushPopTransactionModifier: @unchecked Sendable {}


