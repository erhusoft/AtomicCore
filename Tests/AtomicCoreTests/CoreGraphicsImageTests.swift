import Foundation
import Testing
@_spi(Host) @testable import AtomicCore
@_spi(Host) import AtomicRender

/// Images from the pixels of a `CGImage` of Core Graphics: on macOS Apple's, on Windows that of AtomicGraphics.
@Suite struct CoreGraphicsImageTests {
    /// Three pixels in a row, premultiplied: red, half-transparent green and blue.
    private func row(littleEndianFirst: Bool = false) throws -> CGImage {
        let pixels: [UInt8] = littleEndianFirst
            ? [0, 0, 255, 255, 0, 64, 0, 128, 255, 0, 0, 255]
            : [255, 0, 0, 255, 0, 64, 0, 128, 0, 0, 255, 255]
        let info = littleEndianFirst
            ? CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            : CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
        return try #require(CGImage(width: 3, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 12,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider,
                                    decode: nil, shouldInterpolate: true, intent: .defaultIntent))
    }

    private func loaded(_ image: Image) -> _ImageData? {
        if case let .loaded(data) = image.storage { data } else { nil }
    }

    @Test func anImageOfPixelsHasTheirSizeOverItsScale() throws {
        let image = try #require(loaded(Image(decorative: try row(), scale: 2)))
        #expect(image.width == 1.5 && image.height == 0.5)
        #expect(image.bitmap != nil)
    }

    @Test func aTurnedImageSwapsItsSides() throws {
        let image = try #require(loaded(Image(decorative: try row(), scale: 1, orientation: .right)))
        #expect(image.width == 1 && image.height == 3)
    }

    @Test func aCGImageKeepsWhatItWasMadeWith() throws {
        let image = try row()
        #expect(image.width == 3 && image.height == 1 && image.bytesPerRow == 12)
        #expect(image.alphaInfo == .premultipliedLast)
        #expect(CGImage(width: 3, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 12,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                        provider: CGDataProvider(data: Data([1, 2, 3]) as CFData)!, decode: nil,
                        shouldInterpolate: true, intent: .defaultIntent) == nil)
    }

    #if !canImport(CoreGraphics)
    @Test func thePixelsAreReadInAnyOrderAndWithoutTheirAlphaMultiplied() throws {
        let expected: [UInt8] = [255, 0, 0, 255, 0, 128, 0, 128, 0, 0, 255, 255]
        #expect(try row()._straightRGBA == expected)
        #expect(try row(littleEndianFirst: true)._straightRGBA == expected)
    }

    @Test func aTurnedBitmapHasItsPixelsTurned() throws {
        let bitmap = RenderBitmap(try row(), orientation: 6)
        let drawn = try #require(bitmap.native as? D2DImage)
        #expect(drawn.width == 1 && drawn.height == 3)
    }
    #endif
}
