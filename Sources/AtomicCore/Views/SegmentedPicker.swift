import AtomicRender
import AtomicGraph
import Foundation

/// The metrics of a segmented picker as AppKit lays them out: the height of the control, the room every segment keeps
/// around its title with the line after it, the room at each end of the control, and the size of its titles.
public struct _SegmentedMetrics: Sendable {
    public var height: Double
    public var padding: Double
    /// What stays free before the first segment and after the last one.
    public var ends: Double
    public var fontSize: Double

    public init(height: Double, padding: Double, ends: Double, fontSize: Double) {
        self.height = height
        self.padding = padding
        self.ends = ends
        self.fontSize = fontSize
    }

    /// How far a control goes over the last segment, which has no line after it.
    var overhang: Double { 2 * ends - 1 }
}

extension ControlSize {
    /// The metrics of a segmented picker of this size, as SwiftUI sets them on the Mac.
    public var segmentedMetrics: _SegmentedMetrics {
        switch self {
        case .mini: _SegmentedMetrics(height: 15, padding: 9, ends: 0, fontSize: 9)
        case .small: _SegmentedMetrics(height: 18, padding: 11, ends: 0, fontSize: 11)
        case .regular: _SegmentedMetrics(height: 22, padding: 13, ends: 0, fontSize: 13)
        case .large, .extraLarge: _SegmentedMetrics(height: 30, padding: 13, ends: 3, fontSize: 13)
        }
    }

    /// The least width a segmented picker of this size takes, for the widths of its titles [O, measured with 64 pickers].
    func segmentedMinimumWidth(titles: [Double]) -> Double {
        let together: Double = switch self {
        case .mini: 1
        case .small, .regular: 3
        case .large, .extraLarge: 15
        }
        return titles.reduce(0) { $0 + $1.rounded(.up) + segmentedMetrics.padding } + together
    }

    /// The width a segmented picker of this size takes when it is free to choose, for the widths of its titles: segments
    /// as broad as the longest title needs, or somewhat more than what the titles take together [O, measured with 64
    /// pickers].
    func segmentedIdealWidth(titles: [Double]) -> Double {
        let metrics = segmentedMetrics, broadest = (titles.max() ?? 0).rounded(.up) + metrics.padding
        return max(Double(titles.count) * broadest + metrics.overhang, segmentedMinimumWidth(titles: titles))
    }

    var renderSizeCore: RenderControl.Size {
        switch self {
        case .mini: .mini
        case .small: .small
        case .regular: .regular
        case .large, .extraLarge: .large
        }
    }
}

/// The metrics of a pop up button as SwiftUI lays them out on the Mac: the height of the control, the room at
/// the left of its title, the room the double chevron takes at the right, and the size of its title.
public struct _PopupMetrics: Sendable {
    public var height: Double
    public var titleInset: Double
    public var chevronSpace: Double
    public var fontSize: Double

    public init(height: Double, titleInset: Double, chevronSpace: Double, fontSize: Double) {
        self.height = height
        self.titleInset = titleInset
        self.chevronSpace = chevronSpace
        self.fontSize = fontSize
    }
}

extension ControlSize {
    /// The metrics of a pop up button of this size, as SwiftUI sets them on the Mac.
    public var popupMetrics: _PopupMetrics {
        switch self {
        case .mini: _PopupMetrics(height: 13, titleInset: 5, chevronSpace: 15, fontSize: 9)
        case .small: _PopupMetrics(height: 16, titleInset: 6, chevronSpace: 18, fontSize: 11)
        case .regular: _PopupMetrics(height: 20, titleInset: 8, chevronSpace: 24, fontSize: 13)
        case .large, .extraLarge: _PopupMetrics(height: 28, titleInset: 8, chevronSpace: 32, fontSize: 13)
        }
    }
}

/// How the width of a segmented picker is shared out between its segments, as AppKit does: equally when every title fits
/// in its share. If not, segments go in as few groups of the same width as fit, and what is left is shared out among all
/// but the broadest ones [O, measured with 170 pickers].
public enum _SegmentedLayout {
    /// The width of every segment of a picker of `width` points whose titles are `textWidths` points wide, each with the
    /// line after it. They do not depend on the one selected, so that no title moves when another is chosen.
    public static func segmentWidths(textWidths: [Double], width: Double, size: ControlSize) -> [Double] {
        let metrics = size.segmentedMetrics, count = textWidths.count
        guard count > 0 else { return [] }
        let needed = textWidths.map { $0.rounded(.up) + metrics.padding }
        let share = ((width - metrics.overhang) / Double(count)).rounded(.down)
        if share >= needed.max()! { return Array(repeating: share, count: count) }
        // The segments at the ends count with what the control keeps around them, two or three points more.
        let (start, end): (Double, Double) = switch size {
        case .mini: (1, 0)
        case .small, .regular: (2, 1)
        case .large, .extraLarge: (8, 7)
        }
        func around(_ index: Int) -> Double { (index == 0 ? start : 0) + (index == count - 1 ? end : 0) }
        let whole = needed.indices.map { needed[$0] + around($0) }
        let order = whole.indices.sorted { whole[$0] < whole[$1] }
        let room = width - metrics.overhang + start + end
        for groups in stride(from: 2, through: max(2, count), by: 1) {
            let sorted = order.map { whole[$0] }
            guard let (total, starts) = narrowest(sorted, groups: min(groups, count)), total <= room || groups >= count else { continue }
            // The last group has the broadest ones, which take no more.
            let last = starts.last ?? 0
            let spare = last > 0 ? max(0, ((room - total) / Double(last)).rounded(.down)) : 0
            var widths = needed
            for (place, index) in order.enumerated() {
                let next = starts.first { $0 > place } ?? count
                widths[index] = sorted[next - 1] + (place < last ? spare : 0) - around(index)
            }
            return widths
        }
        return needed
    }

    /// The way of splitting `widths`, from the narrowest to the broadest, in groups as broad as their broadest one that
    /// takes the least room, with where every group starts.
    private static func narrowest(_ widths: [Double], groups: Int) -> (total: Double, starts: [Int])? {
        // What the first widths take in so many groups.
        var best: [(total: Double, starts: [Int])?] = [(0, [])] + Array(repeating: nil, count: widths.count)
        for _ in 0..<groups {
            var next: [(total: Double, starts: [Int])?] = Array(repeating: nil, count: widths.count + 1)
            for end in 1...widths.count {
                for start in 0..<end {
                    guard let before = best[start] else { continue }
                    let total = before.total + Double(end - start) * widths[end - 1]
                    if total < next[end]?.total ?? .infinity { next[end] = (total, before.starts + [start]) }
                }
            }
            best = next
        }
        return best[widths.count]
    }
}

/// Lays the tagged options of a segmented picker over the native track the platform draws: every option
/// centered in its own segment, over the raised or filled space the track gives it.
public struct _SegmentedChromeModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let identity = UInt64(modifier.value.id.rawValue)
        // The options only place their text: the chrome is the track that this modifier draws under them.
        let childEnvironment = inputs.owner.apply {
            Attribute(ChildEnvironment(parent: inputs.base.environment) { environment in
                environment._optionAppearance = .segmentedNative
                environment.font = .system(size: environment.controlSize.segmentedMetrics.fontSize)
                // The frame of a title has whole points, with the title in the middle.
                environment.multilineTextAlignment = .center
                guard environment._isInToolbar else { return }
                environment.foregroundStyle = AnyShapeStyle(_ToolbarLook(environment).color(1))
                environment._toolbarSymbolSize = environment.controlSize.segmentedMetrics.fontSize
                if environment.controlSize == .large { environment.imageScale = .large }
            })
        }
        var childInputs = inputs.arranged(nil)
        childInputs.base = GraphInputs(
            time: inputs.base.time,
            environment: childEnvironment,
            transaction: inputs.base.transaction,
            host: inputs.base.host
        )
        var outputs = body(_Graph(), childInputs)
        let environment = inputs.base.environment
        wrapNode(&outputs, owner: inputs.owner) { child in
            let small = displayIdentity(identity)
            func makeItem(_ x: Double, _ y: Double, _ width: Double, _ height: Double,
                          _ content: DisplayListContent, at identity: UInt32 = small) -> DisplayListItem {
                DisplayListItem(
                    frame: LayoutPoint(x: x, y: y), size: LayoutSize(width: width, height: height),
                    version: DisplayVersion(value: 1), identity: identity, payload: 4, content: content)
            }
            /// The tagged options, with their tag, the width of their title, and the items they draw.
            func options() -> [(tag: AnyHashable, textWidth: Double, items: [DisplayListItem])] {
                var found: [(tag: AnyHashable, textWidth: Double, items: [DisplayListItem])] = []
                for item in child.items(in: LayoutRect(size: child.size(ProposedLayoutSize.unspecified))) {
                    if case .hitRegion(let region)? = item.content, region.kind == .option {
                        found.append((region.tag ?? AnyHashable(""), item.size.width, [item]))
                    } else if !found.isEmpty {
                        found[found.count - 1].items.append(item)
                    }
                }
                return found
            }
            func isRegion(_ item: DisplayListItem) -> Bool {
                if case .hitRegion? = item.content { true } else { false }
            }
            func isEnd(_ item: DisplayListItem) -> Bool {
                if case .hitRegion(let region)? = item.content { region.kind == .scopeEnd } else { false }
            }
            /// An option over its segment, with what it shows, `opacity` of it, in the middle.
            func segment(_ option: [DisplayListItem], in frame: LayoutRect, offset: LayoutPoint, opacity: Double) -> [DisplayListItem] {
                guard let place = option.first else { return [] }
                let move = LayoutPoint(x: frame.midX - place.size.width / 2 + offset.x - place.frame.x,
                                       y: frame.midY - place.size.height / 2 + offset.y - place.frame.y)
                // What it shows is inside of its regions.
                let regions = option.filter(isRegion).map { item in
                    var region = item
                    (region.frame, region.size) = (frame.origin, frame.size)
                    return region
                }
                let shown = option.filter { !isRegion($0) }.moved(by: move).faded(by: opacity)
                return regions.filter { !isEnd($0) } + shown + regions.filter(isEnd)
            }
            func described(_ option: [DisplayListItem], isSelected: Bool, in frame: LayoutRect, offset: LayoutPoint, opacity: Double,
                           _ values: EnvironmentValues) -> [DisplayListItem] {
                let drawn = segment(option, in: frame, offset: offset, opacity: opacity)
                guard case let .hitRegion(region)? = option.first?.content else { return drawn }
                return drawn.described(by: .option(region, isSelected: isSelected, isEnabled: values.isEnabled), in: frame)
            }
            func grouped(_ items: [DisplayListItem], in frame: LayoutRect) -> [DisplayListItem] {
                var details = _AccessibilityDetails()
                details.role = .radioGroup
                return items.described(by: _AccessibilityScope(identity: small, details: details, children: .contained), in: frame)
            }
            /// The segments as a toolbar has them: alike, with a line around when there is a text, and the one chosen filled.
            func toolbarSegments(_ options: [(tag: AnyHashable, textWidth: Double, items: [DisplayListItem])], selected: Int,
                                 in frame: LayoutRect, _ values: EnvironmentValues) -> [DisplayListItem] {
                let look = _ToolbarLook(values), metrics = _ToolbarMetrics(values.controlSize)
                let hasText = options.contains { $0.items.contains { if case .text? = $0.content { true } else { false } } }
                var items = look.bezel(in: frame, fill: 0, hasLine: hasText, radius: metrics.radius, identity: small)
                let width = frame.width / Double(max(1, options.count))
                for (index, option) in options.enumerated() {
                    let isOn = index == selected, isPressed = values._optionSelection?.pressed == option.tag
                    let left = (Double(index) * width).rounded(), right = (Double(index + 1) * width).rounded()
                    let place = LayoutRect(x: frame.minX + left, y: frame.minY, width: right - left, height: frame.height)
                    let fill = look.fill(isOn: isOn, isPressed: isPressed && values.isEnabled,
                                         isHovered: values._optionSelection?.hovered == option.tag)
                    items += look.bezel(in: place, fill: fill, hasLine: false, radius: metrics.radius, identity: small)
                    if hasText, index > 0, index != selected, index != selected + 1 {
                        items += look.divider(at: Double(place.minX), in: frame, identity: small)
                    }
                    let ink = values.isEnabled && look.isActive ? look.ink(isOn: isOn, isPressed: isPressed) : _ToolbarLook.dimmedInk
                    items += described(option.items, isSelected: isOn, in: place, offset: LayoutPoint(x: -0.5, y: -1), opacity: ink, values)
                }
                return grouped(items, in: frame)
            }
            let node = LayoutEngineBox(
                measure: { proposal in
                    let metrics = environment.value.controlSize.segmentedMetrics
                    if environment.value._isInToolbar {
                        let metrics = _ToolbarMetrics(environment.value.controlSize)
                        return LayoutSize(width: metrics.segmentsWidth(options().map(\.textWidth)), height: metrics.height)
                    }
                    // It never gets narrower than its titles.
                    let size = environment.value.controlSize, titles = options().map(\.textWidth)
                    let width = proposal.width.map { max(Double($0), size.segmentedMinimumWidth(titles: titles)) }
                        ?? size.segmentedIdealWidth(titles: titles)
                    return LayoutSize(width: width, height: metrics.height)
                },
                draw: { frame in
                    let values = environment.value
                    let options = options()
                    let selected = options.firstIndex { $0.tag == values._optionSelection?.selected } ?? 0
                    if values._isInToolbar { return toolbarSegments(options, selected: selected, in: frame, values) }
                    let widths = _SegmentedLayout.segmentWidths(
                        textWidths: options.map(\.textWidth), width: frame.width, size: values.controlSize)
                    // The one selected goes over the lines around it.
                    var shown = widths
                    if selected < shown.count {
                        if selected > 0 { shown[selected - 1] -= 1; shown[selected] += 1 }
                        if selected < shown.count - 1 { shown[selected] += 1; shown[selected + 1] -= 1 }
                    }
                    var control = RenderControl(
                        .segmentedPicker, size: values.controlSize.renderSizeCore,
                        segments: options.count, selectedSegment: selected,
                        segmentWidths: shown).resolved(in: values)
                    // Only the titles tell a disabled one.
                    control.isEnabled = true
                    var items = [makeItem(frame.origin.x, frame.origin.y, frame.width, frame.height, .control(control))]
                    // Every option over its own segment, its title centered in it.
                    var x = frame.origin.x + values.controlSize.segmentedMetrics.ends
                    for (index, option) in options.enumerated() {
                        // Without the line after it.
                        let width = widths[index] - 1
                        // A title has whole points, in the middle or half a point to the right of it.
                        let free = width - Double(option.textWidth).rounded(.up)
                        let aside = (free / 2).rounded(.up) - free / 2
                        let labelOffset = (values.controlSize == .small || values.controlSize == .mini) ? 0.0 : -1.0
                        let pressed = values._optionSelection?.pressed == option.tag
                        if values.isEnabled, pressed || values._optionSelection?.hovered == option.tag {
                            let shade: Double = values.colorScheme == .dark ? 1 : 0
                            items.append(makeItem(x, frame.origin.y, width, frame.height, .roundedRect(
                                cornerRadius: 4, colorRed: shade, colorGreen: shade, colorBlue: shade,
                                colorAlpha: pressed ? 0.14 : 0.07)))
                        }
                        // Only the titles of a disabled picker are dimmed, not its track.
                        items += described(option.items, isSelected: index == selected, in: LayoutRect(
                            x: x, y: frame.origin.y, width: width, height: frame.height), offset: LayoutPoint(x: aside, y: labelOffset),
                                           opacity: values.isEnabled ? 1 : 0.28, values)
                        x += width + 1
                    }
                    return grouped(items.asOneControl(in: frame, identity: small), in: frame)
                })
            let values = environment.value
            let metrics = values.controlSize.segmentedMetrics
            node.setBaseline(top: (metrics.height - 16) / 2 - (values.controlSize == .small ? 0 : 1),
                             of: Text(verbatim: "Ag").font(.system(size: metrics.fontSize)), in: values)
            return node
        }
        return outputs
    }
}

extension [DisplayListItem] {
    /// The parts of a control, that what is around, as an opacity, applies to as a whole.
    func asOneControl(in frame: LayoutRect, identity: UInt32) -> [DisplayListItem] {
        guard count > 1 else { return self }
        func item(_ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1), identity: identity, payload: 0,
                            content: content)
        }
        return [item(.beginGroup)] + self + [item(.endEffect)]
    }
}

private extension [DisplayListItem] {
    /// The items somewhere else. What they draw has its places in their frames.
    func moved(by delta: LayoutPoint) -> [DisplayListItem] {
        map { item in
            var moved = item
            moved.frame = LayoutPoint(x: item.frame.x + delta.x, y: item.frame.y + delta.y)
            return moved
        }
    }
}

nonisolated extension View {
    /// Lays the tagged options inside over the native track of a segmented picker.
    nonisolated public func _segmentedChrome() -> some View {
        modifier(_SegmentedChromeModifier())
    }
}
