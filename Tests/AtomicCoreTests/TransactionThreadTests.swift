import Foundation
import Testing
@testable import AtomicCore

private final class Seen: @unchecked Sendable {
    var animation: Animation?
}

@Suite @MainActor
 struct TransactionThreadTests {
    @Test func theAnimationOfOneThreadIsNotSeenFromAnother() {
        let seen = Seen()
        withAnimation(.linear(duration: 7)) {
            let done = DispatchSemaphore(value: 0)
            Thread {
                seen.animation = _currentTransaction.animation
                done.signal()
            }.start()
            done.wait()
            #expect(_currentTransaction.animation == .linear(duration: 7))
        }
        #expect(seen.animation == nil)
        #expect(_currentTransaction.animation == nil)
    }
}
