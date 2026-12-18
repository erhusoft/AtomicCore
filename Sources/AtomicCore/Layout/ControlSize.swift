import Foundation

/// The size of controls in a view hierarchy (`SwiftUI.ControlSize`).
public enum ControlSize: CaseIterable, Hashable, Sendable {
    /// A mini control size.
    case mini

    /// A small control size.
    case small

    /// A standard control size.
    case regular

    /// A large control size.
    case large

    /// An extra-large control size.
    case extraLarge
}

/// The visual prominence of a view or control (`SwiftUI.Prominence`).
public enum Prominence: CaseIterable, Hashable, Sendable {
    /// Standard visual prominence.
    case standard

    /// Increased visual prominence.
    case increased
}

extension EnvironmentValues {
    private struct ControlSizeKey: EnvironmentKey {
        static let defaultValue: ControlSize = .regular
    }

    private struct ProminenceKey: EnvironmentKey {
        static let defaultValue: Prominence = .standard
    }

    /// The control size in the environment.
    public var controlSize: ControlSize {
        get { self[ControlSizeKey.self] }
        set { self[ControlSizeKey.self] = newValue }
    }

    /// The visual prominence in the environment.
    public var prominence: Prominence {
        get { self[ProminenceKey.self] }
        set { self[ProminenceKey.self] = newValue }
    }
}

extension View {
    /// Sets the control size for this view and its child hierarchy.
    public func controlSize(_ size: ControlSize) -> some View {
        environment(\.controlSize, size)
    }

    /// Sets the prominence for controls in this view hierarchy.
    public func prominence(_ prominence: Prominence) -> some View {
        environment(\.prominence, prominence)
    }
}

extension EnvironmentValues {
    private struct HeaderProminenceKey: EnvironmentKey {
        static let defaultValue: Prominence = .standard
    }

    private struct ButtonSizingKey: EnvironmentKey {
        static let defaultValue: ButtonSizing = .automatic
    }

    /// How prominent section headers are drawn (`SwiftUI.EnvironmentValues.headerProminence`).
    public var headerProminence: Prominence {
        get { self[HeaderProminenceKey.self] }
        set { self[HeaderProminenceKey.self] = newValue }
    }

    /// How buttons inside size themselves (`SwiftUI.EnvironmentValues.buttonSizing`).
    public var buttonSizing: ButtonSizing {
        get { self[ButtonSizingKey.self] }
        set { self[ButtonSizingKey.self] = newValue }
    }
}

extension View {
    /// Sets how prominent section headers inside are drawn (`SwiftUI.View.headerProminence(_:)`).
    nonisolated public func headerProminence(_ prominence: Prominence) -> some View {
        environment(\.headerProminence, prominence)
    }

    /// Sets how buttons inside size themselves (`SwiftUI.View.buttonSizing(_:)`).
    nonisolated public func buttonSizing(_ sizing: ButtonSizing) -> some View {
        environment(\.buttonSizing, sizing)
    }
}
