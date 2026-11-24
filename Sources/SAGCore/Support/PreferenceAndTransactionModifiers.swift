import Foundation

// MARK: - _OverlayPreferenceModifier

/// An internal view modifier producing overlay views based on preference values.
public struct _OverlayPreferenceModifier<Key: PreferenceKey, OverlayContent: View>: ViewModifier {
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
public struct _PreferenceActionModifier<Key: PreferenceKey>: ViewModifier {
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
public struct _PreferenceReadingView<Key: PreferenceKey, Content: View>: View {
    public var key: Key.Type
    public var content: (Key.Value) -> Content

    public init(key: Key.Type, content: @escaping (Key.Value) -> Content) {
        self.key = key
        self.content = content
    }

    public var body: some View {
        content(Key.defaultValue)
    }
}

extension _PreferenceReadingView: @unchecked Sendable {}

// MARK: - _PreferenceTransformModifier

/// An internal view modifier transforming an existing preference value.
public struct _PreferenceTransformModifier<Key: PreferenceKey>: ViewModifier {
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
public struct _PushPopTransactionModifier: ViewModifier {
    public var transform: (inout Transaction) -> Void

    public init(transform: @escaping (inout Transaction) -> Void) {
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _PushPopTransactionModifier: @unchecked Sendable {}

// MARK: - _TransactionModifier

/// An internal view modifier modifying the active transaction for content.
public struct _TransactionModifier: ViewModifier {
    public var transform: (inout Transaction) -> Void

    public init(transform: @escaping (inout Transaction) -> Void) {
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _TransactionModifier: @unchecked Sendable {}
