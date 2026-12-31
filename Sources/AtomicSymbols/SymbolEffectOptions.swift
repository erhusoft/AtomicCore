#if !canImport(Symbols)
/// How fast a symbol effect plays and how many times it repeats (`Symbols.SymbolEffectOptions`).
///
/// Its fields are those of Apple's, so that who reads them by reflection finds the same.
public struct SymbolEffectOptions: Hashable, Sendable {
    /// How many times an effect plays.
    enum RepeatOption: Hashable, Sendable {
        case count(Int)
        case indefinite
    }

    var speed = 1.0
    var `repeat`: RepeatOption?
    var prefersContinuous = false
    var repeatDelay: Double?

    public static var `default`: SymbolEffectOptions { SymbolEffectOptions() }

    public static func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions.default.speed(speed) }

    /// The options, playing `speed` times as fast.
    public func speed(_ speed: Double) -> SymbolEffectOptions {
        var options = self
        options.speed = speed
        return options
    }

    public static func `repeat`(_ count: Int?) -> SymbolEffectOptions { SymbolEffectOptions.default.repeat(count) }

    /// The options, repeating `count` times; `nil` leaves it to the effect.
    public func `repeat`(_ count: Int?) -> SymbolEffectOptions {
        var options = self
        options.repeat = count.map { .count($0) }
        options.prefersContinuous = false
        options.repeatDelay = nil
        return options
    }

    public static var repeating: SymbolEffectOptions { SymbolEffectOptions.default.repeating }

    /// The options, repeating while the effect is active.
    public var repeating: SymbolEffectOptions { self.repeat(.periodic) }

    public static var nonRepeating: SymbolEffectOptions { SymbolEffectOptions.default.nonRepeating }

    /// The options, playing once.
    public var nonRepeating: SymbolEffectOptions { self.repeat(1) }
}

extension SymbolEffectOptions {
    /// How an effect repeats: again after a pause, or without stopping (`Symbols.SymbolEffectOptions.RepeatBehavior`).
    /// What a way of repeating asks for.
    struct _RepeatStyle {
        var _prefersContinuous: Bool
        var _delay: Double?
        var _count: RepeatOption
    }

    public struct RepeatBehavior {
        var _backing: _RepeatStyle

        /// Again and again, with the pause of the system in between.
        public static var periodic: RepeatBehavior { periodic() }

        /// `count` times, or while the effect is active, with `delay` seconds in between.
        public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> RepeatBehavior {
            RepeatBehavior(_backing: _RepeatStyle(_prefersContinuous: false, _delay: delay,
                                                  _count: count.map { .count($0) } ?? .indefinite))
        }

        /// Without stopping, while the effect is active.
        public static var continuous: RepeatBehavior {
            RepeatBehavior(_backing: _RepeatStyle(_prefersContinuous: true, _delay: nil, _count: .indefinite))
        }
    }

    /// The options, repeating as `behavior` says.
    public func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions {
        var options = self
        options.repeat = behavior._backing._count
        options.prefersContinuous = behavior._backing._prefersContinuous
        options.repeatDelay = behavior._backing._delay
        return options
    }

    public static func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions {
        SymbolEffectOptions.default.repeat(behavior)
    }
}
#endif
