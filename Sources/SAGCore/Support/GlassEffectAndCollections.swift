import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

// MARK: - Glass Effects

/// A container that applies a glass material effect to its shape (`SwiftUI.GlassEffectContainer`).
public struct GlassEffectContainer<S: Shape & Sendable>: Sendable {
    public var glass: Glass
    public var shape: S

    public init(glass: Glass, shape: S) {
        self.glass = glass
        self.shape = shape
    }
}

/// A transition associated with glass visual effects (`SwiftUI.GlassEffectTransition`).
public struct GlassEffectTransition: Sendable, Equatable {
    public enum Style: Sendable, Equatable {
        case blur
        case dissolve
    }

    public var style: Style

    public init(style: Style = .blur) {
        self.style = style
    }
}

// MARK: - DebugReplaceableView

/// A view wrapper allowing debug inspection and view replacement (`SwiftUI.DebugReplaceableView`).
public struct DebugReplaceableView<Content: View>: View {
    public let content: Content
    public let identifier: String

    public init(content: Content, identifier: String) {
        self.content = content
        self.identifier = identifier
    }

    public var body: Content {
        content
    }
}

// MARK: - ForEach Subview & Section Collections

/// A random access collection representing subviews produced in a `ForEach` hierarchy (`SwiftUI.ForEachSubviewCollection`).
public struct ForEachSubviewCollection<Element>: RandomAccessCollection, Sendable where Element: Sendable {
    public typealias Index = Int

    public var elements: [Element]

    public init(elements: [Element]) {
        self.elements = elements
    }

    public var startIndex: Int { elements.startIndex }
    public var endIndex: Int { elements.endIndex }

    public subscript(position: Int) -> Element {
        elements[position]
    }
}

/// A random access collection representing sections produced in a `ForEach` hierarchy (`SwiftUI.ForEachSectionCollection`).
public struct ForEachSectionCollection<SectionElement>: RandomAccessCollection, Sendable where SectionElement: Sendable {
    public typealias Index = Int

    public var sections: [SectionElement]

    public init(sections: [SectionElement]) {
        self.sections = sections
    }

    public var startIndex: Int { sections.startIndex }
    public var endIndex: Int { sections.endIndex }

    public subscript(position: Int) -> SectionElement {
        sections[position]
    }
}

/// Content wrapper grouping element subviews (`SwiftUI.GroupElementsOfContent`).
public struct GroupElementsOfContent<Elements>: Sendable where Elements: Sendable {
    public var elements: Elements

    public init(elements: Elements) {
        self.elements = elements
    }
}

/// Content wrapper grouping section elements (`SwiftUI.GroupSectionsOfContent`).
public struct GroupSectionsOfContent<Sections>: Sendable where Sections: Sendable {
    public var sections: Sections

    public init(sections: Sections) {
        self.sections = sections
    }
}
