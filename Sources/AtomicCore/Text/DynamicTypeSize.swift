import Foundation

/// A dynamic type size for responsive typography (`SwiftUI.DynamicTypeSize`).
public enum DynamicTypeSize: Hashable, Comparable, CaseIterable, Sendable {
    case xSmall
    case small
    case medium
    case large
    case xLarge
    case xxLarge
    case xxxLarge
    case accessibility1
    case accessibility2
    case accessibility3
    case accessibility4
    case accessibility5

    public var isAccessibilitySize: Bool {
        switch self {
        case .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5:
            return true
        default:
            return false
        }
    }

    public static func < (lhs: DynamicTypeSize, rhs: DynamicTypeSize) -> Bool {
        guard let leftIdx = allCases.firstIndex(of: lhs),
              let rightIdx = allCases.firstIndex(of: rhs) else {
            return false
        }
        return leftIdx < rightIdx
    }
}

/// A size category that determines preferred content size (`SwiftUI.ContentSizeCategory`).
public enum ContentSizeCategory: Hashable, CaseIterable, Sendable {
    case extraSmall
    case small
    case medium
    case large
    case extraLarge
    case extraExtraLarge
    case extraExtraExtraLarge
    case accessibilityMedium
    case accessibilityLarge
    case accessibilityExtraLarge
    case accessibilityExtraExtraLarge
    case accessibilityExtraExtraExtraLarge

    public var isAccessibilityCategory: Bool {
        switch self {
        case .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge,
             .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge:
            return true
        default:
            return false
        }
    }
}

/// A font weight used to enhance text contrast and legibility (`SwiftUI.LegibilityWeight`).
public enum LegibilityWeight: Hashable, Sendable {
    case regular
    case bold
}

extension EnvironmentValues {
    private struct DynamicTypeSizeKey: EnvironmentKey {
        static let defaultValue: DynamicTypeSize = .large
    }

    private struct LegibilityWeightKey: EnvironmentKey {
        static let defaultValue: LegibilityWeight? = nil
    }

    public var dynamicTypeSize: DynamicTypeSize {
        get { self[DynamicTypeSizeKey.self] }
        set { self[DynamicTypeSizeKey.self] = newValue }
    }

    public var legibilityWeight: LegibilityWeight? {
        get { self[LegibilityWeightKey.self] }
        set { self[LegibilityWeightKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Sets the dynamic type size for this view and its child hierarchy.
    public func dynamicTypeSize(_ size: DynamicTypeSize) -> some View {
        environment(\.dynamicTypeSize, size)
    }

    /// Limits the dynamic type size of this view and child hierarchy to a specified range.
    public func dynamicTypeSize<T: RangeExpression & Sendable>(_ range: T) -> some View where T.Bound == DynamicTypeSize {
        modifier(_DynamicTypeSizeRangeModifier(range: AnyRangeExpression(range)))
    }
}

private struct AnyRangeExpression<Bound: Comparable>: @unchecked Sendable {
    private let _contains: (Bound) -> Bool

    init<T: RangeExpression>(_ range: T) where T.Bound == Bound {
        self._contains = { range.contains($0) }
    }

    func contains(_ element: Bound) -> Bool {
        _contains(element)
    }
}

private struct _DynamicTypeSizeRangeModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let range: AnyRangeExpression<DynamicTypeSize>
    @Environment(\.dynamicTypeSize) private var currentSize: DynamicTypeSize

    func body(content: Content) -> some View {
        let clampedSize: DynamicTypeSize
        if range.contains(currentSize) {
            clampedSize = currentSize
        } else {
            // Find closest bound
            let all = DynamicTypeSize.allCases
            let validSizes = all.filter { range.contains($0) }
            if let first = validSizes.first, currentSize < first {
                clampedSize = first
            } else if let last = validSizes.last, currentSize > last {
                clampedSize = last
            } else {
                clampedSize = currentSize
            }
        }

        return content.environment(\.dynamicTypeSize, clampedSize)
    }
}


extension DynamicTypeSize {
    /// The dynamic type size of `category` (`SwiftUI.DynamicTypeSize.init(_:)`).
    public init?(_ category: ContentSizeCategory) {
        guard let index = ContentSizeCategory.allCases.firstIndex(of: category) else { return nil }
        self = DynamicTypeSize.allCases[index]
    }
}

extension ContentSizeCategory {
    /// The size category of `size` (`SwiftUI.ContentSizeCategory.init(_:)`).
    public init?(_ size: DynamicTypeSize) {
        guard let index = DynamicTypeSize.allCases.firstIndex(of: size) else { return nil }
        self = ContentSizeCategory.allCases[index]
    }
}

extension EnvironmentValues {
    /// The size of content, as a category: the dynamic type size under its older name
    /// (`SwiftUI.EnvironmentValues.sizeCategory`).
    public var sizeCategory: ContentSizeCategory {
        get { ContentSizeCategory(dynamicTypeSize) ?? .large }
        set { dynamicTypeSize = DynamicTypeSize(newValue) ?? .large }
    }
}
