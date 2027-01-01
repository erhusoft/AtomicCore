import Foundation
import Testing
@testable import AtomicCore

/// `CGFloat` is a type of its own in the Foundation of both systems, and animates and is written in texts as a `Double`.
@Suite struct CGFloatAcrossSystemsTests {
    @Test func itAnimatesAsANumber() {
        var value = Foundation.CGFloat(3)
        value.scale(by: 2)
        #expect(value == 6)
        #expect(value.magnitudeSquared == 36)
        #expect(Foundation.CGFloat(1.5).animatableData == 1.5)
        #expect(Foundation.CGFloat(1) + .zero == 1)
    }

    @Test func itIsWrittenInATextAsADouble() {
        let value = Foundation.CGFloat(2.5)
        #expect(value._specifier == "%lf")
        #expect(value._arg == 2.5)
    }
}
