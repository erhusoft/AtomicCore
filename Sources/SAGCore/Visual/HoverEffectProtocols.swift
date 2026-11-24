import Foundation

// MARK: - _CustomHoverEffectInputs & _CustomHoverEffectOutputs

/// Inputs passed to calculate custom hover effect values (`SwiftUICore._CustomHoverEffectInputs`).
public struct _CustomHoverEffectInputs: Sendable {
    public init() {}
}

/// Outputs produced by custom hover effect calculation (`SwiftUICore._CustomHoverEffectOutputs`).
public struct _CustomHoverEffectOutputs: Sendable {
    public init() {}
}

// MARK: - CustomHoverEffect Protocol

/// A protocol that defines a custom hover effect (`SwiftUICore.CustomHoverEffect`).
public protocol CustomHoverEffect {
    func effectValue(inputs: _CustomHoverEffectInputs) -> _CustomHoverEffectOutputs
}

// MARK: - EmptyHoverEffect

/// An empty hover effect (`SwiftUICore.EmptyHoverEffect`).
public struct EmptyHoverEffect: CustomHoverEffect, Sendable {
    public init() {}

    public func effectValue(inputs: _CustomHoverEffectInputs) -> _CustomHoverEffectOutputs {
        _CustomHoverEffectOutputs()
    }
}

// MARK: - _HoverEffectContentInputs & _HoverEffectContentOutputs

/// Inputs passed to calculate hover effect content values (`SwiftUICore._HoverEffectContentInputs`).
public struct _HoverEffectContentInputs: Sendable {
    public init() {}
}

/// Outputs produced by hover effect content calculation (`SwiftUICore._HoverEffectContentOutputs`).
public struct _HoverEffectContentOutputs: Sendable {
    public init() {}
}

// MARK: - HoverEffectContent Protocol

/// A protocol representing the content of a hover effect (`SwiftUICore.HoverEffectContent`).
public protocol HoverEffectContent {
    func contentValue(inputs: _HoverEffectContentInputs) -> _HoverEffectContentOutputs
}

// MARK: - EmptyHoverEffectContent

/// An empty hover effect content (`SwiftUICore.EmptyHoverEffectContent`).
public struct EmptyHoverEffectContent: HoverEffectContent, Sendable {
    public init() {}

    public func contentValue(inputs: _HoverEffectContentInputs) -> _HoverEffectContentOutputs {
        _HoverEffectContentOutputs()
    }
}
