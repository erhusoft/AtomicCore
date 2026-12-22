import AtomicGraph
import Foundation

/// A structure that computes views on demand from an underlying collection of identified data (`SwiftUI.ForEach` [O, DISENO-FRONTERA §1.4, FASE4 §1-4]).
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    public var data: Data
    public var idGenerator: KeyPath<Data.Element, ID>?
    public var content: (Data.Element) -> Content
    @_spi(Host) public var _moveRows: ((IndexSet, Int) -> Void)?
    @_spi(Host) public var _deleteRows: ((IndexSet) -> Void)?
    /// The types of what can be dropped between the rows, and what takes it.
    @_spi(Host) public var _insertRows: (types: [String], perform: (Int, _DragPayload) -> Bool)?

    /// Makes the content of each element with a builder that is not the one of the views.
    @_spi(Host) public init(_data data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.idGenerator = id
        self.content = content
    }
}

extension ForEach: View where Content: View {
    public typealias Body = Never

    /// Creates an instance that uniquely identifies views across updates based on the identity of the underlying data.
    public init(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.data = data
        self.idGenerator = id
        self.content = content
    }

    public var body: Never {
        fatalError("ForEach.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<ForEach<Data, ID, Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        return makeRows(source: { source.value }, arrangement: inputs.arrangement, inputs: inputs)
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<ForEach<Data, ID, Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

extension ForEach where ID == Data.Element.ID, Data.Element: Identifiable, Content: View {
    /// Creates an instance that uniquely identifies views across updates based on the identity of the underlying data.
    public init(
        _ data: Data,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.data = data
        self.idGenerator = \Data.Element.id
        self.content = content
    }
}

extension ForEach where Data == Range<Int>, ID == Int, Content: View {
    /// Creates an instance that computes views on demand over a given constant range.
    public init(
        _ data: Range<Int>,
        @ViewBuilder content: @escaping (Int) -> Content
    ) {
        self.data = data
        self.idGenerator = \Int.self
        self.content = content
    }
}
