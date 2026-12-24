#if canImport(Accessibility)
import Accessibility
#endif
import Foundation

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
    /// How it is asked for.
    @_spi(Host) public enum Kind: Equatable, Sendable {
        case press, cancel, delete, showMenu
        /// A person chooses it by its name.
        case named(String)
    }

    @_spi(Host) public var kind: Kind
    @_spi(Host) public var handler: () -> Void

    /// The name a person chooses it by; empty for the ones that have a way of their own.
    @_spi(Host) public var name: String { if case .named(let name) = kind { name } else { "" } }

    @_spi(Host) public init(_ kind: Kind, handler: @escaping () -> Void) {
        self.kind = kind
        self.handler = handler
    }

    @_spi(Host) public init(name: String, handler: @escaping () -> Void) {
        self.init(name.isEmpty ? .press : .named(name), handler: handler)
    }
}

/// What an element is for assistive technologies.
@_spi(Host) public enum _AccessibilityRole: Equatable, Sendable {
    case staticText, image, heading, group, unknown
    case button, link, popUpButton, menuButton, disclosure, checkBox, `switch`, toggle, radioButton, slider, stepper
    case textField, secureField, textArea, colorWell, date
    case radioGroup, progress, busy, scrollArea, list, table, row, cell, columnHeader, tab, tabGroup, split, splitter

    /// Whether a person does something with it.
    var isControl: Bool {
        switch self {
        case .button, .link, .popUpButton, .menuButton, .disclosure, .checkBox, .switch, .toggle, .radioButton, .slider,
             .stepper, .textField, .secureField, .textArea, .colorWell, .date, .tab: true
        default: false
        }
    }
}

/// An identifier that is only good in a namespace.
@_spi(Host) public struct _NamespacedID: Hashable {
    let namespace: Namespace.ID
    let id: AnyHashable

    @_spi(Host) public init(_ id: AnyHashable, in namespace: Namespace.ID) {
        self.namespace = namespace
        self.id = id
    }
}

/// What ties an element to others.
@_spi(Host) public enum _AccessibilityLink: Hashable {
    /// It is the label of the ones that are the content of the same pair.
    case label(_NamespacedID)
    case content(_NamespacedID)
    /// The ones of a group are reached from each other.
    case group(_NamespacedID)
    /// A rotor goes to it by this name.
    case rotorEntry(_NamespacedID)
}

/// A list of places that a person goes through one by one.
@_spi(Host) public struct _AccessibilityRotor {
    @_spi(Host) public struct Entry {
        /// What it goes to: the view with an identifier, or part of the text of the view with the rotor.
        @_spi(Host) public enum Target {
            case id(AnyHashable)
            case named(_NamespacedID)
            case own
        }

        @_spi(Host) public var label: String?
        @_spi(Host) public var target: Target
        @_spi(Host) public var textRange: Range<String.Index>?
        /// Gets the view ready to be shown.
        @_spi(Host) public var prepare: () -> Void

        @_spi(Host) public init(label: String?, target: Target, textRange: Range<String.Index>? = nil,
                                prepare: @escaping () -> Void = {}) {
            self.label = label
            self.target = target
            self.textRange = textRange
            self.prepare = prepare
        }
    }

    /// The one of the system it takes the place of, or its name.
    @_spi(Host) public var system: String?
    @_spi(Host) public var label: String
    @_spi(Host) public var entries: () -> [Entry]

    @_spi(Host) public init(system: String? = nil, label: String, entries: @escaping () -> [Entry]) {
        self.system = system
        self.label = label
        self.entries = entries
    }
}

/// Whether assistive technologies are on a view, which a view can also ask for.
@_spi(Host) public struct _AccessibilityFocus {
    @_spi(Host) public var get: () -> Bool
    @_spi(Host) public var set: (Bool) -> Void

    @_spi(Host) public init(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) {
        self.get = get
        self.set = set
    }
}

/// What assistive technologies read and change of a text that is typed: what is selected of it and where its lines
/// begin, in characters.
@_spi(Host) public struct _AccessibilityText {
    /// The text as it is shown: a password is as many bullets.
    @_spi(Host) public var text: () -> String
    @_spi(Host) public var selection: () -> Range<Int>
    @_spi(Host) public var select: (Range<Int>) -> Void
    /// Types over what is selected.
    @_spi(Host) public var replaceSelection: (String) -> Void
    @_spi(Host) public var lineStarts: () -> [Int]

    @_spi(Host) public init(text: @escaping () -> String, selection: @escaping () -> Range<Int>,
                            select: @escaping (Range<Int>) -> Void, replaceSelection: @escaping (String) -> Void,
                            lineStarts: @escaping () -> [Int] = { [0] }) {
        self.text = text
        self.selection = selection
        self.select = select
        self.replaceSelection = replaceSelection
        self.lineStarts = lineStarts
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
    @_spi(Host) public var role: _AccessibilityRole?
    /// The value of a control that has a number for it, and between which ones it goes.
    @_spi(Host) public var number: Double?
    /// The value of what chooses a date.
    @_spi(Host) public var date: Date?
    @_spi(Host) public var range: ClosedRange<Double>?
    @_spi(Host) public var placeholder: String?
    @_spi(Host) public var isDisabled: Bool?
    /// Types a value over the one there is.
    @_spi(Host) public var setValue: ((String) -> Void)?
    @_spi(Host) public var text: _AccessibilityText?
    /// The region that takes the keyboard for it.
    @_spi(Host) public var keyboardRegion: UInt64?
    @_spi(Host) public var links: [_AccessibilityLink] = []
    @_spi(Host) public var rotors: [_AccessibilityRotor] = []
    @_spi(Host) public var focus: [_AccessibilityFocus] = []
    /// Moves what it shows to one side.
    @_spi(Host) public var scroll: ((Edge) -> Void)?
    /// Makes what it shows bigger, or smaller, about a point of its frame.
    @_spi(Host) public var zoom: ((_ isIn: Bool, _ location: UnitPoint, _ point: LayoutPoint) -> Void)?
    #if canImport(Accessibility)
    @_spi(Host) public var chart: _AccessibilityChart?
    #endif

    @_spi(Host) public init() {}

    /// Whether it says something that needs an element, for a view that has none.
    var isWorthAnElement: Bool {
        var rest = self
        rest.links = []
        rest.isDisabled = nil
        return !rest.isEmpty
    }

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
        result.role = role ?? inner.role
        // A value given as text takes the place of the number.
        result.number = number ?? (value == nil ? inner.number : nil)
        result.date = date ?? (value == nil ? inner.date : nil)
        result.range = range ?? inner.range
        result.placeholder = placeholder ?? inner.placeholder
        result.isDisabled = isDisabled ?? inner.isDisabled
        result.setValue = setValue ?? inner.setValue
        result.text = text ?? inner.text
        result.keyboardRegion = keyboardRegion ?? inner.keyboardRegion
        result.links = inner.links + links
        result.rotors = inner.rotors + rotors
        result.focus = inner.focus + focus
        result.scroll = scroll ?? inner.scroll
        result.zoom = zoom ?? inner.zoom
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

    /// What answers may have kept something of the view as it was, so details with it are always new.
    private var answers: Bool {
        !actions.isEmpty || adjust != nil || setValue != nil || text != nil || !rotors.isEmpty || !focus.isEmpty || scroll != nil || zoom != nil
    }

    @_spi(Host) public static func == (lhs: Self, rhs: Self) -> Bool {
        guard !lhs.answers, !rhs.answers else { return false }
        var same = lhs.value == rhs.value && lhs.hint == rhs.hint && lhs.identifier == rhs.identifier
            && lhs.traits == rhs.traits && lhs.removedTraits == rhs.removedTraits
            && lhs.headingLevel == rhs.headingLevel && lhs.textContentType == rhs.textContentType
            && lhs.customContent == rhs.customContent && lhs.sortPriority == rhs.sortPriority
            && lhs.inputLabels == rhs.inputLabels && lhs.activationPoint == rhs.activationPoint
        same = same && lhs.role == rhs.role && lhs.number == rhs.number && lhs.date == rhs.date && lhs.range == rhs.range
            && lhs.placeholder == rhs.placeholder && lhs.isDisabled == rhs.isDisabled
            && lhs.keyboardRegion == rhs.keyboardRegion && lhs.links == rhs.links
        #if canImport(Accessibility)
        same = same && lhs.chart === rhs.chart
        #endif
        return same
    }
}
