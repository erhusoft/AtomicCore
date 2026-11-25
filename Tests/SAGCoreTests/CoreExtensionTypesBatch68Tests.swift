import XCTest
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import SwiftAttributeGraph
@testable import SAGCore

final class CoreExtensionTypesBatch68Tests: XCTestCase {
    func testResolvedVisualTypes() {
        let img = ResolvedImage(name: "star", size: CGSize(width: 24, height: 24))
        XCTAssertEqual(img.name, "star")
        XCTAssertEqual(img.size, CGSize(width: 24, height: 24))

        let sym = ResolvedSymbol(systemName: "circle.fill")
        XCTAssertEqual(sym.systemName, "circle.fill")

        let txt = ResolvedText(string: "Hello")
        XCTAssertEqual(txt.string, "Hello")
    }

    func testTextRunAndSliceAndAttributes() {
        let run = Run(text: "Hello World", count: 11)
        XCTAssertEqual(run.text, "Hello World")
        XCTAssertEqual(run.count, 11)

        let slice = RunSlice(startIndex: 0, endIndex: 5)
        XCTAssertEqual(slice.startIndex, 0)
        XCTAssertEqual(slice.endIndex, 5)

        XCTAssertNotNil(StrikethroughStyleAttribute.self)
        XCTAssertNotNil(AttributeScopes.SAGSwiftUIAttributes.self)
        let _ = StringInterpolation(literalCapacity: 10, interpolationCount: 1)
        let _ = TextStyle(font: nil)
    }

    func testGeometryAndPaths() {
        let stroked = StrokedPath(path: Path(), lineWidth: 2.0)
        XCTAssertEqual(stroked.lineWidth, 2.0)

        let trimmed = TrimmedPath(path: Path(), from: 0.1, to: 0.9)
        XCTAssertEqual(trimmed.from, 0.1)
        XCTAssertEqual(trimmed.to, 0.9)

        let stop = Stop(color: .black, location: 0.5)
        XCTAssertEqual(stop.location, 0.5)

        let style = Style(name: "default")
        XCTAssertEqual(style.name, "default")
    }

    func testUtilitiesAndTraits() {
        let sw = Stopwatch()
        XCTAssertGreaterThanOrEqual(sw.elapsedTime, 0)

        let tracker = Tracker(name: "RenderTracker")
        XCTAssertEqual(tracker.name, "RenderTracker")

        let source = Source(origin: "core")
        XCTAssertEqual(source.origin, "core")

        let storage = Storage(bytesCount: 64)
        XCTAssertEqual(storage.bytesCount, 64)

        let tree = Tree(root: "root")
        XCTAssertEqual(tree.root, "root")

        let tupleDef = TupleDefinition(arity: 3)
        XCTAssertEqual(tupleDef.arity, 3)

        XCTAssertNil(TagValueTraitKey<String>.defaultValue)
    }

    func testModifierAndStandardTypeExtensions() {
        let mod = SafeAreaPaddingModifier(insets: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        XCTAssertEqual(mod.insets.top, 10)

        // Set extension
        var set: Set<Int> = [1, 2]
        set.sag_toggle(2)
        XCTAssertFalse(set.contains(2))
        set.sag_toggle(2)
        XCTAssertTrue(set.contains(2))

        // Timer
        let t = Timer(interval: 1.0)
        XCTAssertEqual(t.interval, 1.0)

        // Integer conformance & conversion
        let u: UInt = 10
        let u16: UInt16 = 20
        XCTAssertEqual(u.sag_toDouble(), 10.0)
        XCTAssertEqual(u16.sag_toDouble(), 20.0)
    }
}
