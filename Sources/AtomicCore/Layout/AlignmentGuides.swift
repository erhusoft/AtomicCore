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
    private var defaults: [Int: (ViewDimensions) -> Double] = [:]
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

    func defaultValue(_ number: Int) -> ((ViewDimensions) -> Double)? {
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

    var guide: GuideKey { GuideKey(isHorizontal: true, rawValue: rawValue) }
}

extension VerticalAlignment {
    /// A custom alignment whose guide is defined by `id` (`SwiftUI.VerticalAlignment.init(_:)`).
    public init(_ id: any AlignmentID.Type) {
        self.init(rawValue: CustomAlignments.shared.number(for: id))
    }

    var guide: GuideKey { GuideKey(isHorizontal: false, rawValue: rawValue) }
}

/// The size of a view and the alignment guides it sets, as an alignment guide sees them (`SwiftUI.ViewDimensions`).
public struct ViewDimensions: Equatable, @unchecked Sendable {
    public var width: Double
    public var height: Double
    /// The guides the view sets itself, computed from these dimensions.
    var explicitGuides: [GuideKey: (ViewDimensions) -> Double] = [:]

    public init(width: Double = 0, height: Double = 0) {
        self.width = width
        self.height = height
    }

    init(size: LayoutSize, guides: [GuideKey: (ViewDimensions) -> Double]) {
        width = size.width
        height = size.height
        explicitGuides = guides
    }

    public static func == (lhs: ViewDimensions, rhs: ViewDimensions) -> Bool {
        lhs.width == rhs.width && lhs.height == rhs.height && lhs.explicitGuides.keys == rhs.explicitGuides.keys
    }

    /// The value of a guide: the one the view sets, or the alignment's default.
    public subscript(guide: HorizontalAlignment) -> Double {
        self[explicit: guide] ?? defaultValue(guide.guide)
    }

    /// The value of a guide: the one the view sets, or the alignment's default.
    public subscript(guide: VerticalAlignment) -> Double {
        self[explicit: guide] ?? defaultValue(guide.guide)
    }

    /// The value of a guide the view sets itself, or `nil`.
    public subscript(explicit guide: HorizontalAlignment) -> Double? {
        explicitValue(guide.guide)
    }

    /// The value of a guide the view sets itself, or `nil`.
    public subscript(explicit guide: VerticalAlignment) -> Double? {
        explicitValue(guide.guide)
    }

    subscript(key: GuideKey) -> Double {
        explicitValue(key) ?? defaultValue(key)
    }

    private func explicitValue(_ key: GuideKey) -> Double? {
        guard let compute = explicitGuides[key] else { return nil }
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
        ViewDimensions(size: size, guides: alignmentGuides)
    }

    /// Sets on this node the guides `child` sets, moved to where the child is placed: `region` gives the child's rect
    /// inside this node for a size of this node.
    func forwardGuides(of child: LayoutEngineBox, region: @escaping (LayoutSize) -> LayoutRect) {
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
public struct _AlignmentWritingModifier: ViewModifier, @unchecked Sendable {
    let key: GuideKey
    let computeValue: (ViewDimensions) -> Double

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
        wrapNode(&outputs, owner: inputs.owner) { child in
            let node = child.redrawing { child.items(in: $0) }
            node.alignmentGuides = child.alignmentGuides
            node.alignmentGuides[value.value.key] = value.value.computeValue
            return node
        }
        return outputs
    }
}

extension View {
    /// Sets where the view's `g` guide is, so that a stack aligns it there (`SwiftUI.View.alignmentGuide(_:computeValue:)`).
    nonisolated public func alignmentGuide(
        _ g: HorizontalAlignment,
        computeValue: @escaping (ViewDimensions) -> Double
    ) -> some View {
        modifier(_AlignmentWritingModifier(key: g.guide, computeValue: computeValue))
    }

    /// Sets where the view's `g` guide is, so that a stack aligns it there (`SwiftUI.View.alignmentGuide(_:computeValue:)`).
    nonisolated public func alignmentGuide(
        _ g: VerticalAlignment,
        computeValue: @escaping (ViewDimensions) -> Double
    ) -> some View {
        modifier(_AlignmentWritingModifier(key: g.guide, computeValue: computeValue))
    }
}
