#if canImport(Combine)
import Combine

nonisolated extension View {
    /// Runs `action` with each value that `publisher` sends while this view is shown (`SwiftUI.View.onReceive(_:perform:)`).
    public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping (P.Output) -> Void) -> some View
    where P.Failure == Never {
        _OnReceiveView(content: self, publisher: publisher, action: action)
    }
}

/// Keeps one subscription to a publisher for as long as its view is shown.
struct _OnReceiveView<Content: View, P: Publisher>: _RemoveGlobalActorIsolation, View where P.Failure == Never {
    let content: Content
    let publisher: P
    let action: (P.Output) -> Void

    /// Lives as long as the view, so that redrawing it does not subscribe again.
    final class Subscription {
        var cancellable: AnyCancellable?
        var action: ((P.Output) -> Void)?
    }

    @State private var subscription = Subscription()

    var body: some View {
        let subscription = subscription
        // The newest action runs, even when the subscription was made by an earlier body.
        subscription.action = action
        if subscription.cancellable == nil {
            subscription.cancellable = publisher.sink { [weak subscription] value in
                subscription?.action?(value)
            }
        }
        return content.onDisappear {
            subscription.cancellable = nil
        }
    }
}
#endif
