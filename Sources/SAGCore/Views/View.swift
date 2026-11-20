/// A piece of user interface (`SwiftUI.View` protocol in Apple's SwiftUICore [O, DISENO-FRONTERA §1.4, §3]).
///
/// Included in C3 per owner decision. The `_makeView` / `_makeViewList` entry points and composite views (`TupleView`,
/// `ModifiedContent`) are deferred to later steps [?].
public protocol View {
    /// The type of view representing the body of this view.
    associatedtype Body: View

    /// The content and behavior of the view.
    var body: Self.Body { get }
}

extension Never: View {
    public typealias Body = Never

    public var body: Never {
        fatalError("Never.body cannot be evaluated")
    }
}

/// A view that displays nothing (`SwiftUI.EmptyView` [O, DISENO-FRONTERA §1.4, FASE2 §1.2, FASE3 §1.1]).
public struct EmptyView: View, Equatable, Sendable {
    public typealias Body = Never

    /// Creates an empty view.
    public init() {}

    public var body: Never {
        fatalError("EmptyView.body cannot be evaluated")
    }
}
