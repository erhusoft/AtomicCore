import AtomicGraph

/// Inputs passed to a view's graph construction (`SwiftUI._ViewInputs`, 377 base symbols [O, DISENO-FRONTERA §2,
/// DISENO-C3 §1-2]).
///
/// Pairs the common ``GraphInputs`` with the owning `Subgraph` (`owner`). The exact internal fields of Apple's
/// `_ViewInputs` (such as geometry projections via `CreateOffsetAttribute2`, FASE3 §5) are [?].
public struct ViewInputs {
    /// Common graph-level inputs (`time`, `environment`, `transaction`) [?, DISENO-C3 §2].
    @_spi(Host) public var base: GraphInputs

    /// The subgraph that owns the attributes created for this view [O, FASE4 §3, DISENO-C3 §2].
    @_spi(Host) public internal(set) var owner: Subgraph

    /// For each custom modifier whose body is being built, how to build the content it modifies.
    var modifierContent: [ObjectIdentifier: (ViewInputs) -> ViewOutputs] = [:]

    /// The modifiers around that say how the changes inside are animated.
    var animations: AnimationSurroundings?

    /// Who draws the texts inside, when it is not the system.
    var textRenderer: TextRendererSource?
    /// Whether a view around asks for the layouts of the texts inside.
    var wantsTextLayouts = false
    /// Preference keys requested by an enclosing view (`onPreferenceChange`, `overlayPreferenceValue`, etc.), or `nil`
    /// when no ancestor reads custom preferences [O: AtomicUI/Probes, `order`].
    var requestedPreferences: Set<ObjectIdentifier>?

    /// How the enclosing container places the views that a tuple or a `ForEach` produces, or `nil` to leave them on
    /// top of one another. Views in between, such as groups and composite views, pass it on.
    var arrangement: StackArrangement?
    /// The axis a spacer goes along where no container arranges it, as in what a geometry change reads.
    var lonelyAxis: Axis?

    /// The part of a row of a lazy stack that this is in.
    var rowScope: RowScope?
    /// Whether there is a scroll view around, which says which rows of a lazy stack are needed.
    var isInScrollView = false
    /// The size of what the container around shows, or `nil` when it is the window.
    var containerExtent: ContainerExtent?
    /// Whether a `ForEach` arranged by the enclosing container makes only the rows that are needed.
    private(set) var isLazy = false
    /// The part of the tree that comes and goes on its own that this is in.
    var scope: LifecycleScope?
    /// The container this is an element of, or `nil` for the only view that goes in a place.
    var container: LifecycleContainer?
    /// What several views are elements of where only one goes.
    private var soleContainer: LifecycleContainer?
    /// The branch or the row that the view made with these inputs is all of.
    var branch: LifecycleScope?
    /// Placeholder collecting initial removal slots for a varying tuple element during the first render pass.
    var initialVaryingBox: InitialVaryingBox?
    /// Whether the next container is one with the lazy one around it, as a section of a lazy stack is.
    private var passesLaziness = false
    /// Whether the elements of the next container hear that they appear in the order they are written, as the rows of
    /// the Mac's tables do, each made by the table one after another.
    private var nextElementsInOrder = false
    /// Whether the container around is a lazy stack, in a scroll view or not.
    private(set) var isInLazyStack = false
    /// Shared placement and estimation cache of the enclosing lazy stack or grid.
    private(set) var lazyWindow: LazyViewportWindow?

    /// These inputs for the content of a container that arranges it as `arrangement`.
    func arranged(_ arrangement: StackArrangement?) -> ViewInputs {
        var inputs = self
        inputs.arrangement = arrangement
        inputs.lonelyAxis = nil
        inputs.container = arrangement == nil ? nil : newContainer
        inputs.nextElementsInOrder = false
        inputs.soleContainer = nil
        inputs.branch = nil
        inputs.initialVaryingBox = nil
        inputs.isLazy = isLazy && passesLaziness
        inputs.isInLazyStack = false
        inputs.lazyWindow = passesLaziness ? lazyWindow : nil
        inputs.passesLaziness = false
        return inputs
    }

    /// The outputs of what goes behind, in front of or beside a view: several views go one on top of another, on their middle.
    func layered<Layer: View>(_ layer: _GraphValue<Layer>) -> ViewOutputs {
        arranging(Layer.self, as: .layers(alignment: { .center }), isAlone: true) { Layer._makeView(view: layer, inputs: $0) }
    }

    private var newContainer: LifecycleContainer {
        let serial = base.host?.nextSerial() ?? 0
        var container = LifecycleContainer(order: serial, layout: serial, scope: scope, written: scope)
        container.elementsInOrder = nextElementsInOrder
        return container
    }

    /// These inputs for a container whose elements hear that they appear in the order they are written, as the rows of
    /// the Mac's tables do.
    @_spi(Host) public func withElementsInOrder() -> ViewInputs {
        var inputs = self
        inputs.nextElementsInOrder = true
        return inputs
    }

    /// Ensures the enclosing container has a `RemovalGroup` (allocated lazily only for containers with dynamic
    /// children, so static stacks pay zero allocation or ARC overhead).
    mutating func ensureRemovalGroup() -> RemovalGroup? {
        guard container != nil else { return nil }
        if let existing = container?.removalGroup { return existing }
        let group = RemovalGroup(host: base.host)
        container?.removalGroup = group
        return group
    }

    /// Tells the container around from any other, or 0 when there is none or it does not make all its views at once.
    var containerAround: Int { isLazy ? 0 : container?.layout ?? 0 }

    /// Tells the container around, lazy or not, from any other, or 0 when there is none: a modifier on several of its
    /// views goes around each.
    var modifiedContainer: Int { container?.layout ?? 0 }

    /// These inputs for something that may stand for any number of views, which are elements even with no container.
    func listed() -> ViewInputs {
        guard container == nil else { return self }
        var inputs = self
        inputs.container = soleContainer ?? newContainer
        return inputs
    }

    /// The outputs of a container, made of those of its content. What is always one view is left as it is, as if the
    /// container were not there [O: AtomicUI/Probes, `stacks`]. In any other case one view, or none, is arranged as
    /// several are: what it says of its place among others, such as its priority, is not for the container around.
    /// - Parameters:
    ///   - content: Makes the outputs of the content.
    ///   - type: The type of the content.
    ///   - isAlone: Whether a single view is not an element of anything, as the content of a scroll view is.
    func arranging<Content: View>(
        _ type: Content.Type, as arrangement: StackArrangement, isAlone: Bool = false, _ content: (ViewInputs) -> ViewOutputs
    ) -> ViewOutputs {
        var inside = arranged(arrangement)
        let container = inside.containerAround
        if isAlone { (inside.soleContainer, inside.container) = (inside.container, nil) }
        var outputs = content(inside)
        guard let child = outputs[LayoutOutputKey.self] else {
            setNode(makeLayoutOutput(in: owner) { StackNode.engine(children: [], arrangement: arrangement) }, in: &outputs, owner: owner)
            return outputs
        }
        guard !_viewIsSeveral(type) else { return outputs }
        let varies = _viewVaries(type, alone: isAlone)
        // The same view inside makes the same node: what is around it is not made again.
        let reused = LastValue<SameNodes, LayoutEngineBox>()
        setNode(makeLayoutOutput(in: owner) {
            let node = child.value.engine
            func make() -> LayoutEngineBox {
                if node.isNothing || varies && node.parts?.container != container {
                    return StackNode.engine(children: [node], arrangement: arrangement)
                }
                guard node.zIndex != nil || node.gridColumns != nil else { return node }
                let single = node.redrawing { node.items(in: $0) }
                single.inheritTraits(from: node, isContainer: true)
                single.layoutValues = node.layoutValues
                return single
            }
            guard let reading = arrangement.reading else { return make() }
            return reused.value(for: SameNodes(nodes: [node], reading: reading), make)
        }, in: &outputs, owner: owner)
        return outputs
    }

    /// The outputs of a stack made with these inputs. In a lazy one it is a single row, that appears whole.
    func asOneRow(_ outputs: ViewOutputs) -> ViewOutputs {
        guard isLazy, !passesLaziness else { return outputs }
        var outputs = outputs
        wrapNode(&outputs, owner: owner) { child in child.redrawing { child.items(in: $0) } }
        return outputs
    }

    /// These inputs for the content of a lazy container.
    func arrangedLazily(_ arrangement: StackArrangement, window: LazyViewportWindow? = nil) -> ViewInputs {
        var inputs = arranged(arrangement)
        inputs.isLazy = isInScrollView
        inputs.isInLazyStack = true
        inputs.lazyWindow = window
        return inputs
    }

    /// These inputs for a section, whose stack is as lazy as the one around it.
    @_spi(Host) public func passingLaziness() -> ViewInputs {
        var inputs = self
        inputs.passesLaziness = true
        return inputs
    }

    /// The place of what may stand for several elements, or for none, among the others of its container.
    func newSlot() -> LifecycleSlot? {
        container.map { LifecycleSlot(around: $0.slot, serial: base.host?.nextSerial() ?? 0) }
    }

    /// These inputs for a view owned by `subgraph`, which comes and goes on its own.
    /// - Parameters:
    ///   - slot: Its place, when it is made with the container.
    ///   - isRow: Whether it is one of the elements of a `ForEach`, which goes over each when it makes it. A container
    ///     goes over all its branches before it makes any element.
    func owned(
        by subgraph: Subgraph,
        slot: LifecycleSlot? = nil,
        isRow: Bool = false,
        goesFirst: Bool = false,
        removalSlot: RemovalSlot? = nil
    ) -> ViewInputs {
        var inputs = self
        inputs.owner = subgraph
        inputs.initialVaryingBox = nil
        let serial = base.host?.nextSerial() ?? 0
        guard let container else {
            inputs.scope = LifecycleScope(parent: scope, order: LifecycleOrder(major: serial), goesFirst: goesFirst)
            inputs.branch = inputs.scope
            return inputs
        }
        inputs.container?.slot = slot
        inputs.container?.written = LifecycleScope(
            parent: container.written,
            order: slot == nil || isRow ? LifecycleOrder(slot: slot, major: serial)
                : LifecycleOrder(major: container.order, minor: serial),
            around: container.written, goesFirst: goesFirst)
        inputs.branch = inputs.container?.written
        return inputs.asElement(removalSlot: removalSlot)
    }

    /// These inputs for one of the elements of a container that has others that come and go.
    func asElement(removalSlot: RemovalSlot? = nil) -> ViewInputs {
        guard let container else { return self }
        var inputs = self
        inputs.scope = LifecycleScope(
            parent: container.scope,
            order: LifecycleOrder(slot: container.slot, major: base.host?.nextSerial() ?? 0),
            around: container.written,
            removalSlot: removalSlot,
            isInOrder: container.elementsInOrder
        )
        return inputs
    }

    /// What leaves the tree when the view made with these inputs does.
    var departing: LifecycleScope? { container?.written ?? scope }

    /// Tells the view around several elements that another one is about to be made.
    func noteElement() {
        guard let container, let group = container.group else { return }
        group.noteElement(in: scope, written: container.written, order: base.host?.nextSerial() ?? 0)
    }

    /// Tells the view around several elements that there may be none.
    func noteVarying() { container?.group?.noteVarying() }

    /// Creates view inputs from `base` and `owner`.
    @_spi(Host) public init(base: GraphInputs, owner: Subgraph) {
        self.base = base
        self.owner = owner
    }
}
