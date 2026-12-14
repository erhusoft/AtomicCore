import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

// MARK: - _Test & _Benchmark

/// Protocol for internal UI testing and lifecycle validation (`SwiftUI._Test`).
public protocol _Test {
    func setUpTest()
    func tearDownTest()
    func tearDownTestWithError() throws
}

extension _Test {
    public func setUpTest() {}
    public func tearDownTest() {}
    public func tearDownTestWithError() throws {}
}

/// Host environment capable of executing benchmarking render passes (`SwiftUI._BenchmarkHost`).
public protocol _BenchmarkHost: AnyObject {
    func _renderForTest(interval: Double)
    func _renderAsyncForTest(interval: Double) -> Bool
    func _performScrollTest(startOffset: CGFloat, iterations: Int, delta: CGFloat, length: CGFloat, completion: (() -> Void)?)
}

extension _BenchmarkHost {
    public func _renderForTest(interval: Double) {}
    public func _renderAsyncForTest(interval: Double) -> Bool { true }
    public func _performScrollTest(startOffset: CGFloat, iterations: Int, delta: CGFloat, length: CGFloat, completion: (() -> Void)?) {
        completion?()
    }
}

/// A benchmark test definition (`SwiftUI._Benchmark`).
public protocol _Benchmark: _Test {
    func measure(host: any _BenchmarkHost) -> [Double]
}

extension _Benchmark {
    public func measure(host: any _BenchmarkHost) -> [Double] {
        host._renderForTest(interval: 0.016)
        return [0.016]
    }
}

// MARK: - _Detachable & _DetachableProperties

/// OptionSet of properties that can be detached during graph evaluation (`SwiftUI._DetachableProperties`).
public struct _DetachableProperties: OptionSet, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let position = _DetachableProperties(rawValue: 1 << 0)
    public static let dimensions = _DetachableProperties(rawValue: 1 << 1)
    public static let environment = _DetachableProperties(rawValue: 1 << 2)
    public static let transaction = _DetachableProperties(rawValue: 1 << 3)
    public static let layout = _DetachableProperties(rawValue: 1 << 4)
    public static let all: _DetachableProperties = [.position, .dimensions, .environment, .transaction, .layout]
}

/// Protocol for preferences or layout nodes that can be detached from the primary hierarchy (`SwiftUI._Detachable`).
public protocol _Detachable {
    static func matches<K: PreferenceKey>(key: K.Type) -> Bool
    static var detachedProperties: _DetachableProperties { get }
}

extension _Detachable {
    public static func matches<K: PreferenceKey>(key: K.Type) -> Bool {
        false
    }

    public static var detachedProperties: _DetachableProperties {
        _DetachableProperties.all
    }
}

// MARK: - _FormatSpecifiable

/// Protocol for types that provide standard format specifiers and CVarArg conversions (`SwiftUI._FormatSpecifiable`).
public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: Self._Arg { get }
    var _specifier: String { get }
}

/// Custom concrete type conforming to `_FormatSpecifiable` for tests and internal string formatting.
public struct _FormatSpecValue<T: CVarArg & Equatable>: _FormatSpecifiable {
    public var _arg: T
    public var _specifier: String

    public init(arg: T, specifier: String) {
        self._arg = arg
        self._specifier = specifier
    }
}

// MARK: - _RemoveGlobalActorIsolation

/// Protocol marker to disable global actor isolation on certain internal views/nodes (`SwiftUI._RemoveGlobalActorIsolation`).
public protocol _RemoveGlobalActorIsolation {}

// MARK: - _GraphInputs & _GraphInputsModifier

/// Internal graph input structure for view evaluation (`SwiftUI._GraphInputs`).
public struct _GraphInputs: @unchecked Sendable {
    public init() {}
}

/// Modifier protocol that mutates graph inputs during layout/view tree propagation (`SwiftUI._GraphInputsModifier`).
public protocol _GraphInputsModifier {
    static func _makeInputs(modifier: _GraphValue<Self>, inputs: inout _GraphInputs)
}

extension _GraphInputsModifier {
    public static func _makeInputs(modifier: _GraphValue<Self>, inputs: inout _GraphInputs) {}
}
