import Foundation
import SwiftAttributeGraph

/// A protocol for measuring text metrics across platforms (DirectWrite on Windows, CoreText on Apple)
/// without coupling `SwiftUICore` to platform-specific SDKs.
public protocol PlatformTextMeasurer: Sendable {
    /// Measures the size needed to display `text` given a font and size proposal.
    func size(
        of text: Text,
        proposal: ProposedLayoutSize
    ) -> LayoutSize
}

/// A default text measurer for headless or testing environments that provides proportional approximations.
public struct DefaultTextMeasurer: PlatformTextMeasurer {
    public init() {}

    public func size(
        of text: Text,
        proposal: ProposedLayoutSize
    ) -> LayoutSize {
        let charCount: Double
        switch text.storage {
        case .verbatim(let str):
            charCount = Double(str.count)
        case .combined(let first, let second):
            let s1 = size(of: first, proposal: proposal)
            let s2 = size(of: second, proposal: proposal)
            return LayoutSize(width: s1.width + s2.width, height: max(s1.height, s2.height))
        }

        // Default approximate font metric (16pt font: ~8pt width per char, ~20pt line height)
        let estimatedWidth = charCount * 8.0
        let estimatedHeight = 20.0

        let resolvedWidth: Double
        if let maxW = proposal.width {
            resolvedWidth = min(estimatedWidth, maxW)
        } else {
            resolvedWidth = estimatedWidth
        }

        return LayoutSize(width: resolvedWidth, height: estimatedHeight)
    }
}
