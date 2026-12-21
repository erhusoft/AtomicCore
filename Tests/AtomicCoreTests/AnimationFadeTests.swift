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
        #expect(animator.items(for: [item(1, fill(1))], animation: nil, at: 0.25)[0].content == fill(0.25))
        #expect(animator.items(for: [item(1, fill(1))], animation: nil, at: 1)[0].content == fill(1))
        #expect(!animator.isAnimating)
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
