/// A view created from a tuple of view values (`SwiftUI.TupleView` in Apple's SwiftUICore).
@frozen public struct TupleView<T>: View {
    public var value: T

    @inlinable public init(_ value: T) {
        self.value = value
    }

    public typealias Body = Never

    public var body: Never {
        fatalError("TupleView.body cannot be evaluated directly")
    }
}
