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
    /// Fallback equality for non-`Equatable` values: compares raw bytes if POD, otherwise `false` [?].
    public static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool {
        if _isPOD(Value.self) {
            return withUnsafeBytes(of: lhs) { lBytes in
                withUnsafeBytes(of: rhs) { rBytes in
                    lBytes.elementsEqual(rBytes)
                }
            }
        }
        return false
    }
}
