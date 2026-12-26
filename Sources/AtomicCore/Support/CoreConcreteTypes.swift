import Foundation

// MARK: - AnyLocationBase & AnyLocation

/// Base non-generic class for graph locations (`SwiftUI.AnyLocationBase`).
open class AnyLocationBase {
    public init() {}
}

/// A type-erased base class for location storage in SwiftUI (`SwiftUI.AnyLocation`).
open class AnyLocation<Value>: AnyLocationBase {
    public override init() {
        super.init()
    }

    open func get() -> Value {
        fatalError("AnyLocation.get() must be overridden")
    }

    open func set(_ newValue: Value) {
        fatalError("AnyLocation.set() must be overridden")
    }
}

// MARK: - _ImpossibleActor

/// An internal actor sentinel used for unreachable actor contexts (`SwiftUI._ImpossibleActor`).
@globalActor public actor _ImpossibleActor {
    public static let shared = _ImpossibleActor()
    private init() {}

    public func checkAlive() -> Bool {
        true
    }
}

// MARK: - RoundedRectangularShape

/// A shape that describes a rectangle with rounded corners (`SwiftUI.RoundedRectangularShape`).
public protocol RoundedRectangularShape: Shape {}

extension RoundedRectangle: RoundedRectangularShape {}
extension Capsule: RoundedRectangularShape {}
extension UnevenRoundedRectangle: RoundedRectangularShape {}
extension Rectangle: RoundedRectangularShape {}

// MARK: - ButtonSizing

/// A description of button sizing behavior (`SwiftUI.ButtonSizing`).
public struct ButtonSizing: Equatable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let automatic = ButtonSizing(rawValue: 0)
    public static let standard = ButtonSizing(rawValue: 1)
    public static let fitted = ButtonSizing(rawValue: 2)
    public static let flexible = ButtonSizing(rawValue: 3)
}

// MARK: - Chirality & LayoutProperties

/// Represents sidedness or handedness in layout and controls (`SwiftUI.Chirality`).
public enum Chirality: Int, Sendable, Equatable, Hashable {
    case none = 0
    case left = 1
    case right = 2
}

/// What a layout is like for the views in it (`SwiftUI.LayoutProperties`).
public struct LayoutProperties: Sendable, Equatable {
    /// The axis the layout lines its views up along, which says how a `Spacer` grows and a `Divider` goes. `nil` for
    /// one that does not line them up.
    public var stackOrientation: Axis?

    public init() {}
}
