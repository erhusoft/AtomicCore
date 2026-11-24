import Foundation

/// Defines how the corners of a rounded rectangle are drawn (`SwiftUI.RoundedCornerStyle`).
public enum RoundedCornerStyle: Hashable, CaseIterable, Sendable {
    /// Circular rounded corners.
    case circular

    /// Continuous (super-elliptic / squircle) rounded corners.
    case continuous
}
