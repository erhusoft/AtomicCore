import Foundation

/// Transaction value carried in graph evaluation (`SwiftUI.Transaction` [O, FASE2 §1.1, FASE5 §2]).
public struct Transaction: Equatable, Sendable {
    /// Provisional transaction identifier / seed for host tests.
    @_spi(Host) public var id: Int

    /// Whether animations are disabled in this transaction.
    public var disablesAnimations: Bool

    /// The animation carried by this transaction, if any.
    public var animation: Animation? {
        didSet { setsAnimation = true }
    }
    /// Whether it says how to animate, even if it is not at all.
    private var setsAnimation = false

    /// The values under `TransactionKey`s.
    var values = TransactionValues()
    /// What to run once the animations of this transaction are done.
    var completions = TransactionCompletions()

    /// Runs `completion` once the animations this transaction starts are done
    /// (`SwiftUI.Transaction.addAnimationCompletion(criteria:_:)`).
    public mutating func addAnimationCompletion(
        criteria: AnimationCompletionCriteria = .logicallyComplete, _ completion: @escaping () -> Void
    ) {
        completions.actions.append(TransactionCompletions.Action(criteria: criteria, run: completion))
    }

    /// Whether the change comes from something that keeps changing, such as a drag (`SwiftUI.Transaction.isContinuous`).
    public var isContinuous = false
    /// Whether the velocity of the changes is kept for the animation that follows them.
    public var tracksVelocity = false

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

/// The completions of a transaction. They take no part in comparing transactions.
struct TransactionCompletions: Equatable, @unchecked Sendable {
    /// Told apart from others, as every change made in the transaction carries it and it runs once.
    final class Action {
        let criteria: AnimationCompletionCriteria
        let run: () -> Void

        init(criteria: AnimationCompletionCriteria = .logicallyComplete, run: @escaping () -> Void) {
            self.criteria = criteria
            self.run = run
        }
    }

    var actions: [Action] = []

    /// Adds those of `other` that are not here yet.
    mutating func formUnion(_ other: TransactionCompletions) {
        for action in other.actions where !actions.contains(where: { $0 === action }) { actions.append(action) }
    }

    static func == (lhs: TransactionCompletions, rhs: TransactionCompletions) -> Bool { true }
}

extension Transaction {
    /// Whether what is changed in both can be taken in at once.
    func goesTogether(with other: Transaction) -> Bool {
        self == other && setsAnimation == other.setsAnimation && completions.actions.elementsEqual(other.completions.actions, by: ===)
    }
}

// MARK: - Global Transaction & Animation Functions

/// Each thread has its own, so that the animation of one is never picked up by the changes of another.
private enum TransactionContext {
    private static let key = "AtomicCore.currentTransaction"

    static var current: Transaction? {
        get { Thread.current.threadDictionary[key] as? Transaction }
        set { Thread.current.threadDictionary[key] = newValue }
    }
}

/// Executes a closure within the context of a given transaction (`SwiftUI.withTransaction`).
public func withTransaction<Result>(_ transaction: Transaction, _ body: () throws -> Result) rethrows -> Result {
    let previous = TransactionContext.current
    GraphHost.takeInObjectWrites(before: transaction)
    TransactionContext.current = transaction
    defer {
        TransactionContext.current = previous
    }
    return try body()
}

/// Returns the current active transaction in the calling context, or a default transaction if none is active.
public var _currentTransaction: Transaction {
    TransactionContext.current ?? Transaction()
}

/// Executes a closure with an animation (`SwiftUI.withAnimation`).
public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    var transaction = Transaction()
    transaction.animation = animation
    return try withTransaction(transaction, body)
}


/// Runs `body` with `animation`, and `completion` once what it changed has finished animating
/// (`SwiftUI.withAnimation(_:completionCriteria:_:completion:)`).
public func withAnimation<Result>(
    _ animation: Animation? = .default,
    completionCriteria: AnimationCompletionCriteria = .logicallyComplete,
    _ body: () throws -> Result,
    completion: @escaping () -> Void
) rethrows -> Result {
    var transaction = Transaction()
    transaction.animation = animation
    transaction.addAnimationCompletion(criteria: completionCriteria, completion)
    return try withTransaction(transaction, body)
}
