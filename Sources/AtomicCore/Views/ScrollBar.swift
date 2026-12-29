/// The bar that shows what part of its content a scroll view shows, and moves it when it is dragged.
struct ScrollBar {
    let isVertical: Bool
    /// Where the bar goes: a strip beside the content, or over its edge when the bar floats.
    let track: LayoutRect
    /// The part of the content that shows, and how far it is from the beginning, both from 0 to 1.
    let proportion: Double, position: Double
    /// Whether it has a strip of its own, as the bars of the Mac do with a mouse.
    let hasTrack: Bool
    /// Whether that strip is drawn. Its room is there all the same.
    var showsTrack = true
    let isDark: Bool
    /// Whether the pointer is hovering over or dragging this scrollbar.
    var isHovered = false
    var isDragged = false

    /// The room between the ends of the strip and the knob.
    private var margin: Double { hasTrack ? 2 : 0 }
    private var room: Double { max(0, (isVertical ? track.height : track.width) - 2 * margin) }
    private var length: Double { min(room, max(20, room * proportion)) }

    /// Where the leading edge of the knob sits along the strip.
    private var knobStart: Double { margin + (room - length) * position }

    /// Offset from the knob's leading edge where a drag at `place` grabbed it (or the center when clicking the track).
    func grabOffset(at place: Double) -> Double {
        let start = knobStart
        if place >= start && place <= start + length {
            return place - start
        }
        return length / 2
    }

    /// How far the content is when the knob grabbed at `grabOffset` is dragged to `place`.
    func position(at place: Double, grabOffset: Double) -> Double {
        min(max((place - margin - grabOffset) / max(1, room - length), 0), 1)
    }

    /// How far the content is when the middle of the knob is `place` from the beginning of the strip.
    func position(at place: Double) -> Double {
        position(at: place, grabOffset: length / 2)
    }

    /// What is between the ends of the bars of both axes.
    static func corner(isDark: Bool) -> DisplayListContent {
        isDark ? .fillRect(colorRed: 188.0 / 255, colorGreen: 188.0 / 255, colorBlue: 188.0 / 255, colorAlpha: 19.0 / 255)
            : .fillRect(colorRed: 250.0 / 255, colorGreen: 250.0 / 255, colorBlue: 250.0 / 255, colorAlpha: 1)
    }

    /// What it draws, with a way to put it in a frame.
    func items(_ item: (LayoutRect, DisplayListContent) -> DisplayListItem) -> [DisplayListItem] {
        /// A part of the bar: `start` and `length` along it, `side` and `breadth` across it.
        func part(_ start: Double, _ length: Double, _ side: Double, _ breadth: Double) -> LayoutRect {
            isVertical ? LayoutRect(x: track.minX + side, y: track.minY + start, width: breadth, height: length)
                : LayoutRect(x: track.minX + start, y: track.minY + side, width: length, height: breadth)
        }
        let breadth = isVertical ? track.width : track.height, whole = isVertical ? track.height : track.width
        guard hasTrack else {
            let start = (room - length) * position
            if isHovered || isDragged {
                let expanded = min(11.0, breadth + 3.0)
                let shift = breadth - expanded
                let trackBg: DisplayListContent = isDark
                    ? .fillRect(colorRed: 1, colorGreen: 1, colorBlue: 1, colorAlpha: 0.12)
                    : .fillRect(colorRed: 0, colorGreen: 0, colorBlue: 0, colorAlpha: 0.08)
                let alpha = isDragged ? 0.72 : 0.62
                let knobColor = DisplayListContent.capsule(colorRed: 0.5, colorGreen: 0.5, colorBlue: 0.5, colorAlpha: alpha)
                return [
                    item(part(0, whole, shift - 1, expanded + 2), trackBg),
                    item(part(start, length, shift, expanded), knobColor)
                ]
            }
            let gray = DisplayListContent.capsule(colorRed: 0.5, colorGreen: 0.5, colorBlue: 0.5, colorAlpha: 0.5)
            return [item(part(start, length, 0, breadth), gray)]
        }
        func fill(_ white: Double, _ alpha: Double = 255) -> DisplayListContent {
            .fillRect(colorRed: white / 255, colorGreen: white / 255, colorBlue: white / 255, colorAlpha: alpha / 255)
        }
        func knob(_ white: Double, _ alpha: Double) -> DisplayListContent {
            .capsule(colorRed: white, colorGreen: white, colorBlue: white, colorAlpha: alpha)
        }
        // The strip has a line at each side. The knob is in the middle of what is between them, on whole points.
        let length = length.rounded(.down), start = (margin + (room - length) * position).rounded(.down)
        let last = breadth - 1
        if isDark {
            let strip = !showsTrack ? [] : [item(part(0, whole, 0, 1), fill(213, 43)), item(part(0, whole, 1, last - 1), fill(188, 19)),
                                            item(part(0, whole, last, 1), fill(185, 22))]
            let knobAlpha = isDragged ? 0.55 : isHovered ? 0.44 : 0.3
            return strip + [
                    item(part(start + 0.5, length - 1, 3.5, 9),
                         .strokeRoundedRect(cornerRadius: 4.5, colorRed: 0, colorGreen: 0, colorBlue: 0, colorAlpha: 0.18, lineWidth: 1)),
                    item(part(start + 1, length - 2, 4, 8), knob(1, knobAlpha))]
        }
        let strip = !showsTrack ? [] : [
            item(part(0, whole, 0, 1), fill(226)), item(part(0, whole, 1, 1), fill(246)), item(part(0, whole, 2, 1), fill(247)),
            item(part(0, whole, 3, last - 3), fill(249)), item(part(0, whole, last, 1), fill(233))]
        let knobWhite = isDragged ? 132.0 / 255 : isHovered ? 160.0 / 255 : 192.0 / 255
        return strip + [
                item(part(start + 1, length - 2, 4, 8), knob(knobWhite, 1))]
    }
}
