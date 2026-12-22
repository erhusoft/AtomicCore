#if canImport(Accessibility)
import Accessibility
#endif

/// One piece of custom content of an accessibility element: a value under a label, which assistive technologies offer
/// apart from the element's label and value.
@_spi(Host) public struct _AccessibilityCustomContent: Equatable {
    @_spi(Host) public var key: AccessibilityCustomContentKey
    @_spi(Host) public var value: String
    /// Whether it is read out with the element, not only when asked for.
    @_spi(Host) public var isHighImportance: Bool

    @_spi(Host) public init(key: AccessibilityCustomContentKey, value: String, isHighImportance: Bool = false) {
        self.key = key
        self.value = value
        self.isHighImportance = isHighImportance
    }

    @_spi(Host) public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.key == rhs.key && lhs.key.label?.rawString == rhs.key.label?.rawString && lhs.value == rhs.value
            && lhs.isHighImportance == rhs.isHighImportance
    }
}

#if canImport(Accessibility)
/// A chart's description for assistive technologies, made when one first asks for it and kept up to date after.
@_spi(Host) public final class _AccessibilityChart {
    private let make: () -> AXChartDescriptor
    private let update: (AXChartDescriptor) -> Void
    private var made: AXChartDescriptor?

    @_spi(Host) public init<R: AXChartDescriptorRepresentable>(_ representable: R) {
        make = { representable.makeChartDescriptor() }
        update = { representable.updateChartDescriptor($0) }
    }

    /// Whether the description has been made.
    @_spi(Host) public var hasDescriptor: Bool { made != nil }

    /// The description, made the first time and brought up to date with `latest` after.
    @_spi(Host) public func makeDescriptor(updatingFrom latest: _AccessibilityChart? = nil) -> AXChartDescriptor {
        if let made {
            if let latest, latest !== self { latest.update(made) }
            return made
        }
        let descriptor = make()
        made = descriptor
        return descriptor
    }
}
#endif

/// Something assistive technologies can ask a view to do.
@_spi(Host) public struct _AccessibilityAction {
    /// The name a person chooses it by; empty for the one a press runs.
    @_spi(Host) public var name: String
    @_spi(Host) public var handler: () -> Void

    @_spi(Host) public init(name: String, handler: @escaping () -> Void) {
        self.name = name
        self.handler = handler
    }
}

/// Where in a view, or in its window, assistive technologies click.
@_spi(Host) public enum _AccessibilityPoint: Equatable {
    case unit(UnitPoint)
    case absolute(x: Double, y: Double)
}

/// What assistive technologies are told of a view besides its label: its value, hint, identifier, traits, heading
/// level, kind of text, custom content and chart.
@_spi(Host) public struct _AccessibilityDetails: Equatable {
    @_spi(Host) public var value: String?
    @_spi(Host) public var hint: String?
    @_spi(Host) public var identifier: String?
    @_spi(Host) public var traits: AccessibilityTraits = []
    @_spi(Host) public var removedTraits: AccessibilityTraits = []
    @_spi(Host) public var headingLevel: AccessibilityHeadingLevel?
    @_spi(Host) public var textContentType: AccessibilityTextContentType?
    @_spi(Host) public var customContent: [_AccessibilityCustomContent] = []
    @_spi(Host) public var actions: [_AccessibilityAction] = []
    /// Changes the value one step up, or down.
    @_spi(Host) public var adjust: ((_ isIncrement: Bool) -> Void)?
    @_spi(Host) public var sortPriority: Double?
    @_spi(Host) public var inputLabels: [String] = []
    @_spi(Host) public var activationPoint: _AccessibilityPoint?
    #if canImport(Accessibility)
    @_spi(Host) public var chart: _AccessibilityChart?
    #endif

    @_spi(Host) public init() {}

    /// Whether it tells nothing.
    var isEmpty: Bool { self == _AccessibilityDetails() }

    /// These details, set by a view around one with `inner`: what both set is this one's; traits and custom content
    /// gather, the custom content of a key replacing the inner one's.
    func applied(over inner: _AccessibilityDetails?) -> _AccessibilityDetails {
        guard let inner else { return self }
        var result = inner
        result.value = value ?? inner.value
        result.hint = hint ?? inner.hint
        result.identifier = identifier ?? inner.identifier
        result.traits = inner.traits.union(traits)
        result.removedTraits = inner.removedTraits.union(removedTraits)
        result.headingLevel = headingLevel ?? inner.headingLevel
        result.textContentType = textContentType ?? inner.textContentType
        result.actions = inner.actions + actions
        result.adjust = adjust ?? inner.adjust
        result.sortPriority = sortPriority ?? inner.sortPriority
        result.inputLabels = inputLabels.isEmpty ? inner.inputLabels : inputLabels
        result.activationPoint = activationPoint ?? inner.activationPoint
        for content in customContent {
            if let index = result.customContent.firstIndex(where: { $0.key == content.key }) {
                result.customContent[index] = content
            } else {
                result.customContent.append(content)
            }
        }
        #if canImport(Accessibility)
        result.chart = chart ?? inner.chart
        #endif
        return result
    }

    @_spi(Host) public static func == (lhs: Self, rhs: Self) -> Bool {
        var same = lhs.value == rhs.value && lhs.hint == rhs.hint && lhs.identifier == rhs.identifier
            && lhs.traits == rhs.traits && lhs.removedTraits == rhs.removedTraits
            && lhs.headingLevel == rhs.headingLevel && lhs.textContentType == rhs.textContentType
            && lhs.customContent == rhs.customContent && lhs.actions.map(\.name) == rhs.actions.map(\.name)
            && (lhs.adjust == nil) == (rhs.adjust == nil) && lhs.sortPriority == rhs.sortPriority
            && lhs.inputLabels == rhs.inputLabels && lhs.activationPoint == rhs.activationPoint
        #if canImport(Accessibility)
        same = same && lhs.chart === rhs.chart
        #endif
        return same
    }
}
