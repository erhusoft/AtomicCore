import AtomicGraph

/// Which part of a section a view is.
enum SectionPart { case header, footer }

/// Marks a view as the header or the footer of the section around it, for the lazy containers that show them in their
/// own way.
@_spi(Host) public struct _SectionPartModifier: _RemoveGlobalActorIsolation, ViewModifier, Sendable {
    let part: SectionPart

    public static let header = _SectionPartModifier(part: .header)
    public static let footer = _SectionPartModifier(part: .footer)

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_SectionPartModifier>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        mark(&outputs, inputs.owner) { if $0.sectionPart == nil { $0.sectionPart = value.value.part } }
        return outputs
    }
}

/// Marks the views of a section as being together.
@_spi(Host) public struct _SectionModifier: _RemoveGlobalActorIsolation, ViewModifier, Sendable {
    public init() {}

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_SectionModifier>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let section = inputs.base.host?.nextSerial() ?? 0
        mark(&outputs, inputs.owner) { if $0.section == nil { $0.section = section } }
        return outputs
    }
}

/// Marks the views of `outputs`. They stay the same nodes: it is only something more that is known of them.
private func mark(_ outputs: inout ViewOutputs, _ owner: Subgraph, _ change: @escaping (LayoutEngineBox) -> Void) {
    let child = outputs[LayoutOutputKey.self]
    func all(_ node: LayoutEngineBox) {
        guard !node.isNothing else { return }
        change(node)
        node.lazyCells?.forEach(all)
        if node.lazyCells == nil { node.parts?.views.forEach(all) }
    }
    setNode(makeLayoutOutput(in: owner) {
        let node = childEngine(child)
        all(node)
        return node
    }, in: &outputs, owner: owner)
}

/// How far the headers and the footers of the sections in a line go from their places to stay where they are seen.
struct PinnedSections {
    /// By the position of the view in the line.
    private(set) var shifts: [Int: Double] = [:]
    var isEmpty: Bool { shifts.isEmpty }

    /// - Parameters:
    ///   - views: The views in the line, each with where it begins and ends.
    ///   - seen: Where the line is seen.
    init(_ views: [(node: LayoutEngineBox, start: Double, end: Double)], _ pinned: PinnedScrollableViews, seen: (start: Double, end: Double)) {
        guard !pinned.isEmpty else { return }
        var next = 0
        while next < views.count {
            guard let section = views[next].node.section else { next += 1; continue }
            let end = views[next...].firstIndex { $0.node.section != section } ?? views.count
            let all = next..<end
            next = end
            let headers = all.filter { views[$0].node.sectionPart == .header }, footers = all.filter { views[$0].node.sectionPart == .footer }
            let content = all.filter { views[$0].node.sectionPart == nil }
            // The header goes as far as the content does, and the footer no further than its beginning.
            if pinned.contains(.sectionHeaders), let first = headers.first, let last = headers.last {
                let shift = min(max(0, seen.start - views[first].start), max(0, (content.last.map { views[$0].end } ?? 0) - views[last].end))
                for index in headers { shifts[index] = shift }
            }
            if pinned.contains(.sectionFooters), let first = footers.first, let last = footers.last {
                let shift = min(max(0, views[last].end - seen.end), max(0, views[first].start - (content.first.map { views[$0].start } ?? .infinity)))
                for index in footers { shifts[index] = -shift }
            }
        }
    }
}
