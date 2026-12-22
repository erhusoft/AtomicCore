import AtomicGraph
import AtomicRender
import Testing
@_spi(Host) @testable import AtomicCore
#if os(macOS)
import CoreGraphics
#endif

/// What the clips hide is not converted, and what can be seen is drawn as if it was.
@Suite @MainActor struct VisibleDrawingTests {
    private func item(_ content: DisplayListContent, _ x: Double, _ y: Double, _ width: Double, _ height: Double) -> DisplayListItem {
        DisplayListItem(frame: LayoutPoint(x: x, y: y), size: LayoutSize(width: width, height: height),
                        version: DisplayVersion(value: 1), identity: 1, payload: 1, content: content)
    }

    private func color(_ red: Double, _ green: Double) -> DisplayListContent {
        .fillRect(colorRed: red, colorGreen: green, colorBlue: 0.5, colorAlpha: 1)
    }

    /// `items` seen through an area of 60 by 60 at (20, 20). As a path, the clip says nothing of what it lets through.
    private func clipped(_ items: [DisplayListItem], asPath: Bool) -> DisplayList {
        let elements: [Path.Element]? = asPath ? Path(LayoutRect(x: 0, y: 0, width: 60, height: 60)).elements : nil
        return DisplayList(items: [item(.beginClip(cornerRadius: 0, isEllipse: false, elements: elements), 20, 20, 60, 60)]
            + items + [item(.endEffect, 20, 20, 60, 60)])
    }

    private var rows: [DisplayListItem] {
        (-20..<40).flatMap { row -> [DisplayListItem] in
            let y = Double(row) * 13
            return [item(.beginClip(cornerRadius: 4, isEllipse: false), 10, y, 80, 11),
                    item(color(Double(abs(row) % 5) / 5, 0.8), 10, y, 80, 11),
                    item(.beginOpacity(0.5), 10, y, 80, 11), item(color(1, 0), 30, y, 9, 9), item(.endEffect, 10, y, 80, 11),
                    item(.endEffect, 10, y, 80, 11)]
        }
    }

    /// Views outside the area that are seen in it all the same.
    private var arriving: [DisplayListItem] {
        var stroke = item(.strokeRect(colorRed: 0, colorGreen: 0, colorBlue: 1, colorAlpha: 1, lineWidth: 200), 200, 30, 20, 20)
        stroke.strokeStyle = nil
        var moved = _ViewTransform()
        moved.tx = -300
        return [item(.beginShadow(radius: 3, x: -200, y: 0, red: 0, green: 0, blue: 0, alpha: 1), 230, 40, 10, 10),
                item(color(0, 1), 230, 40, 10, 10), item(.endEffect, 230, 40, 10, 10),
                item(.beginTransform(moved), 340, 60, 10, 10), item(color(1, 1), 340, 60, 10, 10),
                item(.endEffect, 340, 60, 10, 10), stroke]
    }

    @Test func whatTheClipHidesIsLeftOut() throws {
        let all = try clipped(rows, asPath: true).renderDisplayList().commands.count
        let seen = try clipped(rows, asPath: false).renderDisplayList().commands.count
        #expect(all > 400)
        #expect(seen < 100, "\(seen)")
    }

    @Test func aHiddenGroupIsStillBalanced() throws {
        #expect(throws: DisplayListConversionError.unbalancedEffects) {
            var items = clipped([item(.beginClip(cornerRadius: 0, isEllipse: false), 500, 0, 5, 5)], asPath: false).items
            items.removeLast()
            try DisplayList(items: items).renderDisplayList()
        }
    }

    @Test func aChangedCopyLeavesTheOtherAsItWas() {
        let first = item(color(1, 0), 0, 0, 10, 10)
        var second = first
        second.content = color(0, 1)
        second.allowsHitTesting = false
        #expect(first.content == color(1, 0) && first.allowsHitTesting)
        #expect(second.content == color(0, 1) && !second.allowsHitTesting)
        #expect(!first.hasSameContent(as: second) && first.hasSameContent(as: first.placed(in: LayoutRect(x: 5, y: 5, width: 1, height: 1))))
    }

    #if os(macOS)
    @Test func whatIsSeenIsTheSame() throws {
        func pixels(_ list: DisplayList) throws -> [UInt8] {
            let image = try NativeMacRenderer().image(list.renderDisplayList(), width: 100, height: 100)
            var bytes = [UInt8](repeating: 0, count: 100 * 100 * 4)
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try #require(CGContext(data: &bytes, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400,
                                                 space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 100, height: 100))
            return bytes
        }
        for (name, items) in [("rows", rows), ("arriving", arriving), ("both", rows + arriving)] {
            let seen = try pixels(clipped(items, asPath: false))
            #expect(seen.contains { $0 != 0 }, "\(name)")
            #expect(try seen == pixels(clipped(items, asPath: true)), "\(name)")
        }
    }
    #endif
}
