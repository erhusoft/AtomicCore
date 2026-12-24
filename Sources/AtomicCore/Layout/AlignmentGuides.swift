import AtomicGraph
import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif os(Windows)
import WinSDK
#endif

/// One alignment guide: an axis and the alignment's number on it.
struct GuideKey: Hashable, Sendable {
    var isHorizontal: Bool
    var rawValue: Int

    /// Standard geometric box guides (`.leading`, `.center`, `.trailing`, `.top`, `.bottom`) that belong to a view's
    /// own bounding box rather than being synthesized implicitly by stacks or forwarded across frames/scroll viewports.
    var isStandardGeometric: Bool {
        if isHorizontal {
            return rawValue == HorizontalAlignment.leading.rawValue
                || rawValue == HorizontalAlignment.center.rawValue
                || rawValue == HorizontalAlignment.trailing.rawValue
        } else {
            return rawValue == VerticalAlignment.top.rawValue
                || rawValue == VerticalAlignment.center.rawValue
                || rawValue == VerticalAlignment.bottom.rawValue
        }
    }
}

/// The custom alignments in use, each with the number its alignment carries and its default value.
private final class CustomAlignments: @unchecked Sendable {
    static let shared = CustomAlignments()

    private let lock = NSLock()
    private var numbers: [ObjectIdentifier: Int] = [:]
    private var defaults: [Int: (ViewDimensions) -> CGFloat] = [:]
    /// The first number of a custom alignment; the built-in ones are below it.
    private var next = 1_000

    func number(for id: any AlignmentID.Type) -> Int {
        lock.lock()
        defer { lock.unlock() }
        if let number = numbers[ObjectIdentifier(id)] { return number }
        let number = next
        next += 1
        numbers[ObjectIdentifier(id)] = number
        defaults[number] = { id.defaultValue(in: $0) }
        return number
    }

    func defaultValue(_ number: Int) -> ((ViewDimensions) -> CGFloat)? {
        lock.lock()
        defer { lock.unlock() }
        return defaults[number]
    }
}

extension HorizontalAlignment {
    /// A custom alignment whose guide is defined by `id` (`SwiftUI.HorizontalAlignment.init(_:)`).
    public init(_ id: any AlignmentID.Type) {
        self.init(rawValue: CustomAlignments.shared.number(for: id))
    }

    /// One value for the guides of several views, as a container has for those in it: `nil` for the sides and the middle
    /// of a view, which a container has its own.
    public func combineExplicit<S: Sequence>(_ values: S) -> CGFloat? where S.Element == CGFloat? {
        LayoutEngineBox.combined(guide, values.compactMap { $0.map { Double($0) } }).map { CGFloat($0) }
    }

    var guide: GuideKey { GuideKey(isHorizontal: true, rawValue: rawValue) }
}

extension VerticalAlignment {
    /// A custom alignment whose guide is defined by `id` (`SwiftUI.VerticalAlignment.init(_:)`).
    public init(_ id: any AlignmentID.Type) {
        self.init(rawValue: CustomAlignments.shared.number(for: id))
    }

    /// One value for the guides of several views, as a container has for those in it: that of the first or the last line
    /// for the ones of a text, and `nil` for the sides and the middle of a view, which a container has its own.
    public func combineExplicit<S: Sequence>(_ values: S) -> CGFloat? where S.Element == CGFloat? {
        LayoutEngineBox.combined(guide, values.compactMap { $0.map { Double($0) } }).map { CGFloat($0) }
    }

    var guide: GuideKey { GuideKey(isHorizontal: false, rawValue: rawValue) }
}

/// The size of a view and the alignment guides it sets, as an alignment guide sees them (`SwiftUI.ViewDimensions`).
public struct ViewDimensions: Equatable, @unchecked Sendable {
    public var width: CGFloat
    public var height: CGFloat
    /// The guides the view sets itself, computed from these dimensions.
    var explicitGuides: [GuideKey: (ViewDimensions) -> CGFloat] = [:]
    /// The guides that come from what the view holds, such as the baseline of a text inside a stack.
    var mergedGuides: ((GuideKey, LayoutSize) -> Double?)?

    public init(width: Double = 0, height: Double = 0) {
        self.width = width
        self.height = height
    }

    init(size: LayoutSize, guides: [GuideKey: (ViewDimensions) -> CGFloat],
         merged: ((GuideKey, LayoutSize) -> Double?)? = nil) {
        width = size.width
        height = size.height
        explicitGuides = guides
        mergedGuides = merged
    }

    public static func == (lhs: ViewDimensions, rhs: ViewDimensions) -> Bool {
        lhs.width == rhs.width && lhs.height == rhs.height && lhs.explicitGuides.keys == rhs.explicitGuides.keys
    }

    /// The value of a guide: the one the view sets, or the alignment's default.
    public subscript(guide: HorizontalAlignment) -> CGFloat {
        self[explicit: guide] ?? defaultValue(guide.guide)
    }

    /// The value of a guide: the one the view sets, or the alignment's default.
    public subscript(guide: VerticalAlignment) -> CGFloat {
        self[explicit: guide] ?? defaultValue(guide.guide)
    }

    /// The value of a guide the view sets itself, or `nil`.
    public subscript(explicit guide: HorizontalAlignment) -> CGFloat? {
        explicitValue(guide.guide).map { CGFloat($0) }
    }

    /// The value of a guide the view sets itself, or `nil`.
    public subscript(explicit guide: VerticalAlignment) -> CGFloat? {
        explicitValue(guide.guide).map { CGFloat($0) }
    }

    subscript(key: GuideKey) -> Double {
        explicitValue(key) ?? defaultValue(key)
    }

    func explicitValue(_ key: GuideKey) -> Double? {
        guard let compute = explicitGuides[key] else {
            return key.isStandardGeometric ? nil : mergedGuides?(key, LayoutSize(width: width, height: height))
        }
        // The guide sees the dimensions without itself, so that it can read the default it replaces.
        var plain = self
        plain.explicitGuides[key] = nil
        return compute(plain)
    }

    private func defaultValue(_ key: GuideKey) -> Double {
        if key.isHorizontal {
            switch key.rawValue {
            case HorizontalAlignment.leading.rawValue: return 0
            case HorizontalAlignment.trailing.rawValue: return width
            case HorizontalAlignment.center.rawValue: return width / 2
            default: break
            }
        } else {
            switch key.rawValue {
            case VerticalAlignment.top.rawValue: return 0
            case VerticalAlignment.bottom.rawValue: return height
            case VerticalAlignment.center.rawValue: return height / 2
            // A view without text has its baselines at its bottom.
            case VerticalAlignment.firstTextBaseline.rawValue, VerticalAlignment.lastTextBaseline.rawValue:
                return height
            default: break
            }
        }
        if let custom = CustomAlignments.shared.defaultValue(key.rawValue) { return custom(self) }
        return key.isHorizontal ? width / 2 : height / 2
    }
}

extension LayoutEngineBox {
    /// The dimensions of the node at `size`, with the guides it sets.
    func dimensions(_ size: LayoutSize) -> ViewDimensions {
        ViewDimensions(size: size, guides: alignmentGuides, merged: mergedGuides)
    }

    /// Where a guide that is not an edge or the center of a container is: the first baseline is the highest one of
    /// its `children`, as the middle of the first capital letters is, the last one the lowest, and any other guide the average of those that set it.
    static func merged(_ key: GuideKey, of children: [LayoutEngineBox], in rects: [LayoutRect]) -> Double? {
        var values: [Double] = []
        for (child, rect) in zip(children, rects) {
            guard let value = child.dimensions(rect.size).explicitValue(key) else { continue }
            values.append(value + (key.isHorizontal ? rect.origin.x : rect.origin.y))
        }
        return values.isEmpty ? nil : average(key, values)
    }

    /// One value for the guides of several views. The sides and the middle of a view have none.
    static func combined(_ key: GuideKey, _ values: [Double]) -> Double? {
        values.isEmpty || key.isStandardGeometric ? nil : average(key, values)
    }

    private static func average(_ key: GuideKey, _ values: [Double]) -> Double? {
        switch key {
        case VerticalAlignment.firstTextBaseline.guide, VerticalAlignment._capitalCenter.guide: return values.min()
        case VerticalAlignment.lastTextBaseline.guide: return values.max()
        default: return values.reduce(0, +) / Double(values.count)
        }
    }

    /// Where the first and the last line of text of the node are, from its top, when there is text in it.
    @_spi(Host) public func _baselines(in size: LayoutSize) -> (first: Double?, last: Double?) {
        let dimensions = dimensions(size)
        return (dimensions.explicitValue(VerticalAlignment.firstTextBaseline.guide),
                dimensions.explicitValue(VerticalAlignment.lastTextBaseline.guide))
    }

    /// Puts the baseline where that of a text that starts `top` points below the top of the node is.
    func setBaseline(top: Double, of text: Text, in values: EnvironmentValues) {
        let measurer = values.textMeasurer
        let baseline = { (_: ViewDimensions) -> CGFloat in
            top + TextBaselines.of(text, size: text.sizeThatFits(proposal: .unspecified, measurer: measurer),
                                   measurer: measurer).first
        }
        alignmentGuides[VerticalAlignment.firstTextBaseline.guide] = baseline
        alignmentGuides[VerticalAlignment.lastTextBaseline.guide] = baseline
    }

    /// Sets on this node the guides `child` sets, moved to where the child is placed: `region` gives the child's rect
    /// inside this node for a size of this node.
    func forwardGuides(of child: LayoutEngineBox, region: @escaping (LayoutSize) -> LayoutRect) {
        if let merged = child.mergedGuides {
            mergedGuides = { key, size in
                let rect = region(size)
                return merged(key, rect.size).map { $0 + (key.isHorizontal ? rect.origin.x : rect.origin.y) }
            }
        }
        for key in child.alignmentGuides.keys {
            if blocksStandardGuides && key.isStandardGeometric { continue }
            alignmentGuides[key] = { dimensions in
                let rect = region(LayoutSize(width: dimensions.width, height: dimensions.height))
                return (key.isHorizontal ? rect.origin.x : rect.origin.y) + child.dimensions(rect.size)[key]
            }
        }
    }
}

/// Sets an alignment guide of a view (`SwiftUI._AlignmentWritingModifier`).
public struct _AlignmentWritingModifier: _RemoveGlobalActorIsolation, ViewModifier, @unchecked Sendable {
    let key: GuideKey
    let computeValue: (ViewDimensions) -> CGFloat

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_AlignmentWritingModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let node = child.redrawing { child.items(in: $0) }
            node.alignmentGuides = child.alignmentGuides
            // It is told where the guides are without it, the one it changes among them.
            let compute = value.value.computeValue
            node.alignmentGuides[value.value.key] = { compute(child.dimensions(LayoutSize(width: $0.width, height: $0.height))) }
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Sets where the view's `g` guide is, so that a stack aligns it there (`SwiftUI.View.alignmentGuide(_:computeValue:)`).
    nonisolated public func alignmentGuide(
        _ g: HorizontalAlignment,
        computeValue: @escaping (ViewDimensions) -> CGFloat
    ) -> some View {
        modifier(_AlignmentWritingModifier(key: g.guide, computeValue: computeValue))
    }

    /// Sets where the view's `g` guide is, so that a stack aligns it there (`SwiftUI.View.alignmentGuide(_:computeValue:)`).
    nonisolated public func alignmentGuide(
        _ g: VerticalAlignment,
        computeValue: @escaping (ViewDimensions) -> CGFloat
    ) -> some View {
        modifier(_AlignmentWritingModifier(key: g.guide, computeValue: computeValue))
    }
}
