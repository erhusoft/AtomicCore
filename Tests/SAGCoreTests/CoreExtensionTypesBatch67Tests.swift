import XCTest
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import SwiftAttributeGraph
@testable import SAGCore

final class CoreExtensionTypesBatch67Tests: XCTestCase {
    func testTraitKeys() {
        XCTAssertFalse(IsAuxiliaryContentTraitKey.defaultValue)
        XCTAssertFalse(IsEmptyViewTraitKey.defaultValue)
        XCTAssertFalse(IsExpandedTraitKey.defaultValue)
        XCTAssertFalse(IsLeafTraitKey.defaultValue)
        XCTAssertFalse(IsSectionFooterTraitKey.defaultValue)
        XCTAssertFalse(IsSectionHeaderTraitKey.defaultValue)
        XCTAssertFalse(IsSectionedTraitKey.defaultValue)
        XCTAssertEqual(LayoutPriorityTraitKey.defaultValue, 0.0)
        XCTAssertNil(PreviewColorSchemeTraitKey.defaultValue)
    }

    func testPathBoxAndRasterization() {
        let box = PathBox()
        XCTAssertNotNil(box)

        var options = RasterizationOptions()
        XCTAssertFalse(options.contains(.antialiased))
        options.insert(.antialiased)
        XCTAssertTrue(options.contains(.antialiased))
    }

    func testLineAndRendererAndResolved() {
        let line = Line(start: .zero, end: CGPoint(x: 10, y: 10))
        XCTAssertEqual(line.start, .zero)
        XCTAssertEqual(line.end, CGPoint(x: 10, y: 10))

        let renderer = Renderer(scale: 2.0)
        XCTAssertEqual(renderer.scale, 2.0)

        let resolved = Resolved(value: "test")
        XCTAssertEqual(resolved.value, "test")

        let resolvedHDR = ResolvedHDR(isHDR: true)
        XCTAssertTrue(resolvedHDR.isHDR)
    }

    func testLogAndOSLogAndPropertyModifier() {
        let log = Log(category: "UI")
        XCTAssertEqual(log.category, "UI")

        let osLog = OSLog(subsystem: "com.apple.SwiftUI", category: "Core")
        XCTAssertEqual(osLog.category, "Core")

        let prop = Property(key: "opacity", value: 1.0)
        XCTAssertEqual(prop.key, "opacity")

        let mod = Modifier(identifier: "custom")
        XCTAssertEqual(mod.identifier, "custom")
    }

    func testStandardTypeExtensions() {
        // MutableCollection
        var arr = [1, 2, 3]
        arr.sag_swapFirstAndLast()
        XCTAssertEqual(arr, [3, 2, 1])

        // Never
        let _: Never.Type = Never.self

        // ObservableObject
        class SampleObj: ObservableObject {}
        let obj = SampleObj()
        XCTAssertNotNil(obj)

        // OptionSet
        struct TestOption: OptionSet, Sendable {
            let rawValue: Int
            static let first = TestOption(rawValue: 1 << 0)
        }
        let set: TestOption = .first
        XCTAssertTrue(set.contains(.first))

        // Optional
        let opt: String? = "hello"
        XCTAssertTrue(opt.isSome)
        let none: String? = nil
        XCTAssertFalse(none.isSome)

        // RangeReplaceableCollection
        var rrc = [1, 2]
        rrc.sag_appendIfNotContains(3)
        XCTAssertEqual(rrc, [1, 2, 3])
        rrc.sag_appendIfNotContains(3)
        XCTAssertEqual(rrc, [1, 2, 3])
    }
}
