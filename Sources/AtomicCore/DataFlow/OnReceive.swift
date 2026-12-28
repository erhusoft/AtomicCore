#if canImport(Combine)
import AtomicGraph
import Combine

nonisolated extension View {
    /// Runs `action` with each value that `publisher` sends while this view is shown (`SwiftUI.View.onReceive(_:perform:)`).
    public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping (P.Output) -> Void) -> some View
    where P.Failure == Never {
        _OnReceiveView(content: self, publisher: publisher, action: action)
    }
}

/// Keeps a subscription to a publisher in a graph output rule (`SubscriptionView.Subscriber` in SwiftUI) so subscriptions
/// activate in graph output order and dispatch synchronously emitted values through `Update.enqueueAction` after graph
/// evaluation completes, matching SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `restaurant-app`].
struct _OnReceiveView<Content: View, P: Publisher>: _RemoveGlobalActorIsolation, View where P.Failure == Never {
    typealias Body = Never

    let content: Content
    let publisher: P
    let action: (P.Output) -> Void

    var body: Never {
        fatalError("_OnReceiveView.body cannot be evaluated directly")
    }

    nonisolated static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let contentValue = _GraphValue(value: inputs.owner.apply {
            Attribute(ContentRule(view: view.value))
        })
        let outputs = Content._makeView(view: contentValue, inputs: inputs)
        installSubscriber(view: view.value, in: inputs.owner)
        return outputs
    }

    nonisolated static func _makeViewList(
        view: _GraphValue<Self>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }

    private nonisolated static func installSubscriber(view: Attribute<Self>, in owner: Subgraph) {
        let lifetime = SubscriptionLifetime<P>()
        if owner.isValid {
            _ = owner.addObserver { [weak lifetime] in
                lifetime?.cancel()
            }
        }
        owner.apply {
            let subscriber = Attribute(SubscriberRule(view: view, lifetime: lifetime))
            subscriber.setFlags(GraphHost.updateOutputsFlag.rawValue)
        }
    }

    private struct ContentRule: Rule {
        let view: Attribute<_OnReceiveView<Content, P>>
        var value: Content { view.value.content }
    }

    private struct SubscriberRule: StatefulRule {
        typealias Value = Void

        let view: Attribute<_OnReceiveView<Content, P>>
        let lifetime: SubscriptionLifetime<P>

        mutating func updateValue() {
            let current = view.value
            // The newest action runs, even when the subscription was made by an earlier evaluation.
            lifetime.action = current.action
            let isSame = lifetime.publisher.map { compareValues($0, current.publisher) } ?? false
            if lifetime.cancellable == nil || !isSame {
                lifetime.cancellable = nil
                lifetime.publisher = current.publisher
                lifetime.cancellable = current.publisher.sink { [weak lifetime] output in
                    guard let lifetime else { return }
                    if Update.currentDepth > 0 {
                        Update.enqueueAction {
                            lifetime.action?(output)
                        }
                    } else {
                        Update.begin()
                        lifetime.action?(output)
                        Update.end()
                    }
                }
            }
            value = ()
        }
    }
}

private final class SubscriptionLifetime<P: Publisher> where P.Failure == Never {
    var cancellable: AnyCancellable?
    var publisher: P?
    var action: ((P.Output) -> Void)?

    func cancel() {
        cancellable = nil
        action = nil
    }

    deinit {
        cancellable = nil
    }
}
#endif
