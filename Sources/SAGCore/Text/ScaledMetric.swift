import Foundation

/// A dynamic property that scales a numeric value according to the current Dynamic Type size (`SwiftUI.ScaledMetric`).
@propertyWrapper
public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize: DynamicTypeSize

    private let baseValue: Value
    private let textStyle: Font.TextStyle?

    public init(wrappedValue: Value) {
        self.baseValue = wrappedValue
        self.textStyle = nil
    }

    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle) {
        self.baseValue = wrappedValue
        self.textStyle = textStyle
    }

    public var wrappedValue: Value {
        let scale = dynamicTypeScaleFactor(for: dynamicTypeSize)
        return Value(Double(baseValue) * scale)
    }

    private func dynamicTypeScaleFactor(for size: DynamicTypeSize) -> Double {
        switch size {
        case .xSmall: return 0.8
        case .small: return 0.85
        case .medium: return 0.9
        case .large: return 1.0 // Standard baseline
        case .xLarge: return 1.1
        case .xxLarge: return 1.2
        case .xxxLarge: return 1.35
        case .accessibility1: return 1.6
        case .accessibility2: return 1.9
        case .accessibility3: return 2.35
        case .accessibility4: return 2.75
        case .accessibility5: return 3.1
        }
    }
}
