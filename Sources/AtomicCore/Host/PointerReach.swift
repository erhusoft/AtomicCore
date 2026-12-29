import struct AtomicGraphics.CGPoint

/// What a press at a point reaches, or the pointer that is over it.
///
/// As in SwiftUI, it goes to what is drawn in front at the point, whether that does something with it or not. Only what is
/// around that hears it, or what is in front of it: what is behind does not.
struct PointerReach {
    /// Something drawn at the point.
    private struct Drawing {
        /// Its place in the list, and its view.
        var index: Int
        var identity: UInt32
        var isPlatformView: Bool
        /// The places of the regions around it, from the outermost in.
        var regions: [Int]
        /// The opacities around it, with where each begins.
        var fades: [PointerSpace.Fade]
        /// Whether it stands for what is around it, which takes the pointer in its place.
        var isAround = false

        /// How much it is seen next to `other`, from the views where they part to the first one that hears the pointer.
        func opacity(nextTo other: Drawing) -> Double {
            let first = regions.first { !other.regions.contains($0) } ?? .max
            return fades.lazy.filter { fade in fade.index < first && !other.fades.contains { $0.index == fade.index } }
                .map(\.opacity).min() ?? 1
        }

        /// Whether something hears the pointer on it that does not on `other`.
        func isHeard(apartFrom other: Drawing) -> Bool { isPlatformView || regions.contains { !other.regions.contains($0) } }
    }

    /// What is in front at the point, if there is anything.
    private let front: Drawing?
    private let point: LayoutPoint

    init(at point: LayoutPoint, in items: [DisplayListItem], isHovering: Bool = false) {
        self.point = point
        var drawings: [Drawing] = []
        // The regions that have begun, and where those that have ended did.
        var open: [(id: UInt64, start: Int, hears: Bool)] = [], ends: [Int: Int] = [:]
        // The content shapes around what is drawn, and whether the point is in each: outside of them nothing is there.
        var shapes: [(id: UInt64, isInside: Bool)] = []
        // The disabled views that the pointer goes through.
        var through: [UInt64] = []
        walk(items) { index, item, space in
            let kind = item.contentKind
            if kind == .hitRegion, case .hitRegion(let region)? = item.content {
                func isThere() -> Bool { PlacedRegion(item: item, region: region, space: space, index: index).contains(point) }
                if isHovering, region.letsPointerThrough {
                    through.append(region.id)
                    return
                }
                if region.kind == .scopeEnd, through.last == region.id {
                    through.removeLast()
                    return
                }
                switch region.kind {
                case .contentShape:
                    shapes.append((region.id, isThere()))
                case .scopeEnd:
                    if shapes.last?.id == region.id {
                        shapes.removeLast()
                    } else if let last = open.lastIndex(where: { $0.id == region.id }) {
                        ends[open[last].start] = index
                        open.removeSubrange(last...)
                    }
                    return
                // A scroll view is there also where its content does not reach.
                case .scroll where region.wheel != nil:
                    guard isThere() else { return }
                default:
                    guard region.isClosed else { return }
                    let isHover = region.kind == .hover
                    open.append((region.id, index, !isHover || isHovering))
                    // A control is there in all of its frame, and so is what follows the pointer.
                    guard isHover ? isHovering : region.takesPresses || region.kind == .disabled, !region.needsContent, isThere()
                    else { return }
                }
            } else {
                guard through.isEmpty, item.allowsHitTesting, !space.isHidden, shapes.allSatisfy(\.isInside) else { return }
                switch kind {
                case .frameBoundedDrawn:
                    let local = space.fromDrawing.projected(point)
                    guard LayoutRect(origin: item.frame, size: item.size).holds(local), item.isDrawn(at: local) else { return }
                case .platformView:
                    guard LayoutRect(origin: item.frame, size: item.size).holds(space.fromDrawing.projected(point)) else { return }
                case .strokeOrPath:
                    guard item.isDrawn(at: space.fromDrawing.projected(point)) else { return }
                default:
                    return
                }
            }
            guard through.isEmpty, item.allowsHitTesting, !space.isHidden, shapes.allSatisfy(\.isInside), space.letsThrough(point)
            else { return }
            drawings.append(Drawing(index: index, identity: item.identity, isPlatformView: kind == .platformView,
                                    regions: open.filter(\.hears).map(\.start), fades: isHovering ? [] : space.fades))
        }
        for index in drawings.indices {
            // Those without an end have nothing inside.
            let place = drawings[index].index
            drawings[index].regions.removeAll { start in ends[start].map { $0 < place } ?? (start != place) }
        }
        front = Self.front(of: drawings)
    }

    /// What takes the pointer of what is drawn at a point, given back to front [O: OpenSwiftUI, `HitTestBindingModifier`].
    /// What is seen more than half hides what is behind it. Of the rest, each scores its opacity, sixteen times over when
    /// it hears the pointer, and the best takes it only if it scores a fifth more than the next one. Otherwise it goes to
    /// what is around both.
    private static func front(of drawings: [Drawing]) -> Drawing? {
        var seen: [Drawing] = []
        for next in drawings.reversed() where !seen.contains(where: { $0.opacity(nextTo: next) > 0.5 }) { seen.append(next) }
        guard seen.count > 1 else { return seen.first }
        func score(_ index: Int) -> Double {
            let drawing = seen[index], other = seen[index == 0 ? 1 : 0]
            return (drawing.isHeard(apartFrom: other) ? 16 : 1) * drawing.opacity(nextTo: other)
        }
        var best: Int?, bestScore = 0.0, nextScore = 0.0, runnerUp: Int?
        for index in seen.indices {
            let score = score(index)
            guard nextScore < score else { continue }
            if bestScore >= score {
                nextScore = score
                runnerUp = index
            } else {
                nextScore = bestScore
                runnerUp = best
                bestScore = score
                best = index
            }
        }
        guard let best else { return nil }
        // Scores are of one point of 24 against a least of 8.
        if bestScore >= max(nextScore * 1.2, 1.0 / 3) { return seen[best] }
        var around = seen[best]
        around.regions = runnerUp.map { other in around.regions.filter(seen[other].regions.contains) } ?? []
        around.isAround = true
        return around
    }

    /// Whether the press reaches `placed`, which has the point in it.
    func reaches(_ placed: PlacedRegion) -> Bool {
        guard let front, placed.visible(point) else { return false }
        if let end = placed.end, placed.index < front.index, front.index < end {
            return !front.isAround || front.regions.contains(placed.index)
        }
        // Some controls draw themselves beside their region, as the same view.
        return !front.isAround && !placed.region.needsContent && (placed.index == front.index || placed.item.identity == front.identity)
    }

    /// Whether the item at `index` is what is in front.
    func isInFront(_ index: Int) -> Bool { front?.isAround == false && front?.index == index }
}

private extension DisplayListItem {
    /// Whether the item is something to see at `point`, in the coordinates it was laid out in: a shape inside of its outline,
    /// and a text, an image or a canvas anywhere in its frame. A clear color is not there.
    func isDrawn(at point: LayoutPoint) -> Bool {
        let frame = LayoutRect(origin: frame, size: size)
        func isIn(_ path: Path, _ alpha: Double, line: StrokeStyle? = nil) -> Bool {
            guard alpha > 0 || foregroundGradient != nil else { return false }
            let point = AtomicGraphics.CGPoint(x: point.x, y: point.y)
            guard let line else {
                guard frame.holds(LayoutPoint(x: point.x, y: point.y)) else { return false }
                return path.graphicsPath.contains(point, evenOdd: isEOFilled)
            }
            // Far from it there is no need to know its outline.
            let bounds = path.boundingRect.insetBy(dx: -line.lineWidth * 5, dy: -line.lineWidth * 5)
            guard bounds.holds(LayoutPoint(x: point.x, y: point.y)) else { return false }
            #if canImport(CoreGraphics)
            return path.strokedPath(line).graphicsPath.contains(point, evenOdd: false)
            #else
            return true
            #endif
        }
        func line(_ width: Double) -> StrokeStyle { strokeStyle ?? StrokeStyle(lineWidth: width) }
        func rounded(_ radius: Double) -> Path { Path(roundedRect: frame, cornerRadius: radius) }
        func isOnRectStroke(_ alpha: Double, _ width: Double) -> Bool {
            guard alpha > 0 || foregroundGradient != nil else { return false }
            let half = max(line(width).lineWidth / 2, 0.5)
            guard frame.insetBy(dx: -half, dy: -half).holds(point) else { return false }
            let inner = frame.insetBy(dx: half, dy: half)
            return inner.width <= 0 || inner.height <= 0 || !inner.holds(point)
        }
        switch content {
        case .fillRect(_, _, _, let alpha)?: return (alpha > 0 || foregroundGradient != nil) && frame.holds(point)
        case .strokeRect(_, _, _, let alpha, let width)?:
            #if canImport(CoreGraphics)
            return isIn(Path(frame), alpha, line: line(width))
            #else
            return isOnRectStroke(alpha, width)
            #endif
        case .roundedRect(let radius, _, _, _, let alpha)?:
            guard frame.holds(point) else { return false }
            return isIn(rounded(radius), alpha)
        case .strokeRoundedRect(let radius, _, _, _, let alpha, let width)?:
            #if canImport(CoreGraphics)
            return isIn(rounded(radius), alpha, line: line(width))
            #else
            return isOnRectStroke(alpha, width)
            #endif
        case .ellipse(_, _, _, let alpha)?:
            guard frame.holds(point) else { return false }
            return isIn(Path(ellipseIn: frame), alpha)
        case .strokeEllipse(_, _, _, let alpha, let width)?: return isIn(Path(ellipseIn: frame), alpha, line: line(width))
        case .capsule(_, _, _, let alpha)?:
            guard frame.holds(point) else { return false }
            return isIn(rounded(min(frame.width, frame.height) / 2), alpha)
        case .path(_, _, _, _, let alpha, let isStroke, let width, let elements)?:
            let resolvedElements: [Path.Segment]
            let hitFrame: LayoutRect
            if elements.isEmpty, let deferred = deferredPath {
                let resolved = deferred.resolve()
                resolvedElements = resolved.elements
                let dx = frame.origin.x - self.frame.x
                let dy = frame.origin.y - self.frame.y
                hitFrame = LayoutRect(x: resolved.frame.origin.x + dx, y: resolved.frame.origin.y + dy,
                                      width: resolved.frame.width, height: resolved.frame.height)
            } else {
                resolvedElements = elements
                hitFrame = frame
            }
            if !isStroke && !hitFrame.holds(point) { return false }
            let path = Path(resolvedElements), corner = path.boundingRect.origin
            return isIn(path.offsetBy(dx: hitFrame.minX - corner.x, dy: hitFrame.minY - corner.y), alpha, line: isStroke ? line(width) : nil)
        case .text?, .glyphs?, .image?, .symbol?, .encodedImage?, .linearGradient?, .radialGradient?, .conicGradient?, .shaderPaint?, .control?,
             .platformView?, .picture?:
            return frame.holds(point)
        default: return false
        }
    }
}
