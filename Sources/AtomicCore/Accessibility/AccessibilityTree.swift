import AtomicGraph
import AtomicRender

/// An element that assistive technologies are given.
@_spi(Host) public struct _AccessibilityNode {
    /// Stays the same while the view it is for does.
    @_spi(Host) public var identity: UInt32
    /// Where it is, in the coordinates of the drawing.
    @_spi(Host) public var frame: LayoutRect
    @_spi(Host) public var label = ""
    @_spi(Host) public var details = _AccessibilityDetails()
    @_spi(Host) public var children: [_AccessibilityNode] = []
    /// The view of the platform it stands for, which tells about itself.
    @_spi(Host) public var platformView: PlatformViewHandle?

    @_spi(Host) public var role: _AccessibilityRole { details.role ?? .unknown }

    /// What a person hears of it.
    @_spi(Host) public var spoken: String { label.isEmpty ? details.value ?? "" : label }

    fileprivate var isModal: Bool { details.traits.subtracting(details.removedTraits).contains(.isModal) }

    var withDescendants: [_AccessibilityNode] { [self] + children.flatMap(\.withDescendants) }

    /// Several elements as one: it says what the texts among them say, and is and does what the first control does. What
    /// the others do can be asked for by their names.
    static func merged(_ nodes: [_AccessibilityNode], identity: UInt32, frame: LayoutRect) -> _AccessibilityNode {
        let all = nodes.flatMap(\.withDescendants)
        let main = all.firstIndex { $0.role.isControl }
        let texts = all.filter { !$0.role.isControl && $0.role != .image && !$0.label.isEmpty }
        let images = all.filter { $0.role == .image }
        let speaking = !texts.isEmpty ? texts : main.map { [all[$0]] } ?? images
        var node = _AccessibilityNode(identity: identity, frame: frame)
        node.label = speaking.map(\.label).filter { !$0.isEmpty }.joined(separator: ", ")
        if let main {
            node.details = all[main].details
        } else {
            node.details.role = texts.contains { $0.role == .heading } ? .heading : !texts.isEmpty ? .staticText
                : images.isEmpty ? .unknown : .image
        }
        node.details.actions = main.map { all[$0].details.actions.filter { $0.kind == .press } } ?? []
        node.details.identifier = nil
        node.details.links = []
        for (index, other) in all.enumerated() {
            if index != main {
                node.details.value = node.details.value ?? other.details.value
                node.details.hint = node.details.hint ?? other.details.hint
                node.details.headingLevel = node.details.headingLevel ?? other.details.headingLevel
                node.details.traits.formUnion(other.details.traits)
                node.details.customContent += other.details.customContent
            }
            if index != main || !texts.isEmpty, !other.label.isEmpty,
               let press = other.details.actions.last(where: { $0.kind == .press }) {
                node.details.actions.append(_AccessibilityAction(name: other.label, handler: press.handler))
            }
            node.details.actions += other.details.actions.filter { $0.kind != .press }
        }
        return node
    }
}

/// The elements that a display list has, in the order they are read.
@_spi(Host) public struct _AccessibilityTree {
    @_spi(Host) public private(set) var nodes: [_AccessibilityNode] = []
    /// Where the views with an identifier are.
    private var targets: [(id: AnyHashable, frame: LayoutRect)] = []

    /// - Parameter symbolLabel: What a symbol is called, given its name.
    @_spi(Host) public init(_ items: [DisplayListItem], symbolLabel: @escaping (String) -> String? = { _ in nil }) {
        var reader = Reader(items: items, open: [Reader.Space()], symbolLabel: symbolLabel)
        nodes = reader.nodes(isInside: false)
        targets = reader.targets
        // Nothing around something modal can be reached.
        if let modal = Self.last(in: nodes, where: \.isModal) { nodes = [modal] }
    }

    /// The first element of the view that `id` is given to.
    @_spi(Host) public func node(withID id: AnyHashable) -> _AccessibilityNode? {
        guard let frame = targets.first(where: { $0.id == id })?.frame else { return nil }
        let place = frame.insetBy(dx: -0.5, dy: -0.5)
        return Self.first(in: nodes) { place.contains($0.frame) }
    }

    /// The first of `nodes` and what is in them that `matches`, each one before what is in it.
    private static func first(in nodes: [_AccessibilityNode], where matches: (_AccessibilityNode) -> Bool) -> _AccessibilityNode? {
        for node in nodes {
            if matches(node) { return node }
            if let inside = first(in: node.children, where: matches) { return inside }
        }
        return nil
    }

    /// The last one in the same order.
    private static func last(in nodes: [_AccessibilityNode], where matches: (_AccessibilityNode) -> Bool) -> _AccessibilityNode? {
        for node in nodes.reversed() {
            if let inside = last(in: node.children, where: matches) { return inside }
            if matches(node) { return node }
        }
        return nil
    }

    private struct Reader {
        /// What the effects around do to what is inside. What they cut out is there to be read all the same.
        struct Space {
            var isHidden = false
            /// Takes what is inside to the drawing.
            var toDrawing: ProjectionTransform?

            func placed(_ rect: LayoutRect) -> LayoutRect {
                guard let toDrawing else { return rect }
                let corners = [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.minX, rect.maxY), (rect.maxX, rect.maxY)]
                    .map { toDrawing.projected(LayoutPoint(x: $0.0, y: $0.1)) }
                let xs = corners.map(\.x), ys = corners.map(\.y)
                return LayoutRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            }

            /// Where `rect` is, or `nil` when nothing in it is seen.
            func visible(_ rect: LayoutRect) -> LayoutRect? { isHidden ? nil : placed(rect) }
        }

        let items: [DisplayListItem]
        var open: [Space]
        let symbolLabel: (String) -> String?
        var index = 0
        var targets: [(id: AnyHashable, frame: LayoutRect)] = []

        init(items: [DisplayListItem], open: [Space], symbolLabel: @escaping (String) -> String?) {
            self.items = items
            self.open = open
            self.symbolLabel = symbolLabel
        }

        mutating func nodes(isInside: Bool) -> [_AccessibilityNode] {
            var result: [_AccessibilityNode] = []
            let depth = open.count
            loop: while index < items.count {
                let item = items[index]
                index += 1
                let rect = LayoutRect(origin: item.frame, size: item.size)
                var space = open[open.count - 1]
                switch item.content {
                case .accessibility(let scope)?:
                    let frame = space.visible(rect)
                    var inside = nodes(isInside: true)
                    if let others = scope.others, !space.isHidden {
                        var reader = Reader(items: others(rect), open: [space], symbolLabel: symbolLabel)
                        let made = reader.nodes(isInside: false)
                        if scope.children == .contained {
                            // The view is a group with what it says of itself, and the others in it.
                            var group = _AccessibilityNode.merged(inside.count == 1 ? inside : [], identity: scope.identity,
                                                                  frame: space.placed(rect))
                            group.details.role = .group
                            group.children = made
                            result.append(group)
                            continue
                        }
                        inside = made
                    }
                    if !space.isHidden { result += scope.applied(to: inside, frame: frame, placed: space.placed(rect)) }
                    continue
                case .accessibilityEnd?:
                    guard isInside else { continue }
                    break loop
                case .text(let text, _, _, _, _, _, _, _, _)?:
                    guard let frame = space.visible(rect), !frame.isEmpty else { continue }
                    let label = item.accessibilityLabel ?? reading(text, of: item)
                    guard !label.isEmpty else { continue }
                    if let last = result.last, last.identity == item.identity, last.role == .staticText {
                        result[result.count - 1].label += " " + label
                        result[result.count - 1].frame = last.frame.union(frame)
                    } else {
                        var node = leaf(item, frame, .staticText, label)
                        if let said = item.textAccessibility {
                            node.details.headingLevel = said.headingLevel
                            node.details.textContentType = said.contentType
                        }
                        result.append(node)
                    }
                    continue
                case .image(let name, _, _)?:
                    add(item, name, to: &result, rect, space)
                    continue
                case .symbol(let name, _, _, _, _, _, _)?:
                    add(item, symbolLabel(name) ?? name, identifier: name, to: &result, rect, space)
                    continue
                case .encodedImage?:
                    add(item, "", to: &result, rect, space)
                    continue
                case .platformView(let handle)?:
                    guard let frame = space.visible(rect) else { continue }
                    var node = _AccessibilityNode(identity: item.identity, frame: frame)
                    node.platformView = handle
                    result.append(node)
                    continue
                case .hitRegion(let region)?:
                    if region.kind == .scrollTarget, let id = region.tag { targets.append((id, space.placed(rect))) }
                    continue
                case .beginOpacity(let opacity)?:
                    space.isHidden = space.isHidden || opacity < 0.01
                case .beginTransform(let transform)?:
                    let matrix = transform.matrix(origin: item.frame, size: item.size)
                    space.toDrawing = space.toDrawing.map { matrix.concatenating($0) } ?? matrix
                case .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginScale?, .beginAnimation?, .beginTransition?:
                    break
                case .endEffect?:
                    if open.count > depth { open.removeLast() }
                    continue
                default:
                    continue
                }
                open.append(space)
            }
            open.removeLast(open.count - depth)
            return result.inReadingOrder
        }

        /// The text of `item` with the names of the images that are in it.
        private func reading(_ text: String, of item: DisplayListItem) -> String {
            guard text.contains("\u{FFFC}") else { return text }
            var names = item.textStyle.runs.compactMap(\.image).map { image in
                if case let .systemSymbol(name, _, _, _) = image.source { symbolLabel(name) ?? name } else { "" }
            }[...]
            return text.split(separator: "\u{FFFC}", omittingEmptySubsequences: false)
                .reduce(into: String?.none) { read, part in read = read.map { $0 + (names.popFirst() ?? "") + part } ?? String(part) } ?? ""
        }

        private func leaf(_ item: DisplayListItem, _ frame: LayoutRect, _ role: _AccessibilityRole, _ label: String) -> _AccessibilityNode {
            var node = _AccessibilityNode(identity: item.identity, frame: frame, label: label)
            node.details.role = role
            return node
        }

        /// An image is read by its name unless it only decorates, which an empty label says.
        private func add(_ item: DisplayListItem, _ name: String, identifier: String? = nil,
                         to result: inout [_AccessibilityNode], _ rect: LayoutRect, _ space: Space) {
            let label = item.accessibilityLabel ?? name
            guard !label.isEmpty, let frame = space.visible(rect), !frame.isEmpty else { return }
            var node = leaf(item, frame, .image, label)
            node.details.identifier = identifier
            result.append(node)
        }
    }
}

private extension [_AccessibilityNode] {
    /// The ones with a higher priority go before.
    var inReadingOrder: [_AccessibilityNode] {
        guard contains(where: { $0.details.sortPriority ?? 0 != 0 }) else { return self }
        return enumerated().sorted { a, b in
            let (first, second) = (a.element.details.sortPriority ?? 0, b.element.details.sortPriority ?? 0)
            return first != second ? first > second : a.offset < b.offset
        }.map(\.element)
    }
}

private extension _AccessibilityScope {
    /// The elements of a view, which has `inside` in it, with what this says of them.
    func applied(to inside: [_AccessibilityNode], frame: LayoutRect?, placed: LayoutRect) -> [_AccessibilityNode] {
        if isHidden { return [] }
        var nodes: [_AccessibilityNode]
        func own(_ role: _AccessibilityRole) -> _AccessibilityNode {
            var node = _AccessibilityNode(identity: identity, frame: frame ?? placed)
            node.details.role = role
            return node
        }
        switch children {
        case .separate:
            if !inside.isEmpty {
                nodes = inside
            } else if frame != nil, label != nil || moreActions != nil || details.isWorthAnElement {
                nodes = [own(.unknown)]
            } else {
                return []
            }
        case .combined:
            guard !inside.isEmpty || (frame != nil && details.role != nil) else { return [] }
            nodes = [.merged(inside, identity: identity, frame: frame ?? placed)]
        case .replaced:
            guard frame != nil else { return [] }
            nodes = [own(.unknown)]
        case .contained:
            guard frame != nil || !inside.isEmpty else { return [] }
            var node = own(.group)
            node.children = inside
            nodes = [node]
        }
        var details = details
        if let moreActions { details.actions += moreActions() }
        for index in nodes.indices {
            switch label {
            case .text(let text)?: nodes[index].label = text
            case .made(let make)?: nodes[index].label = make(nodes[index].label)
            case nil: break
            }
            nodes[index].details = details.applied(over: nodes[index].details)
        }
        return nodes
    }
}
