import Foundation

// MARK: - AttributedTextFormatting & Protocols

/// Scope definition for attributed text formatting attributes (`SwiftUICore.AttributedTextFormattingDefinition`).
public protocol AttributedTextFormattingDefinition {
    var name: String { get }
}

/// Value constraint validator for attributed text attributes (`SwiftUICore.AttributedTextValueConstraint`).
public protocol AttributedTextValueConstraint {
    func validate(_ value: Any) -> Bool
}

/// Formatting options for attributed text rendering (`SwiftUICore.AttributedTextFormatting`).
public enum AttributedTextFormatting: Sendable, Equatable, Hashable {
    case plain
    case markdown
    case html
}

// MARK: - AXChartDescriptorRepresentable

/// A protocol that generates an accessibility chart descriptor (`SwiftUICore.AXChartDescriptorRepresentable`).
public protocol AXChartDescriptorRepresentable {
    associatedtype ChartDescriptorType: Sendable
    func makeChartDescriptor() -> ChartDescriptorType
}

// MARK: - WorldRecenterPhase

/// The phase of a world recentering operation (`SwiftUICore.WorldRecenterPhase`).
public enum WorldRecenterPhase: Sendable, Equatable, Hashable {
    case requested
    case pending
    case recentered
    case failed
}

// MARK: - _DeviceVariant

/// Internal enumeration representing hardware device variants (`SwiftUICore._DeviceVariant`).
public enum _DeviceVariant: Sendable, Equatable, Hashable {
    case phone
    case pad
    case mac
    case tv
    case watch
    case vision
}
