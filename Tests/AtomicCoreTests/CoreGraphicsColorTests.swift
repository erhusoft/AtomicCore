import Testing
@testable import AtomicCore

/// Colors through the `CGColor` of Core Graphics: on macOS Apple's, on Windows that of AtomicGraphics with Apple's names.
@Suite struct CoreGraphicsColorTests {
    @Test func aColorOfCoreGraphicsKeepsItsComponents() {
        let color = Color(cgColor: CGColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.5))
        let resolved = color.resolve(in: EnvironmentValues())
        #expect(abs(resolved.red - 0.2) < 1e-4 && abs(resolved.green - 0.4) < 1e-4 && abs(resolved.blue - 0.6) < 1e-4)
        #expect(abs(resolved.opacity - 0.5) < 1e-4)
    }

    @Test func aColorGivesItsCGColorInSRGB() throws {
        let cgColor = try #require(Color(red: 1, green: 0.5, blue: 0, opacity: 0.25).cgColor)
        let parts = try #require(cgColor.components)
        #expect(parts.count == 4)
        #expect(abs(Double(parts[0]) - 1) < 1e-4 && abs(Double(parts[1]) - 0.5) < 1e-4 && abs(Double(parts[2])) < 1e-4)
        #expect(abs(Double(cgColor.alpha) - 0.25) < 1e-4)
        #expect(cgColor.colorSpace?.model == .rgb)
    }

    @Test func aColorThatDependsOnTheEnvironmentHasNoCGColor() {
        #expect(Color.primary.cgColor == nil)
    }

    @Test func aColorOfSRGBIsKeptToItsRange() throws {
        let wide = CGColor(srgbRed: 1.2, green: -0.1, blue: 0.5, alpha: 1)
        let expected: [Double] = [1, 0, 0.5, 1]
        #expect(try #require(wide.components).map { Double($0) } == expected)
        for name in [CGColorSpace.sRGB, CGColorSpace.extendedSRGB] {
            let space = try #require(CGColorSpace(name: name))
            let parts = try #require(wide.converted(to: space, intent: .defaultIntent, options: nil)?.components)
            #expect(parts.map { Double($0) } == expected)
        }
    }
}
