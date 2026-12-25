#if os(macOS)
@_spi(Host) import AtomicRender
import CoreGraphics

extension GraphicsContext {
    /// Draws what `content` draws with Core Graphics, through the transform, the opacity, the clips and the filters of this
    /// context (`SwiftUI.GraphicsContext.withCGContext(content:)`).
    ///
    /// It goes to pixels at once, of the canvas alone. What it draws is mixed with what is behind by the blend mode of this
    /// context, and not by those that `content` sets.
    public func withCGContext(content: (CGContext) throws -> Void) rethrows {
        let size = canvasSize
        guard let page = RenderPage(width: size.width, height: size.height, scale: environment.displayScale, transform: placeInCanvas)
        else { return }
        // What was drawn before an error stays.
        defer {
            if let (bitmap, area) = page.finish() {
                record(_ImageData(bitmap, width: area.width, height: area.height),
                       in: LayoutRect(x: area.x, y: area.y, width: area.width, height: area.height))
            }
        }
        try content(page.context)
    }
}
#endif
