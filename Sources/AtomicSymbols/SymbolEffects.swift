#if !canImport(Symbols)
// The effects a symbol can play (`Symbols`), with the fields of Apple's: what a modifier such as `up` or `byLayer`
// leaves unset stays `nil`, and the effect of the system decides it.

/// An effect a symbol plays (`Symbols.SymbolEffect`).
public protocol SymbolEffect: Hashable, Sendable {
    var configuration: SymbolEffectConfiguration { get }
}

/// What effect is played, with what it asks for (`Symbols.SymbolEffectConfiguration`).
public struct SymbolEffectConfiguration: Hashable, Sendable {
    enum Effect: Hashable, Sendable {
        case pulse(PulseSymbolEffect)
        case bounce(BounceSymbolEffect)
        case variableColor(VariableColorSymbolEffect)
        case scale(ScaleSymbolEffect)
        case appear(AppearSymbolEffect)
        case disappear(DisappearSymbolEffect)
        case replace(ReplaceSymbolEffect)
        case magicReplace(MagicReplaceSymbolEffect)
        case automatic(AutomaticSymbolEffect)
        case wiggle(WiggleSymbolEffect)
        case rotate(RotateSymbolEffect)
        case breathe(BreatheSymbolEffect)
    }

    var effect: Effect
}

/// An effect that plays when a symbol appears or disappears (`Symbols.TransitionSymbolEffect`).
public protocol TransitionSymbolEffect {}
/// An effect that plays when a symbol takes the place of another (`Symbols.ContentTransitionSymbolEffect`).
public protocol ContentTransitionSymbolEffect {}
/// An effect that plays, or holds, while it is active (`Symbols.IndefiniteSymbolEffect`).
public protocol IndefiniteSymbolEffect {}
/// An effect that plays once each time something changes (`Symbols.DiscreteSymbolEffect`).
public protocol DiscreteSymbolEffect {}

/// The layers of a symbol fade out and in (`Symbols.PulseSymbolEffect`).
public struct PulseSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var isLayered: Bool?

    init() {}

    public var byLayer: PulseSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: PulseSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .pulse(self)) }
}

extension SymbolEffect where Self == PulseSymbolEffect {
    public static var pulse: PulseSymbolEffect { PulseSymbolEffect() }
}

/// A symbol jumps up or down and back (`Symbols.BounceSymbolEffect`).
public struct BounceSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var isUp: Bool?
    var isLayered: Bool?

    init() {}

    public var up: BounceSymbolEffect { var effect = self; effect.isUp = true; return effect }
    public var down: BounceSymbolEffect { var effect = self; effect.isUp = false; return effect }
    public var byLayer: BounceSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: BounceSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .bounce(self)) }
}

extension SymbolEffect where Self == BounceSymbolEffect {
    public static var bounce: BounceSymbolEffect { BounceSymbolEffect() }
}

/// The layers of a symbol light up one after another (`Symbols.VariableColorSymbolEffect`).
public struct VariableColorSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var isReversing: Bool?
    var isIterative: Bool?
    var hasReveal: Bool?

    init() {}

    public var reversing: VariableColorSymbolEffect { var effect = self; effect.isReversing = true; return effect }
    public var nonReversing: VariableColorSymbolEffect { var effect = self; effect.isReversing = false; return effect }
    public var cumulative: VariableColorSymbolEffect { var effect = self; effect.isIterative = false; return effect }
    public var iterative: VariableColorSymbolEffect { var effect = self; effect.isIterative = true; return effect }
    public var hideInactiveLayers: VariableColorSymbolEffect { var effect = self; effect.hasReveal = true; return effect }
    public var dimInactiveLayers: VariableColorSymbolEffect { var effect = self; effect.hasReveal = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .variableColor(self)) }
}

extension SymbolEffect where Self == VariableColorSymbolEffect {
    public static var variableColor: VariableColorSymbolEffect { VariableColorSymbolEffect() }
}

/// A symbol grows or shrinks while the effect is active (`Symbols.ScaleSymbolEffect`).
public struct ScaleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect {
    var isUp: Bool?
    var isLayered: Bool?

    init() {}

    public var up: ScaleSymbolEffect { var effect = self; effect.isUp = true; return effect }
    public var down: ScaleSymbolEffect { var effect = self; effect.isUp = false; return effect }
    public var byLayer: ScaleSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: ScaleSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .scale(self)) }
}

extension SymbolEffect where Self == ScaleSymbolEffect {
    public static var scale: ScaleSymbolEffect { ScaleSymbolEffect() }
}

/// A symbol comes into view (`Symbols.AppearSymbolEffect`).
public struct AppearSymbolEffect: SymbolEffect, TransitionSymbolEffect, IndefiniteSymbolEffect {
    var isUp: Bool?
    var isLayered: Bool?

    init() {}

    public var up: AppearSymbolEffect { var effect = self; effect.isUp = true; return effect }
    public var down: AppearSymbolEffect { var effect = self; effect.isUp = false; return effect }
    public var byLayer: AppearSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: AppearSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .appear(self)) }
}

extension SymbolEffect where Self == AppearSymbolEffect {
    public static var appear: AppearSymbolEffect { AppearSymbolEffect() }
}

/// A symbol goes out of view (`Symbols.DisappearSymbolEffect`).
public struct DisappearSymbolEffect: SymbolEffect, TransitionSymbolEffect, IndefiniteSymbolEffect {
    var isUp: Bool?
    var isLayered: Bool?

    init() {}

    public var up: DisappearSymbolEffect { var effect = self; effect.isUp = true; return effect }
    public var down: DisappearSymbolEffect { var effect = self; effect.isUp = false; return effect }
    public var byLayer: DisappearSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: DisappearSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .disappear(self)) }
}

extension SymbolEffect where Self == DisappearSymbolEffect {
    public static var disappear: DisappearSymbolEffect { DisappearSymbolEffect() }
}

/// A symbol goes out as the one that takes its place comes in (`Symbols.ReplaceSymbolEffect`).
public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    enum ReplaceStyle: Hashable, Sendable {
        case downUp, upUp, offUp
    }

    var style: ReplaceStyle?
    var isLayered: Bool?

    init() {}

    /// The old one goes down as the new one comes up.
    public var downUp: ReplaceSymbolEffect { var effect = self; effect.style = .downUp; return effect }
    /// Both go up.
    public var upUp: ReplaceSymbolEffect { var effect = self; effect.style = .upUp; return effect }
    /// The old one goes out at once as the new one comes up.
    public var offUp: ReplaceSymbolEffect { var effect = self; effect.style = .offUp; return effect }
    public var byLayer: ReplaceSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: ReplaceSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .replace(self)) }

    public static var downUp: ReplaceSymbolEffect { ReplaceSymbolEffect().downUp }
    public static var upUp: ReplaceSymbolEffect { ReplaceSymbolEffect().upUp }
    public static var offUp: ReplaceSymbolEffect { ReplaceSymbolEffect().offUp }

    /// Turns the parts the symbols share into each other, or plays `fallback` where they share none
    /// (`Symbols.ReplaceSymbolEffect.magic(fallback:)`).
    public func magic(fallback: ReplaceSymbolEffect) -> MagicReplace {
        MagicReplace(_backing: MagicReplaceSymbolEffect(fallback: fallback))
    }

    /// A replacement that turns the parts the symbols share into each other (`Symbols.ReplaceSymbolEffect.MagicReplace`).
    public struct MagicReplace: SymbolEffect, ContentTransitionSymbolEffect {
        var _backing: MagicReplaceSymbolEffect

        public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .magicReplace(_backing)) }
    }
}

/// What a magic replacement plays where the symbols share nothing.
struct MagicReplaceSymbolEffect: Hashable, Sendable {
    var fallback: ReplaceSymbolEffect
}

extension SymbolEffect where Self == ReplaceSymbolEffect {
    public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}

/// The effect the system picks for the change (`Symbols.AutomaticSymbolEffect`).
public struct AutomaticSymbolEffect: SymbolEffect, TransitionSymbolEffect, ContentTransitionSymbolEffect {
    init() {}

    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .automatic(self)) }
}

extension SymbolEffect where Self == AutomaticSymbolEffect {
    public static var automatic: AutomaticSymbolEffect { AutomaticSymbolEffect() }
}

/// A symbol shakes, along a line or about its center (`Symbols.WiggleSymbolEffect`).
public struct WiggleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    enum WiggleStyle: Hashable, Sendable {
        /// Along the line at the angle, in degrees from the right going down.
        case linear(Double)
        /// About its center, clockwise first or not.
        case rotational(Bool)
        /// Forward or backward in the direction of the text.
        case localized(Bool)
    }

    var style: WiggleStyle?
    var isLayered: Bool?

    init() {}

    private func with(_ style: WiggleStyle) -> WiggleSymbolEffect { var effect = self; effect.style = style; return effect }

    public var clockwise: WiggleSymbolEffect { with(.rotational(true)) }
    public var counterClockwise: WiggleSymbolEffect { with(.rotational(false)) }
    public var left: WiggleSymbolEffect { with(.linear(180)) }
    public var right: WiggleSymbolEffect { with(.linear(0)) }
    public var up: WiggleSymbolEffect { with(.linear(-90)) }
    public var down: WiggleSymbolEffect { with(.linear(90)) }
    public var forward: WiggleSymbolEffect { with(.localized(true)) }
    public var backward: WiggleSymbolEffect { with(.localized(false)) }
    /// Along the line at `angle` degrees from the right, going down.
    public func custom(angle: Double) -> WiggleSymbolEffect { with(.linear(angle)) }
    public var byLayer: WiggleSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: WiggleSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .wiggle(self)) }
}

extension SymbolEffect where Self == WiggleSymbolEffect {
    public static var wiggle: WiggleSymbolEffect { WiggleSymbolEffect() }
}

/// A symbol turns about its center (`Symbols.RotateSymbolEffect`).
public struct RotateSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var isClockwise: Bool?
    var isLayered: Bool?

    init() {}

    public var clockwise: RotateSymbolEffect { var effect = self; effect.isClockwise = true; return effect }
    public var counterClockwise: RotateSymbolEffect { var effect = self; effect.isClockwise = false; return effect }
    public var byLayer: RotateSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: RotateSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .rotate(self)) }
}

extension SymbolEffect where Self == RotateSymbolEffect {
    public static var rotate: RotateSymbolEffect { RotateSymbolEffect() }
}

/// A symbol grows and shrinks a little, as if breathing (`Symbols.BreatheSymbolEffect`).
public struct BreatheSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    enum BreatheStyle: Hashable, Sendable {
        /// It also fades.
        case dim
        /// It only grows and shrinks.
        case scale
    }

    var style: BreatheStyle?
    var isLayered: Bool?

    init() {}

    public var pulse: BreatheSymbolEffect { var effect = self; effect.style = .dim; return effect }
    public var plain: BreatheSymbolEffect { var effect = self; effect.style = .scale; return effect }
    public var byLayer: BreatheSymbolEffect { var effect = self; effect.isLayered = true; return effect }
    public var wholeSymbol: BreatheSymbolEffect { var effect = self; effect.isLayered = false; return effect }
    public var configuration: SymbolEffectConfiguration { SymbolEffectConfiguration(effect: .breathe(self)) }
}

extension SymbolEffect where Self == BreatheSymbolEffect {
    public static var breathe: BreatheSymbolEffect { BreatheSymbolEffect() }
}
#endif
