import AtomicGraph
import AtomicRender

/// How the controls of a window's toolbar look: AppKit draws them there with the same few marks, black in light views and
/// white in dark ones [O, measured on the screen].
@_spi(Host) public struct _ToolbarLook: Equatable, Sendable {
    public var isDark: Bool
    public var isEnabled = true
    /// Whether the window has the keyboard.
    public var isActive = true

    public init(isDark: Bool) { self.isDark = isDark }

    public init(_ environment: EnvironmentValues) {
        isDark = environment.colorScheme == .dark
        isEnabled = environment.isEnabled
        isActive = environment.controlActiveState != .inactive
    }

    /// How much of the color what is in a control has.
    public func ink(isOn: Bool = false, isPressed: Bool = false) -> Double {
        switch (isOn, isPressed) {
        case (true, true): isDark ? 0.9 : 1
        case (false, true): isDark ? 0.9 : 0.85
        case (true, false): 0.7
        case (false, false): isDark ? 0.5 : 0.55
        }
    }

    /// The ink to draw what is in a control with.
    public func labelInk(isOn: Bool = false, isPressed: Bool = false) -> Double {
        isEnabled ? ink(isOn: isOn, isPressed: isPressed) : Self.dimmedInk
    }

    /// The same for a disabled control, and for the ones that dim in the windows without the keyboard.
    public static let dimmedInk = 0.25

    /// How much of the color fills the control.
    public func fill(isOn: Bool = false, isPressed: Bool = false, isHovered: Bool = false) -> Double {
        (isOn ? 0.05 : 0) + (isPressed ? isOn ? 0.15 : 0.1 : isHovered && isEnabled ? 0.05 : 0)
    }

    /// How much of it the line around a control has.
    public static let line = 0.05

    /// The line between two parts of a control, `x` points from its side.
    func divider(at x: Double, in frame: LayoutRect, identity: UInt32) -> [DisplayListItem] {
        let inset: Double = frame.height < 18 ? 3 : 4
        return bezel(in: LayoutRect(x: x, y: Double(frame.minY) + inset, width: 1, height: Double(frame.height) - 2 * inset),
                     fill: Self.line, hasLine: false, radius: 0, identity: identity)
    }

    /// The color of what is loose in a toolbar.
    public static let plainStyle = AnyShapeStyle(Color(_light: Color(white: 0, opacity: 0.7), dark: Color(white: 1, opacity: 0.9)))

    public func color(_ opacity: Double) -> Color { Color(white: isDark ? 1 : 0, opacity: opacity) }

    /// The bezel of a control in `frame`.
    func bezel(in frame: LayoutRect, fill: Double, hasLine: Bool, radius: Double, identity: UInt32) -> [DisplayListItem] {
        let shade: Double = isDark ? 1 : 0
        func item(_ frame: LayoutRect, _ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1), identity: identity,
                            payload: 4, content: content, isPlacedExactly: true)
        }
        if fill > 0 {
            return [item(frame, .roundedRect(cornerRadius: radius, colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: fill))]
        }
        guard hasLine else { return [] }
        return [item(frame.insetBy(dx: 0.5, dy: 0.5), .strokeRoundedRect(
            cornerRadius: radius - 0.5, colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: Self.line, lineWidth: 1))]
    }
}

/// The measures of the controls of a window's toolbar, for each size of controls.
@_spi(Host) public struct _ToolbarMetrics: Equatable, Sendable {
    /// The arrow of a menu, two strokes that meet in a point below; one that points up as well stands for a pop-up button.
    public struct Arrow: Equatable, Sendable {
        /// The room it takes in the control.
        public var width: Double
        /// Half the width of its strokes, and their height.
        var half: Double, tip: Double
        var lineWidth: Double
        /// Where the strokes start, from the middle of the control.
        var start: Double
        var pointsUpToo = false

        /// The arrow with its middle at `x` in the control that has `frame`.
        func item(at x: Double, in frame: LayoutRect, ink: Double, isDark: Bool, identity: UInt32) -> DisplayListItem {
            let shade: Double = isDark ? 1 : 0, height = pointsUpToo ? 2 * (start + tip) : tip
            var strokes: [Path.Segment] = [.move(to: LayoutPoint(x: 0, y: height - tip)), .line(to: LayoutPoint(x: half, y: height)),
                                           .line(to: LayoutPoint(x: 2 * half, y: height - tip))]
            if pointsUpToo {
                strokes += [.move(to: LayoutPoint(x: 0, y: tip)), .line(to: LayoutPoint(x: half, y: 0)), .line(to: LayoutPoint(x: 2 * half, y: tip))]
            }
            var item = DisplayListItem(
                frame: LayoutPoint(x: x - half, y: Double(frame.midY) + (pointsUpToo ? -height / 2 : start)),
                size: LayoutSize(width: 2 * half, height: height),
                version: DisplayVersion(value: 1), identity: identity, payload: 4,
                content: .path(description: "Arrow", colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: ink,
                               isStroke: true, lineWidth: lineWidth, elements: strokes), isPlacedExactly: true)
            item.strokeStyle = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            return item
        }
    }

    public var height: Double
    public var radius: Double
    /// The room at each side of what is in a button.
    public var padding: Double
    /// The room at the start of a menu, between its label and its arrow, and after it.
    public var menuPadding: Double, menuGap: Double, menuEnd: Double
    public var menuArrow: Arrow, popupArrow: Arrow, splitArrow: Arrow
    /// The room at each side of the title of a segment, what the whole control has besides, and the least width of a segment.
    var segmentPadding: Double, segmentsExtra: Double, leastSegment: Double
    /// Where the text of a control stands.
    public var baseline: Double { height == 28 ? 18 : height == 22 ? 15 : height == 18 ? 12 : 10 }
    /// The room for the arrow of a menu with an action of its own.
    public var splitWidth: Double
    /// The room at each side of the label of such a menu.
    public var splitPadding: Double { height == 28 ? 8 : padding }

    public init(_ size: ControlSize) {
        switch size {
        case .mini:
            (height, radius, padding, menuPadding, menuGap, menuEnd) = (15, 4, 3, 4, 2, 5)
            menuArrow = Arrow(width: 6, half: 1.75, tip: 1.5, lineWidth: 1.5, start: -0.25)
            popupArrow = Arrow(width: 4, half: 1.5, tip: 1.25, lineWidth: 1.25, start: 1, pointsUpToo: true)
            splitArrow = Arrow(width: 7, half: 2.75, tip: 2.75, lineWidth: 1.5, start: -1)
            (segmentPadding, segmentsExtra, leastSegment, splitWidth) = (9, 1, 18.5, 15)
        case .small:
            (height, radius, padding, menuPadding, menuGap, menuEnd) = (18, 5, 4, 6, 4, 6)
            menuArrow = Arrow(width: 5, half: 1.75, tip: 1.5, lineWidth: 1.5, start: -0.25)
            popupArrow = Arrow(width: 5, half: 1.75, tip: 1.5, lineWidth: 1.5, start: 1.75, pointsUpToo: true)
            splitArrow = Arrow(width: 7, half: 2.75, tip: 2.75, lineWidth: 1.5, start: -1)
            (segmentPadding, segmentsExtra, leastSegment, splitWidth) = (15, 1, 21.5, 15)
        case .regular:
            (height, radius, padding, menuPadding, menuGap, menuEnd) = (22, 5, 5, 8, 6, 8)
            menuArrow = Arrow(width: 7, half: 2.75, tip: 2.75, lineWidth: 1.625, start: -1)
            popupArrow = Arrow(width: 7, half: 2.75, tip: 2.75, lineWidth: 1.625, start: 2, pointsUpToo: true)
            splitArrow = Arrow(width: 7, half: 2.75, tip: 2.5, lineWidth: 1.375, start: -1.25)
            (segmentPadding, segmentsExtra, leastSegment, splitWidth) = (13, 1, 25.5, 19)
        case .large, .extraLarge:
            (height, radius, padding, menuPadding, menuGap, menuEnd) = (28, 6, 5, 8, 6, 8)
            menuArrow = Arrow(width: 8, half: 3, tip: 3, lineWidth: 1.75, start: -1.35)
            popupArrow = Arrow(width: 8, half: 3, tip: 3.25, lineWidth: 1.875, start: 2.5, pointsUpToo: true)
            splitArrow = Arrow(width: 7, half: 2.75, tip: 2.5, lineWidth: 1.375, start: -1.25)
            (segmentPadding, segmentsExtra, leastSegment, splitWidth) = (17, 11, 40.5, 25)
        }
    }

    /// The width of a segmented control whose segments, all alike, have titles of `widths`.
    func segmentsWidth(_ widths: [Double]) -> Double {
        let widths = widths.map { $0.rounded(.up) }, count = Double(widths.count)
        return max(count * ((widths.max() ?? 0) + segmentPadding) - 1,
                   widths.reduce(0, +) + count * segmentPadding + segmentsExtra,
                   count * leastSegment - 1).rounded()
    }
}

private struct ToolbarSymbolSizeKey: EnvironmentKey {
    static var defaultValue: Double? { nil }
}

extension EnvironmentValues {
    /// The size of the symbols in a control of a window's toolbar, which are alike whatever their font.
    @_spi(Host) public var _toolbarSymbolSize: Double? {
        get { self[ToolbarSymbolSizeKey.self] }
        set { self[ToolbarSymbolSizeKey.self] = newValue }
    }
}

/// Puts what is in a control of a window's toolbar in its bezel, which has a line around when there is a text in it.
@_spi(Host) public struct _ToolbarBezelLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    /// The room before and after the label.
    let leading: Double, trailing: Double
    let isOn: Bool, isPressed: Bool, isHovered: Bool
    /// Whether it dims in the windows without the keyboard even without a text.
    let dimsAlways: Bool
    let arrow: Arrow

    /// The arrow of a menu, at the end or in a part of its own when the menu also does something by itself.
    public enum Arrow: Sendable { case none, menu, split }

    public init(leading: Double, trailing: Double, isOn: Bool = false, isPressed: Bool = false, isHovered: Bool = false,
                dimsAlways: Bool = false, arrow: Arrow = .none) {
        self.leading = leading
        self.trailing = trailing
        self.isOn = isOn
        self.isPressed = isPressed
        self.isHovered = isHovered
        self.dimsAlways = dimsAlways
        self.arrow = arrow
    }

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ToolbarBezelLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        let environment = inputs.base.environment
        wrapNode(&outputs, owner: inputs.owner) { child in
            let bezel = source.value, values = environment.value
            let look = _ToolbarLook(values), metrics = _ToolbarMetrics(values.controlSize)
            let identity = displayIdentity(UInt64(source.id.rawValue))
            let room = bezel.leading + bezel.trailing
            func size(in width: CGFloat?) -> LayoutSize {
                child.size(ProposedLayoutSize(width: width.map { max(0, $0 - room) }, height: metrics.height))
            }
            func label(in size: LayoutSize) -> LayoutRect {
                let label = Self.size(child, in: size.width - room, height: metrics.height)
                let spare = Double(size.width) - room - Double(label.width), over = Double(size.height - label.height)
                // Its first line stands where the ones of the other controls do, whatever its height.
                let baseline = child.dimensions(label).explicitValue(VerticalAlignment.firstTextBaseline.guide)
                return LayoutRect(x: bezel.leading + spare / 2, y: baseline.map { metrics.baseline + (bezel.arrow != .none && metrics.height == 18 ? 1 : 0) - Double($0).rounded() } ?? (over / 2).rounded(.down),
                                  width: Double(label.width), height: Double(label.height))
            }
            let node = LayoutEngineBox(priority: child.priority, measure: {
                LayoutSize(width: size(in: $0.width).width + room, height: metrics.height)
            }, draw: { frame in
                var items = child.items(in: label(in: frame.size).offsetBy(dx: frame.minX, dy: frame.minY))
                let hasText = items.contains { if case .text? = $0.content { true } else { false } }
                var ink = look.labelInk(isOn: bezel.isOn, isPressed: bezel.isPressed)
                if look.isEnabled, !look.isActive, hasText || bezel.isOn || bezel.dimsAlways {
                    items = items.faded(by: _ToolbarLook.dimmedInk / ink)
                    ink = _ToolbarLook.dimmedInk
                }
                let fill = look.fill(isOn: bezel.isOn, isPressed: bezel.isPressed, isHovered: bezel.isHovered)
                var drawn = look.bezel(in: frame, fill: fill, hasLine: hasText, radius: metrics.radius, identity: identity)
                switch bezel.arrow {
                case .none: break
                case .menu:
                    let arrow = metrics.menuArrow
                    items.append(arrow.item(at: Double(frame.maxX) - metrics.menuEnd - arrow.width / 2, in: frame, ink: ink,
                                            isDark: look.isDark, identity: identity))
                case .split:
                    if hasText || fill > 0 {
                        drawn += look.divider(at: Double(frame.maxX) - metrics.splitWidth - 1, in: frame, identity: identity)
                    }
                    items.append(metrics.splitArrow.item(at: Double(frame.maxX) - metrics.splitWidth / 2, in: frame, ink: ink,
                                                         isDark: look.isDark, identity: identity))
                }
                return drawn + items
            })
            node.forwardGuides(of: child) { label(in: LayoutSize(width: $0.width, height: $0.height)) }
            node.layoutValues = child.layoutValues
            return node
        }
        return outputs
    }

    nonisolated private static func size(_ child: LayoutEngineBox, in width: CGFloat, height: CGFloat) -> LayoutSize {
        child.size(ProposedLayoutSize(width: max(0, width), height: height))
    }
}
