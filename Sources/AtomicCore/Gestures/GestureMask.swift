/// Options that control how gestures are recognized and dispatched to subviews.
public struct GestureMask: OptionSet, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// Disable both the gesture and gestures on its subviews.
    public static let none = GestureMask([])

    /// Enable only the gesture itself, blocking gestures on subviews.
    public static let gesture = GestureMask(rawValue: 1)

    /// Enable only gestures on subviews, blocking this gesture.
    public static let subviews = GestureMask(rawValue: 2)

    /// Enable both the gesture and gestures on subviews.
    public static let all: GestureMask = [.gesture, .subviews]
}
