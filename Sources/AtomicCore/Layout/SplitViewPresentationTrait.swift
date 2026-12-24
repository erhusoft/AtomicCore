import Foundation

/// Presentation traits emitted by navigation split views to configure window chrome.
public struct _SplitViewPresentationTrait: Equatable, Sendable {
    public var isSplitViewRoot: Bool
    public var sidebarWidth: CGFloat
    public var hasDetail: Bool

    public init(
        isSplitViewRoot: Bool = false,
        sidebarWidth: CGFloat = 240,
        hasDetail: Bool = true
    ) {
        self.isSplitViewRoot = isSplitViewRoot
        self.sidebarWidth = sidebarWidth
        self.hasDetail = hasDetail
    }
}

/// Preference key used to communicate split view layout properties upwards to the window scene.
public struct _SplitViewPresentationPreferenceKey: PreferenceKey {
    public typealias Value = _SplitViewPresentationTrait

    public static let defaultValue = _SplitViewPresentationTrait(isSplitViewRoot: false)

    public static func reduce(value: inout _SplitViewPresentationTrait, nextValue: () -> _SplitViewPresentationTrait) {
        let next = nextValue()
        if next.isSplitViewRoot {
            value = next
        }
    }
}

nonisolated extension View {
    /// Informs the containing scene that this view hierarchy is hosted inside a navigation split view.
    public func _splitViewPresentation(sidebarWidth: CGFloat = 240, hasDetail: Bool = true) -> some View {
        preference(
            key: _SplitViewPresentationPreferenceKey.self,
            value: _SplitViewPresentationTrait(
                isSplitViewRoot: true,
                sidebarWidth: sidebarWidth,
                hasDetail: hasDetail
            )
        )
    }
}
