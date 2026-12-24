import Foundation

// MARK: - _DrawingGroupEffect

/// An internal view modifier rendering content into a single accelerated bitmap or layer.
public struct _DrawingGroupEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var opaque: Bool
    public var colorMode: ColorRenderingMode

    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear) {
        self.opaque = opaque
        self.colorMode = colorMode
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _EnabledScrollClipEffect

/// An internal view modifier toggling scroll view viewport clipping.
public struct _EnabledScrollClipEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var isEnabled: Bool

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _DetachedKey

/// An internal key identifier for detached view subtrees.
public struct _DetachedKey: Equatable, Hashable, Sendable {
    public var id: Int

    public init(id: Int) {
        self.id = id
    }
}

// MARK: - _DetachedPlaceholder

/// An internal placeholder representation for detached subgraphs.
public struct _DetachedPlaceholder: Equatable, Sendable {
    public init() {}
}

// MARK: - _EmptyDetached

/// An internal empty detached node.
public struct _EmptyDetached: Equatable, Sendable {
    public init() {}
}

// MARK: - _DetachedView

/// An internal view representing a subtree evaluated in a detached context.
public struct _DetachedView<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Content

    public let content: Content

    public init(content: Content) {
        self.content = content
    }

    public var body: Content {
        content
    }
}
