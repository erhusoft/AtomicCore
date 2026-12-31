import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private func item(_ identity: UInt32, _ content: DisplayListContent, x: Double = 0) -> DisplayListItem {
    DisplayListItem(
        frame: LayoutPoint(x: x, y: 0), size: LayoutSize(width: 10, height: 10),
        version: DisplayVersion(value: 1), identity: identity, payload: 1, content: content)
}

private func fill(_ red: Double, alpha: Double = 1) -> DisplayListContent {
    .fillRect(colorRed: red, colorGreen: 0, colorBlue: 0, colorAlpha: alpha)
}

private func text(_ string: String) -> DisplayListContent {
    .text(string: string, fontName: "f", fontSize: 10, isBold: false, isItalic: false,
          colorRed: 0, colorGreen: 0, colorBlue: 0, colorAlpha: 1)
}

@Suite(.serialized) @MainActor
 struct AnimationFadeTests {
    private let second = Animation.linear(duration: 1)

    @Test func colorsAreMixedOnTheWay() {
        var animator = DisplayListAnimator()
        _ = animator.items(for: [item(1, fill(0))], animation: nil, at: 0)
        _ = animator.items(for: [item(1, fill(1))], animation: second, at: 0)
        #expect(animator.items(for: [item(1, fill(1))], animation: nil, at: 0.25)[0].content != fill(0.25))
        #expect(animator.items(for: [item(1, fill(1))], animation: nil, at: 1)[0].content == fill(1))
        #expect(!animator.isAnimating)
    }

    /// The colors that SwiftUI 6.5 draws on its way from one to another. The type is written out, as the compiler of
    /// Windows takes too long to find it.
    @Test(arguments: [
        ([1, 0, 0, 1], [0, 0, 1, 1], 0.5, [0.5504, 0.3256, 0.6365, 1]),
        ([1, 0, 0, 1], [0, 0, 1, 1], 0.25, [0.7760, 0.2864, 0.4273, 1]),
        ([0, 0, 0, 1], [1, 1, 1, 1], 0.5, [0.3886, 0.3886, 0.3886, 1]),
        ([1, 0, 0, 1], [0, 0, 0, 0], 0.5, [1, 0, 0, 0.5]),
        ([0.5, 0.25, 0.75, 0.5], [0.2, 0.4, 0.6, 1], 0.5, [0.3290, 0.3624, 0.6502, 0.75]),
        ([0.5, 0.25, 0.75, 0.5], [0.2, 0.4, 0.6, 1], 1.2, [0.1467, 0.4089, 0.5862, 1.1]),
    ] as [([Double], [Double], Double, [Double])]) func colorsAreMixedAsTheEyeSeesThem(from: [Double], to: [Double], progress: Double, expected: [Double]) {
        func fill(_ parts: [Double]) -> DisplayListContent {
            .fillRect(colorRed: parts[0], colorGreen: parts[1], colorBlue: parts[2], colorAlpha: parts[3])
        }
        guard case let .fillRect(r, g, b, a) = fill(from).blended(with: fill(to), progress) else { return #expect(Bool(false)) }
        #expect(zip([r, g, b, a], expected).allSatisfy { abs($0 - $1) < 0.0002 }, "\([r, g, b, a])")
    }

    @Test func gradientsAndPathsAreMixedToo() {
        let (red, blue) = (Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1))
        func gradient(_ first: Color, _ second: Color) -> DisplayListContent {
            .linearGradient(startX: 0, startY: 0, endX: 0, endY: 1, stopCount: 2,
                            stops: [.init(color: first, location: 0), .init(color: second, location: 1)])
        }
        guard case let .linearGradient(_, _, _, _, _, stops) = gradient(red, blue).blended(with: gradient(blue, blue), 0.5)
        else { return #expect(Bool(false)) }
        #expect(abs(stops[0].color.red - 0.5504) < 0.0002 && stops[1].color.blue == 1)

        let elements = Path(LayoutRect(x: 0, y: 0, width: 5, height: 5)).elements
        func path(_ red: Double, _ width: Double) -> DisplayListContent {
            .path(description: "", colorRed: red, colorGreen: 0, colorBlue: 0, colorAlpha: 1, isStroke: true,
                  lineWidth: width, elements: elements)
        }
        guard case let .path(_, r, _, _, _, _, width, _) = path(0, 2).blended(with: path(1, 4), 0.5)
        else { return #expect(Bool(false)) }
        #expect(r > 0 && r < 1 && width == 3)
    }

    @Test func aNewTextCrossFadesWithTheOldOne() {
        var animator = DisplayListAnimator()
        _ = animator.items(for: [item(1, text("a"))], animation: nil, at: 0)
        _ = animator.items(for: [item(1, text("b"))], animation: second, at: 0)
        let middle = animator.items(for: [item(1, text("b"))], animation: nil, at: 0.25)
        #expect(middle.map(\.content) == [
            .beginOpacity(0.75), text("a"), .endEffect, .beginOpacity(0.25), text("b"), .endEffect,
        ])
        #expect(animator.items(for: [item(1, text("b"))], animation: nil, at: 1).map(\.content) == [text("b")])
    }

    @Test func whatArrivesFadesInAndWhatLeavesFadesOutInItsPlace() {
        var animator = DisplayListAnimator()
        let kept = item(1, fill(1))
        let gone = item(2, text("old"))
        let new = item(3, text("new"))
        _ = animator.items(for: [gone, kept], animation: nil, at: 0)
        _ = animator.items(for: [kept, new], animation: second, at: 0)
        let middle = animator.items(for: [kept, new], animation: nil, at: 0.5)
        #expect(middle.map(\.content) == [
            .beginOpacity(0.5), text("old"), .endEffect, fill(1), .beginOpacity(0.5), text("new"), .endEffect,
        ])
        #expect(animator.items(for: [kept, new], animation: nil, at: 1).map(\.content) == [fill(1), text("new")])
        #expect(!animator.isAnimating)
    }

    @Test func aGoneClippedViewKeepsItsClipWhileItFades() {
        var animator = DisplayListAnimator()
        let clip = DisplayListContent.beginClip(cornerRadius: 3, isEllipse: false)
        let list = [item(1, clip), item(2, fill(1)), item(1, .endEffect)]
        _ = animator.items(for: list, animation: nil, at: 0)
        _ = animator.items(for: [], animation: second, at: 0)
        #expect(animator.items(for: [], animation: nil, at: 0.5).map(\.content)
            == [.beginOpacity(0.5), clip, fill(1), .endEffect, .endEffect])
    }

    @Test func nothingFadesOnTheFirstListOrWithoutAnimation() {
        var animator = DisplayListAnimator()
        #expect(animator.items(for: [item(1, fill(1))], animation: second, at: 0).count == 1)
        #expect(!animator.isAnimating)
        #expect(animator.items(for: [item(2, fill(1))], animation: nil, at: 1).count == 1)
        #expect(!animator.isAnimating)
    }
}
