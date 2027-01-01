import AtomicCombine
import Dispatch
import Testing

/// `merge(with:)` and `receive(on:)` as Combine has them. `merge(with:)` passes on the values of every publisher as they come, finishes when all have finished, and fails with
/// the first failure, as Combine does.
@Suite struct MergeAcrossSystemsTests {
    private struct Failed: Error, Equatable {}

    @Test func itPassesOnTheValuesAndFinishesWithTheLast() {
        let a = PassthroughSubject<Int, Never>(), b = PassthroughSubject<Int, Never>()
        var values: [Int] = [], finished = false
        let watch = a.merge(with: b).sink(receiveCompletion: { _ in finished = true }) { values.append($0) }
        a.send(1); b.send(2); a.send(3)
        a.send(completion: .finished)
        #expect(!finished)
        b.send(4)
        b.send(completion: .finished)
        #expect(finished)
        #expect(values == [1, 2, 3, 4])
        watch.cancel()
    }

    @Test func itFailsWithTheFirstFailureAndSendsNoMore() {
        let a = PassthroughSubject<Int, Failed>(), b = PassthroughSubject<Int, Failed>(), c = PassthroughSubject<Int, Failed>()
        var values: [Int] = [], failures = 0
        let watch = a.merge(with: b, c).sink(receiveCompletion: { if case .failure = $0 { failures += 1 } }) { values.append($0) }
        c.send(1)
        b.send(completion: .failure(Failed()))
        a.send(2)
        #expect(values == [1])
        #expect(failures == 1)
        watch.cancel()
    }

    @Test func itSendsOnTheQueueLaterAndInOrder() {
        let queue = DispatchQueue(label: "receive-on")
        let subject = PassthroughSubject<Int, Never>()
        var values: [Int] = [], finished = false
        let watch = subject.receive(on: queue).sink(receiveCompletion: { _ in finished = true }) { values.append($0) }
        subject.send(1); subject.send(2)
        subject.send(completion: .finished)
        queue.sync {}
        #expect(values == [1, 2])
        #expect(finished)
        watch.cancel()
    }
}
