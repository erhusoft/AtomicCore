import Foundation
import AtomicRender

/// What a canvas drew, kept as one piece.
///
/// A canvas may draw thousands of things, and none of them is a view: the views around the canvas only have to know of the
/// whole. It is made once each time the canvas draws and shared by all the lists it is in.
public final class DrawnPicture: Equatable, @unchecked Sendable {
    /// What was drawn, in order, from the corner of the canvas.
    let items: [DisplayListItem]
    /// Draws the canvas in another size, as it is on its way from one to another.
    private let redraw: ((LayoutSize) -> [DisplayListItem])?

    private let lock = NSLock()
    /// What the renderer draws, for the place it was last drawn at.
    private var rendered: (origin: LayoutPoint, commands: [RenderCommand])?
    /// Where it draws, once somebody asks.
    private var knownArea: RenderRect??

    init(items: [DisplayListItem], redraw: ((LayoutSize) -> [DisplayListItem])? = nil) {
        self.items = items
        self.redraw = redraw
    }

    /// What the canvas draws in `size`, which is not its own.
    func drawn(in size: LayoutSize) -> DrawnPicture {
        guard let redraw else { return self }
        return DrawnPicture(items: redraw(size), redraw: redraw)
    }

    /// What the renderer draws with the corner of the canvas at `origin`, together: between what opens and closes a group.
    func commands(at origin: LayoutPoint) throws -> [RenderCommand] {
        lock.lock()
        defer { lock.unlock() }
        if let rendered, rendered.origin == origin { return rendered.commands }
        let commands = try RenderListBuilder.commands(of: items, from: origin)
        rendered = (origin, commands)
        return commands
    }

    /// The area that is drawn on, from the corner of the canvas. It is empty when nothing is drawn, and `nil` when it is
    /// not known.
    func area() throws -> RenderRect? {
        lock.lock()
        defer { lock.unlock() }
        if let knownArea { return knownArea }
        let area = try RenderListBuilder.area(of: items)
        knownArea = .some(area)
        return area
    }

    /// Two canvases may draw the same, but each time one draws it is another picture.
    public static func == (lhs: DrawnPicture, rhs: DrawnPicture) -> Bool { lhs === rhs }
}
