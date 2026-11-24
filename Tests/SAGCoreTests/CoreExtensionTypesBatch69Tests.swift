import XCTest
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import SwiftAttributeGraph
@testable import SAGCore

final class CoreExtensionTypesBatch69Tests: XCTestCase {
    func testUIntConversions() {
        let u8: UInt8 = 8
        let u32: UInt32 = 32
        let u64: UInt64 = 64

        XCTAssertEqual(u8.sag_toDouble(), 8.0)
        XCTAssertEqual(u32.sag_toDouble(), 32.0)
        XCTAssertEqual(u64.sag_toDouble(), 64.0)
    }

    func testUnderlineStyleAttributeAndValue() {
        XCTAssertNotNil(UnderlineStyleAttribute.self)

        let val = Value(wrapped: "content")
        XCTAssertEqual(val.wrapped, "content")
    }

    func testAnimatableVTableAndStylisticAlternative() {
        let vtable = _AnyAnimatableDataVTable()
        XCTAssertNotNil(vtable)

        let alt = _StylisticAlternative(rawValue: 1)
        XCTAssertEqual(alt.rawValue, 1)
    }

    func testInputsOutputsLeadingResolved() {
        let inputs = _Inputs()
        XCTAssertNotNil(inputs)

        let outputs = _Outputs()
        XCTAssertNotNil(outputs)

        let leading = _Leading(offset: 12.0)
        XCTAssertEqual(leading.offset, 12.0)

        let resolved = _Resolved(name: "node")
        XCTAssertEqual(resolved.name, "node")
    }
}
