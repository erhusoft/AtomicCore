import AtomicGraph
import Foundation

/// A structure that computes views on demand from an underlying collection of identified data (`SwiftUI.ForEach` [O, DISENO-FRONTERA §1.4, FASE4 §1-4]).
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content: View>: View {
    public typealias Body = Never

    public var data: Data
    public var idGenerator: KeyPath<Data.Element, ID>?
    public var content: (Data.Element) -> Content
    @_spi(Host) public var _moveRows: ((IndexSet, Int) -> Void)?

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

extension ForEach where ID == Data.Element.ID, Data.Element: Identifiable {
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

extension ForEach where Data == Range<Int>, ID == Int {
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
