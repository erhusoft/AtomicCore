import AtomicGraph
import Foundation

// MARK: - Taking content apart

/// One part of a view's content: a subview, or a section with its own subviews.
enum SubviewEntry {
    case subview(Subview)
    case section(SectionConfiguration)
}

extension SubviewEntry {
    /// Applies a modifier to the views of the entry, or only to the first. False when it has none.
    mutating func apply(once: Bool, _ modify: (any View) -> AnyView) -> Bool {
        var isApplied = false
        func modified(_ views: SubviewsCollection) -> SubviewsCollection {
            SubviewsCollection(views.map { view in
                if once && isApplied { return view }
                isApplied = true
                return Subview(id: view.id, view: modify(view.view), containerValues: view.containerValues)
            })
        }
        switch self {
        case .subview(let view):
            self = .subview(Subview(id: view.id, view: modify(view.view), containerValues: view.containerValues))
        case .section(let section):
            self = .section(SectionConfiguration(id: section.id, containerValues: section.containerValues,
                                                 header: modified(section.header), content: modified(section.content),
                                                 footer: modified(section.footer)))
            return isApplied
        }
        return true
    }
}

/// A view whose content splits into several subviews, such as a tuple or a `ForEach`.
protocol _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry]
}

/// A view that is a section, with a header, content and footer of its own. `Section` in AtomicUI is one.
public protocol _SectionProducing {
    var _sectionHeader: any View { get }
    var _sectionContent: any View { get }
    var _sectionFooter: any View { get }
}

/// The parts of `view`: views that split into several, such as tuples, `ForEach`, `Group`, optional and conditional
/// views, are opened, and so are the views of the app whose body is one of them; a section stays one entry; any other
/// view is one subview.
func subviewEntries(of view: any View, path: [AnyHashable] = [], values: ContainerValues = ContainerValues())
    -> [SubviewEntry] {
    if let producing = view as? any _SubviewsProducing {
        return producing._subviewEntries(path: path, values: values)
    }
    if let section = view as? any _SectionProducing {
        let id = Subview.ID(path: path)
        return [.section(SectionConfiguration(
            id: id,
            containerValues: values,
            header: SubviewsCollection(subviews(of: section._sectionHeader, path: path + ["header"])),
            content: SubviewsCollection(subviews(of: section._sectionContent, path: path + ["content"])),
            footer: SubviewsCollection(subviews(of: section._sectionFooter, path: path + ["footer"])))
        )]
    }
    if let body = _openedBody(of: view, at: path) {
        return subviewEntries(of: body, path: path + ["body"], values: values)
    }
    return [.subview(Subview(id: Subview.ID(path: path), view: AnyView(view), containerValues: values))]
}

/// The subviews of `view`; a section gives the subviews of its content.
func subviews(of view: any View, path: [AnyHashable] = [], values: ContainerValues = ContainerValues()) -> [Subview] {
    subviewEntries(of: view, path: path, values: values).flatMap { entry -> [Subview] in
        switch entry {
        case .subview(let subview): [subview]
        case .section(let section): Array(section.content)
        }
    }
}

/// The sections of `view`; subviews outside any section are gathered into sections of their own, one for each run.
func sections(of view: any View) -> [SectionConfiguration] {
    var result: [SectionConfiguration] = []
    var loose: [Subview] = []
    func closeLoose() {
        guard let first = loose.first else { return }
        result.append(SectionConfiguration(id: first.id, containerValues: ContainerValues(),
                                           header: SubviewsCollection([]), content: SubviewsCollection(loose),
                                           footer: SubviewsCollection([]), isLoose: true))
        loose = []
    }
    for entry in subviewEntries(of: view) {
        switch entry {
        case .subview(let subview): loose.append(subview)
        case .section(let section):
            closeLoose()
            result.append(section)
        }
    }
    closeLoose()
    return result
}

extension TupleView: _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        guard let tuple = Mirror(reflecting: self).children.first?.value else { return [] }
        return Mirror(reflecting: tuple).children.enumerated().flatMap { index, child -> [SubviewEntry] in
            guard let view = child.value as? any View else { return [] }
            return subviewEntries(of: view, path: path + [index], values: values)
        }
    }
}

extension ForEach: _SubviewsProducing where Content: View {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        data.enumerated().flatMap { offset, element -> [SubviewEntry] in
            let id: AnyHashable = idGenerator.map { AnyHashable(element[keyPath: $0]) } ?? AnyHashable(offset)
            // The identifiers are the tags of the views that have none.
            var tagged = values
            tagged.setTag(id)
            var entries = subviewEntries(of: content(element), path: path + [id], values: tagged)
            guard !(Content.self is any _HasExplicitTag.Type) else { return entries }
            for index in entries.indices {
                _ = entries[index].apply(once: false) { view in
                    func tagging<V: View>(_ view: V) -> AnyView { AnyView(view.modifier(_ImplicitTagModifier(tag: id))) }
                    return tagging(view)
                }
            }
            return entries
        }
    }
}

extension Group: _SubviewsProducing where Content: View {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        subviewEntries(of: content, path: path, values: values)
    }
}

extension Optional: _SubviewsProducing where Wrapped: View {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        map { subviewEntries(of: $0, path: path, values: values) } ?? []
    }
}

extension _ConditionalContent: _SubviewsProducing where TrueContent: View, FalseContent: View {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        switch storage {
        case .trueContent(let view): subviewEntries(of: view, path: path + [true], values: values)
        case .falseContent(let view): subviewEntries(of: view, path: path + [false], values: values)
        }
    }
}

extension EmptyView: _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] { [] }
}

extension AnyView: _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        guard let view = storage.content as? any View else { return [] }
        return subviewEntries(of: view, path: path, values: values)
    }
}

// MARK: - Subviews

/// One subview of some content, which can be drawn on its own (`SwiftUI.Subview`).
public struct Subview: _RemoveGlobalActorIsolation, View, Identifiable {
    /// The identity of a subview: where it is in the content, and the `ForEach` identifiers on the way.
    public struct ID: Hashable, @unchecked Sendable {
        let path: [AnyHashable]
    }

    public let id: ID
    /// The values the content set for its containers with `containerValue(_:_:)`.
    public let containerValues: ContainerValues
    let view: AnyView

    init(id: ID, view: AnyView, containerValues: ContainerValues) {
        self.id = id
        self.view = view
        self.containerValues = containerValues
    }

    public var body: some View {
        view
    }
}

extension Subview: _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        [.subview(self)]
    }
}

/// The subviews of some content, in order (`SwiftUI.SubviewsCollection`). It is a view that draws them all.
public struct SubviewsCollection: _RemoveGlobalActorIsolation, RandomAccessCollection, View {
    public typealias Element = Subview
    public typealias Index = Int
    public typealias SubSequence = SubviewsCollectionSlice

    let storage: [Subview]

    init(_ subviews: [Subview]) {
        storage = subviews
    }

    public var startIndex: Int { storage.startIndex }
    public var endIndex: Int { storage.endIndex }
    public subscript(position: Int) -> Subview { storage[position] }
    public subscript(bounds: Range<Int>) -> SubviewsCollectionSlice {
        SubviewsCollectionSlice(storage[bounds])
    }

    public var body: some View {
        ForEach(storage) { $0 }
    }
}

extension SubviewsCollection: _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        storage.map { .subview($0) }
    }
}

/// Some of the subviews of some content (`SwiftUI.SubviewsCollectionSlice`). It is a view that draws them.
public struct SubviewsCollectionSlice: _RemoveGlobalActorIsolation, RandomAccessCollection, View {
    public typealias Element = Subview
    public typealias Index = Int
    public typealias SubSequence = SubviewsCollectionSlice

    let storage: ArraySlice<Subview>

    init(_ subviews: ArraySlice<Subview>) {
        storage = subviews
    }

    public var startIndex: Int { storage.startIndex }
    public var endIndex: Int { storage.endIndex }
    public subscript(position: Int) -> Subview { storage[position] }
    public subscript(bounds: Range<Int>) -> SubviewsCollectionSlice {
        SubviewsCollectionSlice(storage[bounds])
    }

    public var body: some View {
        ForEach(Array(storage)) { $0 }
    }
}

extension SubviewsCollectionSlice: _SubviewsProducing {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        storage.map { .subview($0) }
    }
}

// MARK: - Sections

/// One section of some content: its header, content and footer subviews (`SwiftUI.SectionConfiguration`).
public struct SectionConfiguration: Identifiable {
    public let id: Subview.ID
    /// The values the section set for its containers.
    public let containerValues: ContainerValues
    public let header: SubviewsCollection
    public let content: SubviewsCollection
    public let footer: SubviewsCollection
    /// Whether it only gathers views that are in no section.
    var isLoose = false
}

/// The sections of some content, in order (`SwiftUI.SectionCollection`).
public struct SectionCollection: RandomAccessCollection {
    public typealias Element = SectionConfiguration
    public typealias Index = Int

    let storage: [SectionConfiguration]

    public var startIndex: Int { storage.startIndex }
    public var endIndex: Int { storage.endIndex }
    public subscript(position: Int) -> SectionConfiguration { storage[position] }
}

// MARK: - Groups and ForEach over subviews

/// The view that `Group(subviews:transform:)` builds (`SwiftUI.GroupElementsOfContent`).
public struct GroupElementsOfContent<Subviews: View, Content: View>: _RemoveGlobalActorIsolation, View {
    let subviews: Subviews
    let transform: (SubviewsCollection) -> Content

    public var body: some View {
        transform(SubviewsCollection(AtomicCore.subviews(of: subviews)))
    }
}

/// The view that `Group(sections:transform:)` builds (`SwiftUI.GroupSectionsOfContent`).
public struct GroupSectionsOfContent<Sections: View, Content: View>: _RemoveGlobalActorIsolation, View {
    let sections: Sections
    let transform: (SectionCollection) -> Content

    public var body: some View {
        transform(SectionCollection(storage: AtomicCore.sections(of: sections)))
    }
}

extension Group where Content: View {
    /// Hands `transform` the subviews of `view`, to arrange as it likes (`SwiftUI.Group.init(subviews:transform:)`).
    public init<Base: View, Result: View>(
        subviews view: Base,
        @ViewBuilder transform: @escaping (SubviewsCollection) -> Result
    ) where Content == GroupElementsOfContent<Base, Result> {
        self.init { GroupElementsOfContent(subviews: view, transform: transform) }
    }

    /// Hands `transform` the sections of `view` (`SwiftUI.Group.init(sections:transform:)`).
    public init<Base: View, Result: View>(
        sections view: Base,
        @ViewBuilder transform: @escaping (SectionCollection) -> Result
    ) where Content == GroupSectionsOfContent<Base, Result> {
        self.init { GroupSectionsOfContent(sections: view, transform: transform) }
    }
}

/// The subviews `ForEach(subviews:content:)` goes through (`SwiftUI.ForEachSubviewCollection`).
public struct ForEachSubviewCollection<Content: View>: RandomAccessCollection {
    public typealias Element = Subview
    public typealias Index = Int

    let storage: [Subview]

    public var startIndex: Int { storage.startIndex }
    public var endIndex: Int { storage.endIndex }
    public subscript(position: Int) -> Subview { storage[position] }
}

/// The sections `ForEach(sections:content:)` goes through (`SwiftUI.ForEachSectionCollection`).
public struct ForEachSectionCollection<Content: View>: RandomAccessCollection {
    public typealias Element = SectionConfiguration
    public typealias Index = Int

    let storage: [SectionConfiguration]

    public var startIndex: Int { storage.startIndex }
    public var endIndex: Int { storage.endIndex }
    public subscript(position: Int) -> SectionConfiguration { storage[position] }
}

extension ForEach where Content: View {
    /// A view for each subview of `view` (`SwiftUI.ForEach.init(subviews:content:)`).
    public init<Base: View>(
        subviews view: Base,
        @ViewBuilder content: @escaping (Subview) -> Content
    ) where Data == ForEachSubviewCollection<Content>, ID == Subview.ID {
        self.init(ForEachSubviewCollection(storage: AtomicCore.subviews(of: view)), id: \.id, content: content)
    }

    /// A view for each section of `view` (`SwiftUI.ForEach.init(sections:content:)`).
    public init<Base: View>(
        sections view: Base,
        @ViewBuilder content: @escaping (SectionConfiguration) -> Content
    ) where Data == ForEachSectionCollection<Content>, ID == Subview.ID {
        self.init(ForEachSectionCollection(storage: AtomicCore.sections(of: view)), id: \.id, content: content)
    }
}

// MARK: - Container values

/// Sets a value that containers read from the subviews of their content (`SwiftUI.View.containerValue(_:_:)`).
public struct _ContainerValueModifier<Value>: _RemoveGlobalActorIsolation, ViewModifier {
    let keyPath: WritableKeyPath<ContainerValues, Value>
    let value: Value

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let node = child.redrawing { child.items(in: $0) }
            node.containerValues = child.containerValues ?? ContainerValues()
            source.value.write(into: &node.containerValues!)
            return node
        }
        return outputs
    }
}

/// A modified view whose modifier writes a container value.
protocol _ContainerValueWriting {
    func write(into values: inout ContainerValues)
}

extension _ContainerValueModifier: _ContainerValueWriting {
    func write(into values: inout ContainerValues) {
        values[keyPath: keyPath] = value
    }
}

/// A modifier that gives a view its tag.
private protocol _TagWriting {
    func writeTag(into values: inout ContainerValues)
}

extension _TagTraitWritingModifier: _TagWriting {
    fileprivate func writeTag(into values: inout ContainerValues) {
        values.setTag(tag, includeOptional: includeOptional)
    }
}

private extension ContainerValues {
    mutating func setTag(_ tag: AnyHashable) {
        func open<V: Hashable>(_ value: V) { setTag(value, includeOptional: false) }
        guard let value = tag.base as? any Hashable else { return }
        open(value)
    }
}

extension ModifiedContent: _SubviewsProducing where Content: View, Modifier: ViewModifier {
    func _subviewEntries(path: [AnyHashable], values: ContainerValues) -> [SubviewEntry] {
        var values = values
        (modifier as? any _TagWriting)?.writeTag(into: &values)
        // A modifier on content that splits applies to each of its subviews; any other modified view is one subview.
        guard let writing = modifier as? any _ContainerValueWriting else {
            if let content = _splitContent {
                var entries = subviewEntries(of: content, path: path, values: values)
                for index in entries.indices {
                    let isDone = entries[index].apply(once: _appliesOnce) { AnyView(_modify($0)) }
                    if isDone && _appliesOnce { break }
                }
                return entries
            }
            return [.subview(Subview(id: Subview.ID(path: path), view: AnyView(self), containerValues: values))]
        }
        var written = values
        writing.write(into: &written)
        return subviewEntries(of: content, path: path, values: written)
    }
}

nonisolated extension View {
    /// Sets the container value at `keyPath` for the subviews of this view (`SwiftUI.View.containerValue(_:_:)`).
    nonisolated public func containerValue<V>(_ keyPath: WritableKeyPath<ContainerValues, V>, _ value: V)
        -> ModifiedContent<Self, _ContainerValueModifier<V>> {
        modifier(_ContainerValueModifier(keyPath: keyPath, value: value))
    }
}
