import Testing
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> DisplayList {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value ?? DisplayList(items: []) }
}

private func matrix<V: View>(_ view: V) -> _ColorMatrix? {
    for item in draw(view).items {
        if case let .beginColorMatrix(m)? = item.content { return m }
    }
    return nil
}

/// The color a matrix gives to `rgba`, row by row with the fifth column as bias.
private func apply(_ m: _ColorMatrix, _ c: [Double]) -> [Double] {
    m.rows.map { row in (0..<4).reduce(row[4]) { $0 + row[$1] * c[$1] } }
}

private func near(_ a: [Double], _ b: [Double]) -> Bool {
    zip(a, b).allSatisfy { abs($0 - $1) < 0.001 }
}

private let square = Color.red.frame(width: 20, height: 20)

@Suite(.serialized) @MainActor
 struct ColorEffectTests {
    @Test func colorInvertTurnsWhiteIntoBlack() throws {
        let m = try #require(matrix(square.colorInvert()))
        #expect(near(apply(m, [1, 1, 1, 1]), [0, 0, 0, 1]))
        #expect(near(apply(m, [0.2, 0.4, 0.6, 0.5]), [0.8, 0.6, 0.4, 0.5]))
    }

    @Test func fullGrayscaleGivesEqualChannelsAndZeroLeavesTheView() throws {
        let m = try #require(matrix(square.grayscale(1)))
        let gray = apply(m, [1, 0, 0, 1])
        #expect(abs(gray[0] - gray[1]) < 0.001 && abs(gray[1] - gray[2]) < 0.001)
        #expect(abs(gray[0] - 0.2126) < 0.001)
        #expect(matrix(square.grayscale(0)) == nil)
    }

    @Test func brightnessAddsAndContrastSpreadsAroundTheMiddle() throws {
        #expect(near(apply(try #require(matrix(square.brightness(0.25))), [0.5, 0.5, 0.5, 1]), [0.75, 0.75, 0.75, 1]))
        let contrast = try #require(matrix(square.contrast(2)))
        #expect(near(apply(contrast, [0.75, 0.5, 0.25, 1]), [1, 0.5, 0, 1]))
        #expect(matrix(square.brightness(0)) == nil)
        #expect(matrix(square.contrast(1)) == nil)
    }

    @Test func saturationZeroIsGrayAndOneLeavesTheView() throws {
        let m = try #require(matrix(square.saturation(0)))
        let gray = apply(m, [1, 0, 0, 1])
        #expect(abs(gray[0] - gray[2]) < 0.001)
        #expect(matrix(square.saturation(1)) == nil)
    }

    @Test func colorMultiplyAndLuminanceToAlpha() throws {
        let multiply = try #require(matrix(square.colorMultiply(Color(red: 0.5, green: 1, blue: 0))))
        #expect(near(apply(multiply, [1, 0.5, 1, 1]), [0.5, 0.5, 0, 1]))
        let luminance = try #require(matrix(square.luminanceToAlpha()))
        #expect(near(apply(luminance, [1, 1, 1, 1]), [0, 0, 0, 1]))
        #expect(near(apply(luminance, [0, 0, 0, 1]), [0, 0, 0, 0]))
    }

    @Test func hueRotationByAFullTurnLeavesColorsAndByHalfMovesThem() throws {
        let half = try #require(matrix(square.hueRotation(.degrees(180))))
        let moved = apply(half, [1, 0, 0, 1])
        #expect(moved[0] < 0.5 && moved[3] == 1)
        let full = try #require(matrix(square.hueRotation(.degrees(360))))
        #expect(near(apply(full, [1, 0, 0, 1]), [1, 0, 0, 1]))
    }

    @Test func theMatrixBecomesAColorMatrixLayerForTheRenderer() throws {
        let list = try draw(square.colorInvert()).renderDisplayList()
        guard case let .beginColorMatrix(m, bounds)? = list.commands.first else {
            Issue.record("no color matrix layer"); return
        }
        #expect(bounds == RenderRect(x: 0, y: 0, width: 20, height: 20))
        #expect(m.r == [-1, 0, 0, 0, 1])
        #expect(list.commands.last == .endColorMatrix)
    }
}
