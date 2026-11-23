/// Transaction value carried in graph evaluation (`SwiftUI.Transaction` [O, FASE2 §1.1, FASE5 §2]).
public struct Transaction: Equatable, Sendable {
    /// Provisional transaction identifier / seed for host tests.
    @_spi(Host) public var id: Int

    /// Whether animations are disabled in this transaction.
    public var disablesAnimations: Bool

    /// The animation carried by this transaction, if any.
    public var animation: Animation?

    /// Duration in seconds of the animation, preserving backwards-compatibility.
    public var animationDuration: Double? {
        get { animation?.duration }
        set {
            if let newValue {
                animation = .linear(duration: newValue)
            } else {
                animation = nil
            }
        }
    }

    /// Creates a transaction.
    public init(id: Int = 0, disablesAnimations: Bool = false, animation: Animation? = nil) {
        self.id = id
        self.disablesAnimations = disablesAnimations
        self.animation = animation
    }

    /// Convenience initializer with duration for existing test compatibility.
    public init(id: Int = 0, disablesAnimations: Bool = false, animationDuration: Double?) {
        self.id = id
        self.disablesAnimations = disablesAnimations
        if let animationDuration {
            self.animation = .linear(duration: animationDuration)
        } else {
            self.animation = nil
        }
    }
}
