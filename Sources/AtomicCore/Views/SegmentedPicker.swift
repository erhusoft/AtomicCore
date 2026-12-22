import AtomicRender
import AtomicGraph
import Foundation

/// The metrics of a segmented picker as SwiftUI lays them out on the Mac: the height of the control, the room
/// every segment keeps around its title when it can, the extra room the selected one keeps, the width of the
/// separators that flank it, and the size of its titles.
public struct _SegmentedMetrics: Sendable {
    public var height: Double
    public var minimumPadding: Double
    public var selectedPadding: Double
    public var separator: Double
    public var fontSize: Double

    public init(height: Double, minimumPadding: Double, selectedPadding: Double, separator: Double,
                fontSize: Double) {
        self.height = height
        self.minimumPadding = minimumPadding
        self.selectedPadding = selectedPadding
        self.separator = separator
        self.fontSize = fontSize
    }
}

extension ControlSize {
    /// The metrics of a segmented picker of this size, as SwiftUI sets them on the Mac.
    public var segmentedMetrics: _SegmentedMetrics {
        switch self {
        case .mini: _SegmentedMetrics(height: 15, minimumPadding: 8, selectedPadding: 12, separator: 1, fontSize: 9)
        case .small: _SegmentedMetrics(height: 18, minimumPadding: 8, selectedPadding: 12, separator: 1, fontSize: 11)
        case .regular: _SegmentedMetrics(height: 22, minimumPadding: 11, selectedPadding: 15, separator: 2, fontSize: 13)
        case .large, .extraLarge: _SegmentedMetrics(height: 30, minimumPadding: 11, selectedPadding: 15, separator: 2, fontSize: 13)
        }
    }

    /// The width a segmented picker of this size takes when it is free to choose, for the widths of its titles.
    func segmentedIdealWidth(titles: [Double]) -> Double {
        let widest = (titles.max() ?? 0).rounded(.up)
        let (padding, ends, uneven): (Double, Double, Double) = switch self {
        case .mini: (9, 1, 2)
        case .small: (11, 3, 4)
        case .regular: (13, 3, 4)
        case .large, .extraLarge: (13, 15, 10)
        }
        let width = (widest + padding) * Double(titles.count) + ends
        return titles.contains { $0 != titles[0] } ? width - uneven : width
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

/// How the width of a segmented picker is shared out between its segments: equally, unless a title with its
/// padding needs more, which takes its room from the segments with room to spare.
public enum _SegmentedLayout {
    /// The width of every segment inside a picker of `inside` points, whose titles are `textWidths` points wide.
    /// Widths are independent of `selected` so switching segments never shifts any label horizontally.
    public static func segmentWidths(textWidths: [Double], selected: Int, inside: Double,
                                     size: ControlSize) -> [Double] {
        let metrics = size.segmentedMetrics
        let count = textWidths.count
        guard count > 0 else { return [] }
        let quota = max(0, inside / Double(count))
        var widths = Array(repeating: quota, count: count)
        for index in 0..<count {
            let minimum = textWidths[index] + metrics.minimumPadding
            if minimum > quota { widths[index] = minimum }
        }
        widths = widths.map { $0.rounded(.toNearestOrEven) }
        // What is over the room inside comes off the segments with the most spare room over their titles;
        // what is left goes back equally to the segments that stayed at the equal quota.
        let total = widths.reduce(0, +)
        if total > inside {
            var spare = total - inside
            let order = widths.indices
                .sorted { (widths[$0] - textWidths[$0], -$0) > (widths[$1] - textWidths[$1], -$1) }
            for index in order where spare > 0 {
                let take = min(spare, max(0, widths[index] - textWidths[index]))
                widths[index] -= take
                spare -= take
            }
        } else if total < inside {
            let equalIndices = widths.indices.filter { abs(widths[$0] - quota.rounded(.toNearestOrEven)) < 0.5 }
            let targets = equalIndices.isEmpty ? Array(widths.indices) : equalIndices
            let back = (inside - total) / Double(targets.count)
            for index in targets { widths[index] += back }
        }
        return widths
    }
}

/// Lays the tagged options of a segmented picker over the native track the platform draws: every option
/// centered in its own segment, over the raised or filled space the track gives it.
public struct _SegmentedChromeModifier: ViewModifier {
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
                    switch item.content {
                    case .hitRegion(let region)? where region.kind == .option:
                        found.append((region.tag ?? AnyHashable(""), 0, [item]))
                    case .hitRegion(let region)? where region.kind == .hover && !found.isEmpty:
                        found[found.count - 1].items.append(item)
                    case .text(_, _, _, _, _, _, _, _, _)? where !found.isEmpty:
                        var last = found.removeLast()
                        last.textWidth = max(last.textWidth, item.size.width)
                        last.items.append(item)
                        found.append(last)
                    default:
                        break
                    }
                }
                return found
            }
            let node = LayoutEngineBox(
                measure: { proposal in
                    // Measuring the options here would measure them again while the row measures itself.
                    let metrics = environment.value.controlSize.segmentedMetrics
                    let width = proposal.width
                        ?? environment.value.controlSize.segmentedIdealWidth(titles: options().map(\.textWidth))
                    return LayoutSize(width: width, height: metrics.height)
                },
                draw: { frame in
                    let values = environment.value
                    let options = options()
                    let selected = options.firstIndex { $0.tag == values._optionSelection?.selected } ?? 0
                    let widths = _SegmentedLayout.segmentWidths(
                        textWidths: options.map(\.textWidth), selected: selected, inside: frame.width - 4,
                        size: values.controlSize)
                    let control = RenderControl(
                        .segmentedPicker, size: values.controlSize.renderSizeCore,
                        segments: options.count, selectedSegment: selected,
                        segmentWidths: widths).resolved(in: values)
                    var items = [makeItem(frame.origin.x, frame.origin.y, frame.width, frame.height, .control(control))]
                    // Every option over its own segment, its title centered in it.
                    var x = frame.origin.x + 2
                    for (index, option) in options.enumerated() {
                        let width = widths[index]
                        let isRegion = { (item: DisplayListItem) in
                            if case .hitRegion? = item.content { return true } else { return false }
                        }
                        let labelOffset = values.controlSize == .small ? 0.0 : -1.0
                        let pressed = values._optionSelection?.pressed == option.tag
                        if values.isEnabled, pressed || values._optionSelection?.hovered == option.tag {
                            let shade: Double = values.colorScheme == .dark ? 1 : 0
                            items.append(makeItem(x, frame.origin.y, width, frame.height, .roundedRect(
                                cornerRadius: 4, colorRed: shade, colorGreen: shade, colorBlue: shade,
                                colorAlpha: pressed ? 0.14 : 0.07)))
                        }
                        for item in option.items {
                            var placed = makeItem(
                                isRegion(item) ? x : x + (width - item.size.width) / 2 - 0.5,
                                isRegion(item) ? frame.origin.y : frame.origin.y + (frame.height - item.size.height) / 2 + labelOffset,
                                isRegion(item) ? width : item.size.width,
                                isRegion(item) ? frame.height : item.size.height,
                                item.content ?? .fillRect(colorRed: 0, colorGreen: 0, colorBlue: 0, colorAlpha: 0), at: item.identity)
                            placed.allowsHitTesting = item.allowsHitTesting
                            placed.textStyle = item.textStyle
                            // Only the titles of a disabled picker are dimmed, not its track.
                            items += values.isEnabled || isRegion(item) ? [placed] : [placed].faded(by: 0.28)
                        }
                        x += width
                    }
                    return items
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

extension View {
    /// Lays the tagged options inside over the native track of a segmented picker.
    nonisolated public func _segmentedChrome() -> some View {
        modifier(_SegmentedChromeModifier())
    }
}
