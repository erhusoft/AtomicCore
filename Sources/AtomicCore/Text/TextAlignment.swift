/// The alignment of text along the horizontal axis (`SwiftUI.TextAlignment`).
public enum TextAlignment: Hashable, CaseIterable, Sendable {
    case leading
    case center
    case trailing
}

struct TextAlignmentKey: EnvironmentKey {
    static let defaultValue: TextAlignment = .leading
}

struct LineLimitKey: EnvironmentKey {
    static let defaultValue: Int? = nil
}

struct TruncationModeKey: EnvironmentKey {
    static let defaultValue: Text.TruncationMode = .tail
}

extension EnvironmentValues {
    /// The alignment of multiline text within a view.
    public var multilineTextAlignment: TextAlignment {
        get { self[TextAlignmentKey.self] }
        set { self[TextAlignmentKey.self] = newValue }
    }

    /// The maximum number of lines that text can occupy.
    public var lineLimit: Int? {
        get { self[LineLimitKey.self] }
        set { self[LineLimitKey.self] = newValue }
    }

    /// The truncation mode for text that exceeds available bounds.
    public var truncationMode: Text.TruncationMode {
        get { self[TruncationModeKey.self] }
        set { self[TruncationModeKey.self] = newValue }
    }
}

extension View {
    /// Sets the alignment to use for multiline text in this view.
    public func multilineTextAlignment(_ alignment: TextAlignment) -> some View {
        environment(\.multilineTextAlignment, alignment)
    }

    /// Sets the maximum number of lines that text can display.
    public func lineLimit(_ number: Int?) -> some View {
        environment(\.lineLimit, number)
    }

    /// Sets the truncation mode for lines of text that are too long to fit.
    public func truncationMode(_ mode: Text.TruncationMode) -> some View {
        environment(\.truncationMode, mode)
    }
}
