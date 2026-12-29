import Foundation
import enum AtomicGraphics.CGLineCap
import enum AtomicGraphics.CGLineJoin
import AtomicRender

// Shared conversion only. Native executors are selected by the platform host, not by Core.
public enum DisplayListConversionError: Error, Equatable {
    case unbalancedEffects
    case incompleteGradient
}

extension Path {
    /// Converts all path elements, including quadratic and cubic control points, without flattening curves.
    public func renderPath(offsetX: Double = 0, offsetY: Double = 0) -> RenderPath {
        func point(_ p: LayoutPoint) -> RenderPoint { .init(x: p.x + offsetX, y: p.y + offsetY) }
        return RenderPath(elements: elements.map {
            switch $0 {
            case let .move(to: p): .move(point(p))
            case let .line(to: p): .line(point(p))
            case let .quadCurve(to: p, control: c): .quad(control: point(c), end: point(p))
            case let .curve(to: p, control1: c1, control2: c2): .cubic(control1: point(c1), control2: point(c2), end: point(p))
            case .closeSubpath: .close
            }
        })
    }
}

private func renderCap(_ cap: AtomicGraphics.CGLineCap) -> RenderStroke.LineCap {
    switch cap {
    case .round: .round
    case .square: .square
    case .butt: .butt
    }
}

private func renderJoin(_ join: AtomicGraphics.CGLineJoin) -> RenderStroke.LineJoin {
    switch join {
    case .round: .round
    case .bevel: .bevel
    case .miter: .miter
    }
}

extension DisplayList {
    /// Converts an already evaluated/presented list. Events and lifecycle callbacks remain owned by Core.
    /// Call this again for each presented frame; Core's identity/version equality is not a render cache key.
    ///
    /// With a `pixelScale`, the pixels per point of the target, each edge of what an item draws goes to the nearest
    /// pixel, as SwiftUI places views on whole pixels: edges stay sharp and views that touch share a pixel boundary.
    @_spi(Host) public func renderDisplayList(pixelScale: Double? = nil) throws -> RenderDisplayList {
        var builder = RenderListBuilder(items: items, pixelScale: pixelScale)
        try builder.add(items.indices, in: .init())
        return RenderDisplayList(commands: builder.commands)
    }
}

/// Puts together what the renderer draws for some items.
///
/// The opacity, the blend mode, the shadow and the blur around several views apply to each of them by itself, as in
/// SwiftUI: what is behind another view shows through it, and its shadow falls on it. Only a group, as a canvas or a
/// `compositingGroup()` is, takes them as a whole.
struct RenderListBuilder {
    /// What the effects around an item do to it.
    struct State {
        var opacity = 1.0
        var blend: RenderBlendMode?

        /// Whether several drawings on top of each other have to be put together first.
        var needsGroup: Bool { opacity < 1 || blend != nil }
    }

    /// What closes an effect.
    private struct Ending {
        var first: RenderCommand?
        var second: RenderCommand?
    }

    /// A view with an effect of its own, inside others that it goes through.
    private struct Unit {
        /// The effects between it and the one that applies to it, by the place of their beginnings.
        var path: [Int]
        var range: ClosedRange<Int>
        var opacity: Double
        /// Where it is drawn, when it is known.
        var area: RenderRect?
    }

    /// Where the effects that `unit` goes through find what is inside of them, each in its own coordinates.
    private func areas(along unit: Unit) -> [RenderRect?] {
        var area = unit.area
        return unit.path.map { index in
            guard let content = items[index].content, let around = area else { return nil }
            if let transform = transform(content, of: items[index], rect(of: items[index])) {
                area = around.applying(transform.inverted)
            } else {
                area = around.insetBy(content.reach)
            }
            return area
        }
    }

    let items: [DisplayListItem]
    let pixelScale: Double?
    /// Where the corner of a picture is, when the items are what it is made of. They go exactly where they say from there.
    private let corner: LayoutPoint?
    private(set) var commands: [RenderCommand] = []

    init(items: [DisplayListItem], pixelScale: Double?, corner: LayoutPoint? = nil) {
        self.items = items
        self.pixelScale = pixelScale
        self.corner = corner
        commands.reserveCapacity(items.count + 2)
    }

    /// What is drawn for the items of a picture with its corner at `origin`, as a group.
    static func commands(of picture: [DisplayListItem], from origin: LayoutPoint) throws -> [RenderCommand] {
        guard !picture.isEmpty else { return [] }
        var begin = picture[0], end = picture[0]
        begin.content = .beginGroup
        end.content = .endEffect
        var builder = RenderListBuilder(items: [begin] + picture + [end], pixelScale: nil, corner: origin)
        try builder.add(builder.items.indices, in: .init())
        return builder.commands
    }

    /// Where the items of a picture draw, from its corner; `nil` when that is not known.
    static func area(of picture: [DisplayListItem]) throws -> RenderRect? {
        let builder = RenderListBuilder(items: picture, pixelScale: nil, corner: .zero)
        var units: [Unit] = []
        try builder.find(&units, in: picture.indices, path: [], opacity: 1, transform: RenderTransform(), reach: 0)
        guard var all = units.first?.area else { return units.isEmpty ? RenderRect(x: 0, y: 0, width: 0, height: 0) : nil }
        for unit in units.dropFirst() {
            guard let area = unit.area else { return nil }
            all = all.union(area)
        }
        return all
    }

    private func origin(of item: DisplayListItem) -> LayoutPoint {
        corner.map { LayoutPoint(x: item.frame.x + $0.x, y: item.frame.y + $0.y) } ?? item.frame
    }

    private func isPlacedExactly(_ item: DisplayListItem) -> Bool { corner != nil || item.isPlacedExactly }

    private func rect(of item: DisplayListItem) -> RenderRect {
        let origin = origin(of: item)
        return RenderRect(x: origin.x, y: origin.y, width: item.size.width, height: item.size.height)
            .snapped(to: isPlacedExactly(item) ? nil : pixelScale, in: item.insetsInView)
    }

    /// Adds the items at `range`, whose effects end there too.
    mutating func add(_ range: some RandomAccessCollection<Int>, in outer: State) throws {
        var states = [outer]
        var endings: [Ending] = []
        // The groups that are open, by how many effects were open outside. One that is drawn apart only for what is blended
        // inside is found to be so when that comes up.
        var groups: [(begin: Int, depth: Int, isApart: Bool)] = []
        var visible = VisibleArea()
        var next = range.startIndex
        while next != range.endIndex {
            let index = range[next]
            next = range.index(after: next)
            let item = items[index]
            guard let content = item.content else { continue }
            if visible.isSkipping {
                visible.skip(content)
                continue
            }
            let rect = rect(of: item), state = states[states.count - 1]
            switch content {
            case .beginColorMatrix where try !state.needsGroup && !isBlended(inside: index):
                // All together or one by one come out the same.
                break
            case .beginShadow, .beginBlur, .beginColorMatrix, .beginFilter:
                let end = try end(of: index)
                try addEach(in: index + 1..<end, content, rect, state)
                next = range.index(next, offsetBy: end - index)
                continue
            case .beginOpacity(let opacity) where opacity * state.opacity <= 0:
                visible.skipAll()
                continue
            default:
                break
            }
            guard visible.takes(content, in: rect) else { continue }
            var inner = state
            var ending = Ending()
            switch content {
            case let .beginOpacity(opacity):
                inner.opacity *= min(opacity, 1)
                if opacity < 1 {
                    commands += [.save, .opacity(inner.opacity)]
                    ending.first = .restore
                }
            case let .beginBlend(mode):
                guard mode != .normal else {
                    if state.blend != nil {
                        inner.blend = nil
                        commands += [.save, .blend(.normal)]
                        ending.first = .restore
                    }
                    break
                }
                inner.blend = mode
                commands += [.save, .blend(mode)]
                ending.first = .restore
                if let group = groups.last, !group.isApart {
                    commands[group.begin] = .beginLayer()
                    endings[group.depth].first = .endLayer
                    groups[groups.count - 1].isApart = true
                }
            case .beginGroup:
                groups.append((commands.count, endings.count, state.needsGroup))
                commands.append(state.needsGroup ? .beginLayer(opacity: state.opacity) : .save)
                ending.first = state.needsGroup ? .endLayer : .restore
                inner = State()
            case let .beginMask(stencil) where try state.blend != nil || isBlended(inside: index):
                commands += [.save, .clipToMask(stencil, bounds: rect)]
                ending.first = .restore
            case .beginMask, .beginColorMatrix, .beginTransform, .beginScale, .beginClip, .beginAnimation, .beginTransition:
                // What is drawn apart is faded there, view by view, and not again as a whole.
                let isApart = isDrawnApart(content)
                if isApart, state.needsGroup {
                    commands.append(state.blend == nil ? .save : .beginLayer())
                    if state.blend == nil { commands.append(.opacity(1)) }
                    ending.second = state.blend == nil ? .restore : .endLayer
                    inner.blend = nil
                }
                let bounds = isApart && !content.isMask ? try area(of: index + 1..<end(of: index), over: rect) : rect
                ending.first = open(content, of: item, rect, bounds: bounds)
                if isApart, state.opacity < 1 { commands.append(.opacity(state.opacity)) }
            case .picture(let picture):
                let first = commands.count
                try picture.appendCommands(at: LayoutPoint(x: rect.x, y: rect.y), into: &commands)
                // What is around a picture applies to the whole of it.
                if state.needsGroup, commands.count > first {
                    commands[first] = .beginLayer(opacity: state.opacity)
                    commands[commands.count - 1] = .endLayer
                }
                continue
            case .endEffect:
                guard let ending = endings.popLast() else { throw DisplayListConversionError.unbalancedEffects }
                states.removeLast()
                if let group = groups.last, group.depth == endings.count { groups.removeLast() }
                if let first = ending.first { commands.append(first) }
                if let second = ending.second { commands.append(second) }
                continue
            default:
                if state.needsGroup, isDrawnInParts(content, of: item) {
                    commands.append(.beginLayer(opacity: state.opacity, bounds: state.blend == nil ? nil : rect.insetBy(-16)))
                    try draw(content, of: item, in: rect)
                    commands.append(.endLayer)
                } else {
                    try draw(content, of: item, in: rect)
                }
                continue
            }
            states.append(inner)
            endings.append(ending)
        }
        guard endings.isEmpty, !visible.isSkipping else { throw DisplayListConversionError.unbalancedEffects }
    }

    // MARK: Effects

    /// Where the effect that begins at `index` ends.
    private func end(of index: Int) throws -> Int {
        var depth = 0
        for other in items[(index + 1)...].indices {
            guard let content = items[other].content else { continue }
            if case .endEffect = content {
                if depth == 0 { return other }
                depth -= 1
            } else if content.opensEffect {
                depth += 1
            }
        }
        throw DisplayListConversionError.unbalancedEffects
    }

    /// Whether something inside of the effect that begins at `index` is blended with what is behind it.
    private func isBlended(inside index: Int) throws -> Bool {
        let end = try end(of: index)
        var other = index + 1
        while other < end {
            switch items[other].content {
            case .beginBlend(let mode)? where mode != .normal: return true
            case .beginGroup?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?: other = try self.end(of: other)
            default: break
            }
            other += 1
        }
        return false
    }

    private func isDrawnApart(_ content: DisplayListContent) -> Bool {
        switch content {
        case .beginMask, .beginColorMatrix: true
        case .beginTransform(let transform): transform.projective.map { !$0.isAffine } ?? false
        default: false
        }
    }

    /// Whether an item paints over what it painted, so that it has to be put together before it is faded.
    private func isDrawnInParts(_ content: DisplayListContent, of item: DisplayListItem) -> Bool {
        switch content {
        // The letters come out a bit different when they are drawn faded.
        case .control, .text, .glyphs: true
        default: false
        }
    }

    /// Opens an effect that applies to all that follows alike. Returns what closes it.
    private mutating func open(_ content: DisplayListContent, of item: DisplayListItem, _ rect: RenderRect,
                               bounds: RenderRect) -> RenderCommand? {
        switch content {
        case let .beginClip(radius, ellipse, elements, evenOdd, antialiased):
            commands.append(.save)
            let path = elements.map { Path($0).renderPath(offsetX: rect.x, offsetY: rect.y) }
                ?? (ellipse ? RenderPath.ellipse(in: rect) : rounded(rect, radius, item))
            let rule: RenderFillRule = evenOdd ? .evenOdd : .nonZero
            commands.append(antialiased ? .clip(path, rule: rule) : .clipAliased(path, rule: rule))
            return .restore
        case let .beginMask(stencil):
            commands.append(.beginMask(stencil, bounds: rect))
            return .endMask
        case let .beginShadow(radius, x, y, r, g, b, a):
            commands.append(.beginLayer(shadow: .init(offset: .init(x: x, y: y), blur: radius * 2,
                                                      color: .init(red: r, green: g, blue: b, alpha: a))))
            return .endLayer
        case let .beginBlur(radius, _):
            commands.append(.beginBlur(radius: radius, bounds: bounds))
            return .endBlur
        case let .beginColorMatrix(matrix):
            commands.append(.beginColorMatrix(RenderColorMatrix(matrix), bounds: bounds))
            return .endColorMatrix
        case let .beginFilter(filter, isPlaced):
            commands.append(.beginFilter(filter.over(rect, isPlaced: isPlaced), bounds: bounds))
            return .endFilter
        case let .beginTransform(transform):
            if let matrix = transform.projective, !matrix.isAffine {
                let affine = RenderTransform(a: matrix.m11, b: matrix.m12, c: matrix.m21, d: matrix.m22,
                                             tx: matrix.m31, ty: matrix.m32)
                commands.append(.beginProjection(.init(affine: affine, xPerspective: matrix.m13,
                                                       yPerspective: matrix.m23, depth: matrix.m33), bounds: bounds))
                return .endProjection
            }
            commands += [.save, .transform(self.transform(content, of: item, rect)!)]
            return .restore
        case .beginScale:
            commands += [.save, .transform(self.transform(content, of: item, rect)!)]
            return .restore
        case .beginAnimation, .beginTransition:
            // The Core animator has already resolved their visual effect for this frame.
            return nil
        default:
            return nil
        }
    }

    private func transform(_ content: DisplayListContent, of item: DisplayListItem, _ rect: RenderRect) -> RenderTransform? {
        switch content {
        case let .beginTransform(transform):
            if let matrix = transform.projective, !matrix.isAffine { return nil }
            let matrix = transform.matrix(origin: origin(of: item), size: item.size)
            return .init(a: matrix.m11, b: matrix.m12, c: matrix.m21, d: matrix.m22, tx: matrix.m31, ty: matrix.m32)
        case let .beginScale(scale):
            let scale = max(scale, 0.001)
            return .init(a: scale, d: scale, tx: (rect.x + rect.width / 2) * (1 - scale),
                         ty: (rect.y + rect.height / 2) * (1 - scale))
        default:
            return nil
        }
    }

    // MARK: Shadows and blurs

    /// Draws what is at `range` with a shadow or a blur, each view with its own. Those that do not reach each other are
    /// drawn with a single one, which looks the same.
    private mutating func addEach(in range: Range<Int>, _ effect: DisplayListContent, _ rect: RenderRect, _ state: State) throws {
        var units: [Unit] = []
        try find(&units, in: range, path: [], opacity: 1, transform: RenderTransform(), reach: 0)
        guard !units.isEmpty else { return }
        let reach = effect.reach
        var batches: [(units: Range<Int>, area: RenderRect?)] = []
        for index in units.indices {
            let area = units[index].area.map { $0.insetBy(-reach) }
            // A function is called for all the place of each view.
            if !effect.isShader, let last = batches.last, let area, let all = last.area, units[index].opacity == units[index - 1].opacity,
               !all.meets(area) || !units[last.units].contains(where: { $0.area!.insetBy(-reach).meets(area) }) {
                batches[batches.count - 1] = (last.units.lowerBound..<index + 1, all.union(area))
            } else {
                batches.append((index..<index + 1, area))
            }
        }
        let isWhole = batches.count == 1, all = Self.area(of: units, over: rect)
        for batch in batches {
            let first = units[batch.units.lowerBound]
            let opacity = state.opacity * first.opacity
            var endings: [RenderCommand] = []
            switch effect {
            case let .beginShadow(radius, x, y, r, g, b, a):
                // The shadow does not show through what casts it.
                if opacity < 1 || state.blend != nil {
                    commands.append(.beginLayer(opacity: opacity, bounds: batch.area?.insetBy(-16)))
                    endings.append(.endLayer)
                }
                let shadow = RenderShadow(offset: .init(x: x, y: y), blur: radius * 2, color: .init(red: r, green: g, blue: b, alpha: a))
                commands.append(.beginLayer(shadow: shadow, bounds: batch.area?.insetBy(-16)))
                endings.append(.endLayer)
            case let .beginBlur(radius, _):
                if first.opacity < 1 {
                    commands += [.save, .opacity(opacity)]
                    endings.append(.restore)
                }
                commands.append(.beginBlur(radius: radius, bounds: isWhole ? all : batch.area ?? all))
                endings.append(.endBlur)
            case .beginColorMatrix(let matrix):
                if first.opacity < 1 {
                    commands += [.save, .opacity(opacity)]
                    endings.append(.restore)
                }
                commands.append(.beginColorMatrix(RenderColorMatrix(matrix), bounds: isWhole ? all : batch.area ?? all))
                endings.append(.endColorMatrix)
            case let .beginFilter(filter, isPlaced):
                if first.opacity < 1 {
                    commands += [.save, .opacity(opacity)]
                    endings.append(.restore)
                }
                commands.append(.beginFilter(filter.over(rect, isPlaced: isPlaced), bounds: first.area ?? all))
                endings.append(.endFilter)
            default:
                break
            }
            if isWhole, first.opacity == 1 {
                try add(range, in: State())
            } else {
                for unit in units[batch.units] {
                    var open: [RenderCommand] = []
                    for (index, area) in zip(unit.path, areas(along: unit)) {
                        let item = items[index]
                        guard let content = item.content else { continue }
                        let bounds = content.isShader ? area ?? all : all
                        if let end = self.open(content, of: item, self.rect(of: item), bounds: bounds) { open.append(end) }
                    }
                    try add(unit.range, in: State())
                    commands += open.reversed()
                }
            }
            commands += endings.reversed()
        }
    }

    /// What the items at `range` draw on, along with `rect`.
    private func area(of range: Range<Int>, over rect: RenderRect) throws -> RenderRect {
        var units: [Unit] = []
        try find(&units, in: range, path: [], opacity: 1, transform: RenderTransform(), reach: 0)
        return Self.area(of: units, over: rect)
    }

    private static func area(of units: [Unit], over rect: RenderRect) -> RenderRect {
        // Without knowing it, all that can be seen.
        units.reduce(rect) { all, unit in all.union(unit.area ?? rect.insetBy(-10_000)) }
    }

    /// Finds the views at `range` that an effect around them applies to one by one.
    ///
    /// The effects they go through take what they draw `reach` further.
    private func find(_ units: inout [Unit], in range: Range<Int>, path: [Int], opacity: Double,
                      transform: RenderTransform?, reach: Double) throws {
        var index = range.lowerBound
        while index < range.upperBound {
            defer { index += 1 }
            let item = items[index]
            guard let content = item.content else { continue }
            let rect = rect(of: item)
            guard content.opensEffect else {
                guard item.isDrawing, !item.isDrawnApart else { continue }
                if case .hitRegion = content { continue }
                if case .picture(let picture) = content {
                    let area = try picture.area()
                    guard area.map({ $0.width > 0 || $0.height > 0 }) ?? true else { continue }
                    units.append(Unit(path: path, range: index...index, opacity: opacity, area: area.flatMap { area in
                        transform.map { area.movedBy(rect.x, rect.y).applying($0).insetBy(-reach) }
                    }))
                    continue
                }
                units.append(Unit(path: path, range: index...index, opacity: opacity,
                                  area: transform.map { rect.insetBy(-content.overflow).applying($0).insetBy(-reach) }))
                continue
            }
            let end = try end(of: index)
            defer { index = end }
            let inside = index + 1..<end
            /// Adds all that is inside as one, drawn at `area` or where its views are.
            func addUnit(_ transform: RenderTransform?, area: RenderRect? = nil, more: Double = 0) throws {
                var parts: [Unit] = []
                try find(&parts, in: inside, path: [], opacity: 1, transform: transform, reach: reach + more * (transform?.scale ?? 1))
                guard let first = parts.first else { return }
                let all = parts.dropFirst().reduce(first.area) { all, part in all.flatMap { all in part.area.map(all.union) } }
                units.append(Unit(path: path, range: index...end, opacity: opacity, area: area ?? all))
            }
            switch content {
            case let .beginOpacity(own):
                guard own > 0 else { break }
                try find(&units, in: inside, path: path, opacity: opacity * min(own, 1), transform: transform, reach: reach)
            case .beginTransform, .beginScale:
                // What is turned goes as a whole.
                let own = self.transform(content, of: item, rect)
                guard let own, own.b == 0, own.c == 0, own.a > 0, own.d > 0 else {
                    try addUnit(own.flatMap { own in transform.map { own.concatenating($0) } })
                    break
                }
                try find(&units, in: inside, path: path + [index], opacity: opacity, transform: transform.map { own.concatenating($0) },
                         reach: reach * max(1, own.scale))
            case .beginClip, .beginMask:
                try addUnit(transform, area: transform.map { rect.applying($0).insetBy(-reach) })
            case .beginGroup, .beginBlend, .beginShadow:
                // Views that are mixed with each other, but not with what is behind, or with shadows of their own.
                try addUnit(transform, more: content.reach)
            case .beginAnimation, .beginTransition:
                try find(&units, in: inside, path: path, opacity: opacity, transform: transform, reach: reach)
            default:
                // A blur or a color.
                try find(&units, in: inside, path: path + [index], opacity: opacity, transform: transform,
                         reach: reach + content.reach * (transform?.scale ?? 1))
            }
        }
    }

    // MARK: Drawing

    private func rounded(_ rect: RenderRect, _ radius: Double, _ item: DisplayListItem) -> RenderPath {
        item.hasContinuousCorners ? .continuousRoundedRect(rect, radius: radius) : .roundedRect(rect, radius: radius)
    }

    private static func stroke(_ width: Double, _ style: StrokeStyle?) -> RenderStroke {
        guard let style else { return RenderStroke(width: width) }
        return RenderStroke(width: width, lineCap: renderCap(style.graphicsLineCap), lineJoin: renderJoin(style.graphicsLineJoin),
                            miterLimit: style.miterLimit, dash: style.dash.map { Double($0) }, dashPhase: style.dashPhase)
    }

    private mutating func draw(_ content: DisplayListContent, of item: DisplayListItem, in rect: RenderRect) throws {
        func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> RenderColor {
            .init(red: r, green: g, blue: b, alpha: a)
        }
        // The gradient of a symbol goes over what it draws, without the space around it.
        var painted = rect
        if !isPlacedExactly(item), let ink = item.imageStyle?.symbolInk {
            painted = RenderRect(x: rect.x + ink.minX * rect.width, y: rect.y + ink.minY * rect.height,
                                 width: ink.width * rect.width, height: ink.height * rect.height)
        }
        // A function is over whole points.
        if case .shaderPaint(_, isPlaced: false)? = item.foregroundGradient, painted != rect {
            let left = (painted.x - rect.x).rounded(.down), top = (painted.y - rect.y).rounded(.down)
            painted = RenderRect(x: rect.x + left, y: rect.y + top, width: (painted.x + painted.width - rect.x).rounded(.up) - left,
                                 height: (painted.y + painted.height - rect.y).rounded(.up) - top)
        }
        let foreground = item.foregroundGradient?.gradientPaint(in: painted)
        func fill(_ path: RenderPath, _ r: Double, _ g: Double, _ b: Double, _ a: Double) {
            commands.append(.fill(path, paint: foreground ?? .color(color(r, g, b, a)),
                                  rule: item.isEOFilled ? .evenOdd : .nonZero))
        }
        func stroke(_ path: RenderPath, _ r: Double, _ g: Double, _ b: Double, _ a: Double, _ width: Double) {
            commands.append(.stroke(path, paint: foreground ?? .color(color(r, g, b, a)), style: Self.stroke(width, item.strokeStyle)))
        }
        let local = RenderRect(x: 0, y: 0, width: rect.width, height: rect.height)
        func drawForeground(_ paint: RenderPaint, through stencil: RenderCommand) {
            commands.append(.beginMask(RenderDisplayList(commands: [stencil]), bounds: rect))
            commands.append(.fill(.rect(rect), paint: paint))
            commands.append(.endMask)
        }
        func drawImage(_ given: RenderImage) {
            var image = given
            item.imageStyle?.apply(to: &image)
            // A stencil for a gradient lets it through where the image has something.
            if image.tint != nil, let foreground {
                image.tint = .white
                drawForeground(foreground, through: .image(image, in: local))
            } else {
                commands.append(.image(image, in: rect))
            }
        }
        func rounded(_ radius: Double) -> RenderPath {
            item.hasContinuousCorners ? .continuousRoundedRect(rect, radius: radius) : .roundedRect(rect, radius: radius)
        }
        switch content {
        case let .fillRect(r, g, b, a): fill(.rect(rect), r, g, b, a)
        case let .strokeRect(r, g, b, a, width): stroke(.rect(rect), r, g, b, a, width)
        case let .roundedRect(radius, r, g, b, a): fill(rounded(radius), r, g, b, a)
        case let .strokeRoundedRect(radius, r, g, b, a, width): stroke(rounded(radius), r, g, b, a, width)
        case let .ellipse(r, g, b, a): fill(.ellipse(in: rect), r, g, b, a)
        case let .strokeEllipse(r, g, b, a, width): stroke(.ellipse(in: rect), r, g, b, a, width)
        case let .capsule(r, g, b, a): fill(rounded(min(rect.width, rect.height) / 2), r, g, b, a)
        case let .path(_, r, g, b, a, isStroke, width, elements):
            let resolvedElements: [Path.Segment]
            let drawRect: RenderRect
            if elements.isEmpty, let deferred = item.deferredPath {
                let resolved = deferred.resolve()
                resolvedElements = resolved.elements
                let dx = rect.x - item.frame.x
                let dy = rect.y - item.frame.y
                drawRect = RenderRect(x: resolved.frame.origin.x + dx, y: resolved.frame.origin.y + dy,
                                      width: resolved.frame.width, height: resolved.frame.height)
            } else {
                resolvedElements = elements
                drawRect = rect
            }
            let path = Path(resolvedElements)
            let bounds = path.boundingRect
            let geometry = path.renderPath(offsetX: drawRect.x - bounds.origin.x, offsetY: drawRect.y - bounds.origin.y)
            if isStroke { stroke(geometry, r, g, b, a, width) } else { fill(geometry, r, g, b, a) }
        case let .glyphs(glyphs):
            // The place of the letters is told from the corner of the text.
            if let foreground { drawForeground(foreground, through: .glyphs(glyphs, at: .init(x: 0, y: 0))) }
            else { commands.append(.glyphs(glyphs, at: .init(x: rect.x, y: rect.y))) }
        case let .text(string, name, size, bold, italic, r, g, b, a):
            guard !item.isDrawnApart else { return }
            let text = renderText(string, name, size, bold, italic,
                                  foreground == nil ? color(r, g, b, a) : .black, item.textStyle)
            if let foreground { drawForeground(foreground, through: .text(text, in: local)) }
            else { commands.append(.text(text, in: rect)) }
        case let .image(name, bundle, system):
            guard rect.width > 0, rect.height > 0 else { return }
            let source: RenderImage.Source = system
                ? .systemSymbol(name, pointSize: rect.height, tint: nil)
                : .named(name, bundlePath: bundle.flatMap { Bundle(identifier: $0)?.bundlePath ?? Bundle(path: $0)?.bundlePath })
            drawImage(RenderImage(source: source))
        case let .control(control):
            guard rect.width > 0, rect.height > 0 else { return }
            commands.append(.control(control, in: rect))
        case let .encodedImage(image):
            guard rect.width > 0, rect.height > 0 else { return }
            drawImage(RenderImage(source: image.bitmap.map { .bitmap($0) } ?? .encoded(image.data)))
        case let .symbol(name, size, r, g, b, a, mode):
            guard rect.width > 0, rect.height > 0 else { return }
            let tint = color(r, g, b, a)
            let rendered: RenderSymbolMode = switch mode {
            case .hierarchical?: .hierarchical
            case .multicolor?: .multicolor
            case .palette?: .palette([tint])
            default: .monochrome
            }
            if let foreground {
                var stencil = RenderImage(source: .systemSymbol(name, pointSize: size, tint: .white),
                                          symbolWeight: item.textStyle.weight)
                item.imageStyle?.apply(to: &stencil)
                drawForeground(foreground, through: .image(stencil, in: local))
            } else {
                var image = RenderImage(source: .systemSymbol(name, pointSize: size, tint: tint, mode: rendered),
                                        symbolWeight: item.textStyle.weight)
                item.imageStyle?.apply(to: &image)
                commands.append(.image(image, in: rect))
            }
        case .linearGradient, .radialGradient, .conicGradient, .shaderPaint:
            if case let .linearGradient(_, _, _, _, count, values) = content, count != values.count {
                throw DisplayListConversionError.incompleteGradient
            }
            if let paint = content.gradientPaint(in: rect) { commands.append(.fill(.rect(rect), paint: paint)) }
        case let .layer(alpha, radius):
            commands.append(.opacity(alpha))
            if let radius { commands.append(.clip(.roundedRect(rect, radius: radius))) }
        default:
            break
        }
    }
}

/// What the clips in force let through, to leave out what cannot be seen, such as most of the rows of a long scroll view.
private struct VisibleArea {
    /// The area at each effect that is open, or `nil` where what is drawn may end up anywhere.
    private var areas: [RenderRect?] = [nil]
    /// How many effects are open since a clip that lets nothing through.
    private var skipped = 0

    /// What is drawn may go somewhat past its frame, as the strokes and some letters do.
    private static let reach = 64.0

    var isSkipping: Bool { skipped > 0 }

    /// Goes past an item inside a clip that lets nothing through.
    mutating func skip(_ content: DisplayListContent) {
        if case .endEffect = content { skipped -= 1 } else if content.opensEffect { skipped += 1 }
    }

    /// Goes past all that is inside of the effect that begins there.
    mutating func skipAll() { skipped = 1 }

    /// Whether `content` has to be drawn in `rect`.
    mutating func takes(_ content: DisplayListContent, in rect: RenderRect) -> Bool {
        let area = areas[areas.count - 1]
        func isOutside(_ reach: Double) -> Bool { isOutside(rect, reach) }
        func isOutside(_ rect: RenderRect, _ reach: Double) -> Bool {
            guard let area else { return false }
            return rect.x + rect.width < area.x - reach || rect.x > area.x + area.width + reach
                || rect.y + rect.height < area.y - reach || rect.y > area.y + area.height + reach
        }
        switch content {
        case .picture(let picture):
            // It is seldom known without looking at all that is in it, and most are seen.
            guard isOutside(0), let area = (try? picture.area()).flatMap({ $0 }) else { return true }
            return !isOutside(area.movedBy(rect.x, rect.y), Self.reach)
        case .fillRect, .roundedRect, .ellipse, .capsule, .text, .image, .symbol, .control, .encodedImage,
             .linearGradient, .radialGradient, .conicGradient, .shaderPaint:
            return !isOutside(Self.reach)
        case .strokeRect(_, _, _, _, let width), .strokeRoundedRect(_, _, _, _, _, let width),
             .strokeEllipse(_, _, _, _, let width):
            return !isOutside(Self.reach + width * 10)
        case .beginClip(_, _, nil, _, _):
            if isOutside(1) {
                skipped = 1
                return false
            }
            areas.append(area.map(rect.intersection) ?? rect)
        case .beginClip, .beginOpacity, .beginBlend, .beginGroup, .beginAnimation, .beginTransition:
            areas.append(area)
        case .endEffect:
            if areas.count > 1 { areas.removeLast() }
        default:
            // A shadow, a blur or a transform draws elsewhere than in the frames of what is inside.
            if content.opensEffect { areas.append(nil) }
        }
        return true
    }
}

extension DisplayListContent {
    /// Whether an `endEffect` closes it.
    var opensEffect: Bool {
        switch self {
        case .beginClip, .beginMask, .beginBlend, .beginShadow, .beginBlur, .beginColorMatrix, .beginFilter, .beginOpacity, .beginGroup, .beginScale,
             .beginTransform, .beginAnimation, .beginTransition: true
        default: false
        }
    }

    /// Whether it calls a function of the app for the place of what is inside.
    fileprivate var isShader: Bool {
        if case .beginFilter(let filter, _) = self, filter.shader != nil { true } else { false }
    }

    var isSymbol: Bool { if case .symbol = self { true } else { false } }

    fileprivate var isMask: Bool { if case .beginMask = self { true } else { false } }

    /// How far around what is inside a shadow or a blur is seen.
    fileprivate var reach: Double {
        switch self {
        case let .beginShadow(radius, x, y, _, _, _, _): radius * 3 + max(abs(x), abs(y))
        case let .beginBlur(radius, _): radius * 3
        case let .beginFilter(filter, _): filter.reach
        default: 0
        }
    }

    /// How far a stroke goes past the frame of its item, and the letters of a text about.
    fileprivate var overflow: Double {
        switch self {
        case let .strokeRect(_, _, _, _, width), let .strokeRoundedRect(_, _, _, _, _, width), let .strokeEllipse(_, _, _, _, width):
            width / 2
        case let .path(_, _, _, _, _, true, width, _): width
        case .text, .glyphs, .control: 2
        default: 0
        }
    }
}

private extension RenderColorMatrix {
    init(_ matrix: _ColorMatrix) {
        let rows = matrix.rows
        self.init(r: rows[0], g: rows[1], b: rows[2], a: rows[3])
    }
}

extension RenderFilter {
    var shader: RenderShader? {
        switch self {
        case let .color(shader), let .distortion(shader, _), let .layer(shader, _): shader
        default: nil
        }
    }

    /// The filter with its function over `rect`, or placed from its corner.
    fileprivate func over(_ rect: RenderRect, isPlaced: Bool) -> RenderFilter {
        switch self {
        case let .color(shader): .color(shader.over(rect, isPlaced: isPlaced))
        case let .distortion(shader, reach): .distortion(shader.over(rect, isPlaced: isPlaced), reach: reach)
        case let .layer(shader, reach): .layer(shader.over(rect, isPlaced: isPlaced), reach: reach)
        default: self
        }
    }
}

private extension RenderShader {
    func over(_ rect: RenderRect, isPlaced: Bool) -> RenderShader {
        guard isPlaced else { return over(rect) }
        var shader = self
        shader.place = place.concatenating(RenderTransform(tx: rect.x, ty: rect.y))
        return shader
    }
}

private extension RenderTransform {
    /// The one that undoes this one, which has to resize by something.
    var inverted: RenderTransform {
        let size = a * d - b * c
        return RenderTransform(a: d / size, b: -b / size, c: -c / size, d: a / size, tx: (c * ty - d * tx) / size, ty: (b * tx - a * ty) / size)
    }

    /// How much longer it makes things, at most.
    var scale: Double { max((a * a + b * b).squareRoot(), (c * c + d * d).squareRoot()) }

    /// This one, and then `other`.
    func concatenating(_ other: RenderTransform) -> RenderTransform {
        RenderTransform(a: a * other.a + b * other.c, b: a * other.b + b * other.d, c: c * other.a + d * other.c,
                        d: c * other.b + d * other.d, tx: tx * other.a + ty * other.c + other.tx,
                        ty: tx * other.b + ty * other.d + other.ty)
    }
}

private extension RenderRect {
    /// This rectangle with each side `distance` further in, or out when it is negative.
    func insetBy(_ distance: Double) -> RenderRect {
        RenderRect(x: x + distance, y: y + distance, width: width - distance * 2, height: height - distance * 2)
    }

    func movedBy(_ x: Double, _ y: Double) -> RenderRect {
        RenderRect(x: self.x + x, y: self.y + y, width: width, height: height)
    }

    func meets(_ other: RenderRect) -> Bool {
        x < other.x + other.width && other.x < x + width && y < other.y + other.height && other.y < y + height
    }

    func union(_ other: RenderRect) -> RenderRect {
        let left = min(x, other.x), top = min(y, other.y)
        return RenderRect(x: left, y: top, width: max(x + width, other.x + other.width) - left,
                          height: max(y + height, other.y + other.height) - top)
    }

    /// What it covers once transformed.
    func applying(_ t: RenderTransform) -> RenderRect {
        let xs = [x, x + width].flatMap { px in [y, y + height].map { px * t.a + $0 * t.c + t.tx } }
        let ys = [x, x + width].flatMap { px in [y, y + height].map { px * t.b + $0 * t.d + t.ty } }
        return RenderRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    func intersection(_ other: RenderRect) -> RenderRect {
        let left = max(x, other.x), top = max(y, other.y)
        return RenderRect(x: left, y: top, width: max(0, min(x + width, other.x + other.width) - left),
                          height: max(0, min(y + height, other.y + other.height) - top))
    }
}

extension Text {
    /// The text as the renderer draws it, without its color, for measuring it the same way.
    @_spi(Host) public var renderText: RenderText {
        let font = measuredStyle
        return AtomicCore.renderText(displayString, font.fontName, font.size, font.isBold, font.isItalic, .black, textStyle)
    }
}

extension Font.Design {
    var rendered: RenderText.Design {
        switch self {
        case .default: .default
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
    }
}

extension Font.TextStyle {
    var rendered: RenderText.Style {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .body: .body
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        }
    }
}

extension DisplayListContent {
    /// The gradient this is over `rect`; `nil` when it is none or has no colors.
    func gradientPaint(in rect: RenderRect) -> RenderPaint? {
        func stops(_ values: [Gradient.Stop]) -> [RenderGradientStop] {
            values.map {
                .init(color: .init(red: $0.color.red, green: $0.color.green, blue: $0.color.blue, alpha: $0.color.opacity), location: $0.location)
            }
        }
        func placed(_ x: Double, _ y: Double) -> RenderPoint { .init(x: rect.x + x * rect.width, y: rect.y + y * rect.height) }
        return switch self {
        case let .linearGradient(sx, sy, ex, ey, _, values) where !values.isEmpty:
            .linearGradient(stops: stops(values), start: placed(sx, sy), end: placed(ex, ey))
        case let .radialGradient(cx, cy, start, end, tall, values) where !values.isEmpty:
            .radialGradient(stops: stops(values), center: placed(cx, cy), startRadius: start, endRadius: end, heightScale: tall)
        case let .conicGradient(cx, cy, angle, values) where !values.isEmpty:
            .conicGradient(stops: stops(values), center: placed(cx, cy), angle: angle)
        case let .shaderPaint(shader, isPlaced): .shader(shader.over(rect, isPlaced: isPlaced))
        default: nil
        }
    }
}

extension AnyShapeStyle {
    /// The gradient of this style over a rectangle of `size`: the radii of an elliptical one are parts of its sides.
    func gradient(over size: LayoutSize) -> DisplayListContent? {
        guard let fractions = radiusFractions, case let .radialGradient(x, y, _, _, _, stops)? = gradient,
              size.width > 0, size.height > 0 else { return gradient }
        return .radialGradient(centerX: x, centerY: y, startRadius: fractions.start * size.width, endRadius: fractions.end * size.width,
                               heightScale: size.height / size.width, stops: stops)
    }

    /// The gradient of this style over letters, once it is resolved.
    var textGradient: RenderTextGradient? {
        gradient(over: LayoutSize(width: 1, height: 1))?.gradientPaint(in: .init(x: 0, y: 0, width: 1, height: 1))
            .map { RenderTextGradient($0, isElliptical: radiusFractions != nil) }
    }

    /// Its color, or the first one of its gradient where that cannot be drawn.
    var firstColor: Color? {
        if let color { return color }
        // It is the function that says the color.
        if case .shaderPaint? = gradient { return Color(red: 0, green: 0, blue: 0) }
        return gradient?.gradientStops?.first?.color
    }
}

/// The text the renderer draws for a text item set with `style`.
func renderText(_ string: String, _ name: String, _ size: Double, _ bold: Bool, _ italic: Bool,
                        _ color: RenderColor, _ style: _TextStyle) -> RenderText {
    var text = RenderText(string, fontName: name, fontSize: size, isBold: bold, isItalic: italic, color: color,
                          alignment: style.alignment == .center ? .center : style.alignment == .trailing ? .trailing : .leading)
    text.weight = style.weight
    text.design = style.design.rendered
    text.style = style.fontStyle?.rendered
    text.leading = switch style.fontLeading {
    case .standard: .standard
    case .tight: .tight
    case .loose: .loose
    }
    text.lowercaseSmallCaps = style.lowercaseSmallCaps
    text.uppercaseSmallCaps = style.uppercaseSmallCaps
    text.isUnderlined = style.isUnderlined
    text.isStrikethrough = style.isStrikethrough
    text.underlineStyle = style.underlineStyle?.rendered
    text.strikethroughStyle = style.strikethroughStyle?.rendered
    text.width = style.width
    if style.isSecondaryScale {
        text.lineFontSize = size
        let secondary = Text.secondary(size: size, weight: text.weight ?? (bold ? 700 : 400))
        (text.fontSize, text.weight, text.kerning) = (secondary.size, secondary.weight, secondary.spacing)
    }
    text.kerning += style.kerning + style.tracking
    text.lineSpacing = style.lineSpacing
    text.lineLimit = style.lineLimit
    text.maxHeight = style.maxHeight
    text.truncation = switch style.truncation {
    case .head: .head
    case .middle: .middle
    case .tail: .tail
    }
    text.monospacedDigit = style.monospacedDigit
    text.minimumScaleFactor = style.minimumScaleFactor
    text.allowsTightening = style.allowsTightening
    text.gradient = style.gradient
    text.displayScale = style.displayScale
    text.language = style.language
    text.runs = style.runs
    return text
}

extension RenderRect {
    /// The rectangle of what is `insets` inside of a view, whose own edges go to the nearest pixels.
    func snapped(to scale: Double?, in insets: EdgeInsets?) -> RenderRect {
        guard let insets, scale != nil else { return snapped(to: scale) }
        let (left, top) = (Double(insets.leading), Double(insets.top))
        let (right, bottom) = (Double(insets.trailing), Double(insets.bottom))
        let view = RenderRect(x: x - left, y: y - top, width: width + left + right, height: height + top + bottom)
            .snapped(to: scale)
        return RenderRect(x: view.x + left, y: view.y + top, width: max(0, view.width - left - right),
                          height: max(0, view.height - top - bottom))
    }

    /// The rectangle with each edge on the nearest pixel, `scale` pixels to a point; itself without a scale.
    func snapped(to scale: Double?) -> RenderRect {
        guard let scale, scale > 0, x.isFinite, y.isFinite, width.isFinite, height.isFinite else { return self }
        func pixel(_ value: Double) -> Double { (value * scale).rounded() / scale }
        let minX = pixel(x), minY = pixel(y)
        return RenderRect(x: minX, y: minY, width: pixel(x + width) - minX, height: pixel(y + height) - minY)
    }
}
