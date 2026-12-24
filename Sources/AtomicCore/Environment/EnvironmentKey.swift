import AtomicGraph

/// A key for accessing values in an ``EnvironmentValues`` container (`SwiftUI.EnvironmentKey`, 307 symbols
/// [O, DISENO-FRONTERA §2, FASE5 §1 #7-8]).
public protocol EnvironmentKey {
    /// The associated value type stored for this key.
    associatedtype Value

    /// The default value used when the key is not explicitly set in ``EnvironmentValues``.
    static var defaultValue: Self.Value { get }

    /// Compares two values of this key for equality (`EnvironmentKey._valuesEqual` [O, FASE5 §1 #8, §3]).
    ///
    /// Uses `ValuePolicy.comparison(.equatableAlways)` semantics (mode `0x103`, measured in `NativeProbe` [O]): `==` when `Value`
    /// conforms to `Equatable` (including POD structs).
    static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool
}

extension EnvironmentKey where Value: Equatable {
    /// Default equality implementation using `Equatable.==` (`0x103` / `ValuePolicy.comparison(.equatableAlways)` [O]).
    public static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool {
        lhs == rhs
    }
}

extension EnvironmentKey {
    /// Equality of values that are not `Equatable`: of what they are made of, and of objects whether they are the same one.
    public static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool {
        compareValues(lhs, rhs, options: ComparisonOptions(mode: .equatableAlways))
    }
}

/// Whether what a host gives to work with, kept as a protocol, is the same thing. Compared as the protocol there would be
/// bytes around it that say nothing.
func isSameTool(_ lhs: Any, _ rhs: Any) -> Bool {
    func isSame<Tool>(_ tool: Tool) -> Bool {
        guard type(of: rhs) == Tool.self, let other = rhs as? Tool else { return false }
        return MemoryLayout<Tool>.size == 0 || compareValues(tool, other, options: ComparisonOptions(mode: .equatableAlways))
    }
    return _openExistential(lhs, do: isSame)
}
