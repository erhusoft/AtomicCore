import AtomicRender
import Testing
@_spi(Host) @testable import AtomicCore

/// The effects around several views apply to each by itself, but for groups, which are drawn apart only when it shows.
@Suite struct EffectsOnEachViewTests {
    private func item(_ content: DisplayListContent, x: Double = 0) -> DisplayListItem {
        DisplayListItem(frame: LayoutPoint(x: x, y: 0), size: LayoutSize(width: 10, height: 10), version: DisplayVersion(value: 1),
                        identity: 1, payload: 0, content: content)
    }

    private let square = DisplayListContent.fillRect(colorRed: 1, colorGreen: 0, colorBlue: 0, colorAlpha: 1)
    private let shadow = DisplayListContent.beginShadow(radius: 1, x: 2, y: 2, red: 0, green: 0, blue: 0, alpha: 1)

    private func names(_ items: [DisplayListItem]) throws -> [String] {
        try DisplayList(items: items).renderDisplayList().commands.map { command in
            switch command {
            case .save: "save"
            case .restore: "restore"
            case let .opacity(opacity): "opacity \(opacity)"
            case let .blend(mode): "blend \(mode)"
            case let .beginLayer(opacity, shadow, _): shadow == nil ? "layer \(opacity)" : "shadow"
            case .endLayer: "end"
            case .fill: "fill"
            case .beginColorMatrix: "color"
            case .endColorMatrix: "end color"
            case .beginBlur: "blur"
            case .endBlur: "end blur"
            case .clipToMask: "clip to mask"
            case .beginMask: "mask"
            case .endMask: "end mask"
            case .transform: "transform"
            default: "other"
            }
        }
    }

    private func names(_ contents: DisplayListContent...) throws -> [String] { try names(contents.map { item($0) }) }

    @Test func fullOpacityTakesNothing() throws {
        #expect(try names(.beginOpacity(1), square, .endEffect) == ["fill"])
    }

    @Test func opacityAppliesToEachView() throws {
        #expect(try names(.beginOpacity(0.5), square, square, .endEffect) == ["save", "opacity 0.5", "fill", "fill", "restore"])
        #expect(try names(.beginOpacity(0.5), .beginOpacity(0.5), square, .endEffect, square, .endEffect)
            == ["save", "opacity 0.5", "save", "opacity 0.25", "fill", "restore", "fill", "restore"])
    }

    @Test func aShaderIsOverEachViewWithTheSamePositions() throws {
        let shader = RenderShader(library: .main, name: "anything")
        var effect = item(.beginFilter(.color(shader), isPlaced: false), x: 5)
        effect.size = LayoutSize(width: 50, height: 10)
        let commands = try DisplayList(items: [effect, item(square, x: 10), item(square, x: 30), item(.endEffect)]).renderDisplayList().commands
        let filters = commands.compactMap { command -> (RenderShader, RenderRect)? in
            if case let .beginFilter(.color(shader), bounds) = command { (shader, bounds) } else { nil }
        }
        #expect(filters.map(\.1) == [10, 30].map { RenderRect(x: $0, y: 0, width: 10, height: 10) })
        #expect(filters.allSatisfy { $0.0.place == RenderTransform(tx: 5, ty: 0) && $0.0.box == RenderRect(x: 0, y: 0, width: 50, height: 10) })
        #expect(commands.count { $0 == .endFilter } == 2)
    }

    @Test func whatIsHiddenIsNotDrawn() throws {
        #expect(try names(.beginOpacity(0), square, shadow, square, .endEffect, .endEffect, square) == ["fill"])
    }

    @Test func aGroupIsFadedAsAWhole() throws {
        #expect(try names(.beginOpacity(0.5), .beginGroup, square, square, .endEffect, .endEffect)
            == ["save", "opacity 0.5", "layer 0.5", "fill", "fill", "end", "restore"])
        // Nothing would change.
        #expect(try names(.beginGroup, .beginOpacity(0.5), square, .endEffect, .endEffect)
            == ["save", "save", "opacity 0.5", "fill", "restore", "restore"])
    }

    @Test func aGroupKeepsWhatIsBlendedInsideFromWhatIsBehind() throws {
        #expect(try names(.beginGroup, square, .beginBlend(.multiply), square, .endEffect, .endEffect)
            == ["layer 1.0", "fill", "save", "blend multiply", "fill", "restore", "end"])
        #expect(try names(.beginGroup, .beginGroup, .beginBlend(.multiply), square, .endEffect, .endEffect, .endEffect)
            == ["save", "layer 1.0", "save", "blend multiply", "fill", "restore", "end", "restore"])
        // One that ended before is not part of it.
        #expect(try names(.beginGroup, square, .endEffect, .beginBlend(.multiply), square, .endEffect)
            == ["save", "fill", "restore", "save", "blend multiply", "fill", "restore"])
    }

    @Test func theInnerBlendWins() throws {
        #expect(try names(.beginBlend(.multiply), square, .beginBlend(.screen), square, .endEffect, square, .endEffect)
            == ["save", "blend multiply", "fill", "save", "blend screen", "fill", "restore", "fill", "restore"])
    }

    @Test func aMaskKeepsTheBlendOfWhatItLetsThrough() throws {
        let mask = DisplayListContent.beginMask(RenderDisplayList(commands: []))
        #expect(try names(mask, square, .endEffect) == ["mask", "fill", "end mask"])
        #expect(try names(mask, .beginBlend(.multiply), square, .endEffect, .endEffect)
            == ["save", "clip to mask", "save", "blend multiply", "fill", "restore", "restore"])
        #expect(try names(.beginOpacity(0.5), mask, square, square, .endEffect, .endEffect)
            == ["save", "opacity 0.5", "save", "opacity 1.0", "mask", "opacity 0.5", "fill", "fill", "end mask", "restore", "restore"])
    }

    @Test func viewsOnTopOfEachOtherHaveTheirOwnShadow() throws {
        #expect(try names([item(shadow), item(square), item(square, x: 5), item(.endEffect)])
            == ["shadow", "fill", "end", "shadow", "fill", "end"])
        // Those apart are drawn with a single one.
        #expect(try names([item(shadow), item(square), item(square, x: 50), item(square, x: 90), item(.endEffect)])
            == ["shadow", "fill", "fill", "fill", "end"])
    }

    @Test func aShadowDoesNotShowThroughWhatCastsIt() throws {
        #expect(try names(.beginOpacity(0.5), shadow, square, .endEffect, .endEffect)
            == ["save", "opacity 0.5", "layer 0.5", "shadow", "fill", "end", "end", "restore"])
        #expect(try names(shadow, .beginOpacity(0.5), square, .endEffect, .endEffect)
            == ["layer 0.5", "shadow", "fill", "end", "end"])
    }

    @Test func whatIsTurnedHasOneShadow() throws {
        var transform = _ViewTransform()
        transform.angle = 1
        #expect(try names([item(shadow), item(.beginTransform(transform)), item(square), item(square, x: 2), item(.endEffect), item(.endEffect)])
            == ["shadow", "save", "transform", "fill", "fill", "restore", "end"])
        // One that is only larger does not.
        #expect(try names([item(shadow), item(.beginScale(2)), item(square), item(square, x: 2), item(.endEffect), item(.endEffect)])
            == ["shadow", "save", "transform", "fill", "restore", "end", "shadow", "save", "transform", "fill", "restore", "end"])
    }

    @Test func whatIsBlendedOrHasAShadowInsideOfAnotherGoesTogether() throws {
        #expect(try names(shadow, .beginBlend(.multiply), square, square, .endEffect, .endEffect)
            == ["shadow", "save", "blend multiply", "fill", "fill", "restore", "end"])
        #expect(try names(shadow, shadow, square, square, .endEffect, .endEffect)
            == ["shadow", "shadow", "fill", "end", "shadow", "fill", "end", "end"])
    }

    @Test func colorsChangeViewByViewOnlyWhenItShows() throws {
        let color = DisplayListContent.beginColorMatrix(.saturation(0.5))
        #expect(try names(color, square, square, .endEffect) == ["color", "fill", "fill", "end color"])
        #expect(try names(.beginBlend(.multiply), color, square, square, .endEffect, .endEffect)
            == ["save", "blend multiply", "color", "fill", "end color", "color", "fill", "end color", "restore"])
    }

    @Test func eachViewIsBlurredByItself() throws {
        let blur = DisplayListContent.beginBlur(radius: 2, isOpaque: false)
        #expect(try names(blur, square, square, .endEffect) == ["blur", "fill", "end blur", "blur", "fill", "end blur"])
        #expect(try names(blur, .beginGroup, square, square, .endEffect, .endEffect)
            == ["blur", "save", "fill", "fill", "restore", "end blur"])
    }
}
