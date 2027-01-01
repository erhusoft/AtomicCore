import AtomicFoundationAdditions
import AtomicGraph
import Foundation

/// The minimal host of an attribute graph (`SwiftUI.GraphHost` and `SwiftUI.GraphHost.Data` in Apple's SwiftUICore
/// [O, FASE2 §1-4]).
///
/// `GraphHost` owns a `Data` value containing a shared `GraphContext` (`AGGraphCreateShared`), a `globalSubgraph`
/// (`AGSubgraphCreate`), the seven root input attributes created in `globalSubgraph`, and a child `rootSubgraph`
/// (`AGSubgraphCreate` + `AGSubgraphAddChild`) [O, FASE2 §1.1, FASE4 §2, FASE5 §2].
///
/// ### How state and property writes enter the host
/// In Apple's SwiftUICore (`FASE2 §2.1-2.3` and `LECTURA_CALLBACK_INVALIDACION §5`):
/// 1. **Renderer property changes** (geometry, scale, environment override, content) call
///    `ViewRendererHost.invalidateProperties(_:mayDeferUpdate:)`, which is the single direct caller of
///    ``setNeedsUpdate(mayDeferUpdate:values:)`` (`AGGraphSetNeedsUpdate`, 1 call site in SwiftUICore [O, FASE2 §2.1]).
///    In the engine, `setNeedsUpdate()` only raises the context's `needsUpdate` flag; the registered update callback is
///    deferred and drained on the next top-level rule read (or update pass) outside an active evaluation [O, FASE2 §3, §5].
/// 2. **State mutations and transactions** do **not** call `setNeedsUpdate` [O, FASE2 §2.1, §2.3]. They enter through
///    ``asyncTransaction(_:mutation:)`` (which appends the mutation to a pending queue and advances `transactionSeed`
///    when ``flushTransactions()`` drains it) or synchronously through ``runTransaction(_:_:)`` (which applies the
///    mutation, advances `updateSeed`, and updates `globalSubgraph`) [O, FASE2 §2.3, §3.1, §3.3].
/// 3. **Cross-context invalidation callback** (`AGGraphSetInvalidationCallback`, `GraphContext.setInvalidationCallback`):
///    `SWIFTUICORE_LECTURA_CALLBACK_INVALIDACION.md` [O, §1-5] proves it only fires when a dirty propagation crosses
///    between two different contexts of a shared graph, never for single-host state or input writes: a view of this
///    host reads, through a binding, a state of another one. It asks for a render, as a write of its own does.
@_spi(Host) public final class GraphHost {
    /// The graph, context, subgraphs, and seven root input attributes of a `GraphHost` (`SwiftUI.GraphHost.Data`
    /// [O, FASE2 §1.1, §4, FASE5 §2]).
    @_spi(Host) public struct Data {
        /// The underlying attribute graph.
        @_spi(Host) public let graph: Graph

        /// Shared graph handle owning `context` (`AGGraphCreateShared` [O, FASE2 §1.1]).
        private let contextGraph: Graph

        /// The graph context created for this host (`AGGraphCreateShared` [O, FASE2 §1.1]).
        @_spi(Host) public let context: GraphContext

        /// The host's global subgraph that owns the seven root input attributes [O, FASE2 §1.1, §4].
        @_spi(Host) public let globalSubgraph: Subgraph

        /// The child subgraph of `globalSubgraph` where root outputs are instantiated and which is recreated on
        /// `uninstantiate` [O, FASE2 §1.1, §1.4, §4].
        @_spi(Host) public internal(set) var rootSubgraph: Subgraph

        /// Root time input (`GraphHost.Data.$time`, `External<Time>` [O, FASE2 §1.1, FASE5 §2]).
        @_spi(Host) public let time: Attribute<Time>

        /// Root environment input (`GraphHost.Data.$environment` [O, FASE5 §2]).
        @_spi(Host) public let environment: Attribute<EnvironmentValues>

        /// Root transaction input (`GraphHost.Data.$transaction` [O, FASE5 §2]).
        @_spi(Host) public let transaction: Attribute<Transaction>

        /// Root update seed input (`GraphHost.Data.$updateSeed` [O, FASE5 §2]; `VersionSeed` type is [?]).
        @_spi(Host) public let updateSeed: Attribute<VersionSeed>

        /// Root transaction seed input (`GraphHost.Data.$transactionSeed` [O, FASE5 §2]; `VersionSeed` type is [?]).
        @_spi(Host) public let transactionSeed: Attribute<VersionSeed>

        /// Root hidden-for-reuse input (`GraphHost.Data.$isHiddenForReuse` [O, FASE5 §2]; `Bool` type is [?]).
        @_spi(Host) public let isHiddenForReuse: Attribute<Bool>

        /// Root host preference keys input (`GraphHost.Data.$hostPreferenceKeys` [O, FASE5 §2, FASE6 §2]).
        @_spi(Host) public let hostPreferenceKeys: Attribute<PreferenceKeys>

        /// Creates the host's graph context, global and child subgraphs, and seven root input attributes following
        /// `GraphHost.Data.init()` (`0x1e7679388` [O, FASE2 §1.1]) and the FASE4 §2/§3 owner-scope pattern
        /// (`ClearUpdate; GetCurrent; SetCurrent; create; SetCurrent(previous); SetUpdate`).
        @_spi(Host) public init(sharedGraph: Graph = Graph()) {
            self.graph = sharedGraph
            let contextGraph = Graph(shared: sharedGraph)
            self.contextGraph = contextGraph
            let context = contextGraph.currentContext
            self.context = context

            let global = Subgraph(graph: contextGraph)
            self.globalSubgraph = global

            let (inputs, child) = GraphHost.inScope(of: global, in: sharedGraph) {
                let time = Attribute(value: Time.zero)
                let environment = Attribute(value: EnvironmentValues())
                let transaction = Attribute(value: Transaction())
                let updateSeed = Attribute(value: VersionSeed.zero)
                let transactionSeed = Attribute(value: VersionSeed.zero)
                let isHiddenForReuse = Attribute(value: false)
                let hostPreferenceKeys = Attribute(value: PreferenceKeys())

                let child = Subgraph(graph: contextGraph)
                global.addChild(child)
                return ((time, environment, transaction, updateSeed, transactionSeed, isHiddenForReuse, hostPreferenceKeys), child)
            }

            self.time = inputs.0
            self.environment = inputs.1
            self.transaction = inputs.2
            self.updateSeed = inputs.3
            self.transactionSeed = inputs.4
            self.isHiddenForReuse = inputs.5
            self.hostPreferenceKeys = inputs.6
            self.rootSubgraph = child
        }

        /// Creates a child subgraph in this host's context linked under `parent`.
        func makeChildSubgraph(parent: Subgraph) -> Subgraph {
            let child = Subgraph(graph: contextGraph)
            if parent != contextGraph.rootSubgraph {
                parent.addChild(child)
            }
            return child
        }

        /// Invalidates the host's data following the exact `GraphHost.Data.invalidate()` sequence (`0x1e767d2d4`
        /// [O, FASE2 §1.4, FASE4 §4]):
        /// `AGSubgraphApply(0x4)` -> `Update.begin()` -> `AGSubgraphInvalidate(globalSubgraph)` ->
        /// `AGGraphSetContext(nil)` -> `AGGraphInvalidate(context)` -> `Update.end()`.
        @_spi(Host) public mutating func invalidate(
            onWillInvalidateAttribute: ((AnyAttribute) -> Void)? = nil,
            onDidClearContext: (() -> Void)? = nil,
            onDidInvalidateGraphContext: (() -> Void)? = nil
        ) {
            if globalSubgraph.isValid {
                globalSubgraph.forEach(GraphHost.willInvalidateFlag) { attribute in
                    onWillInvalidateAttribute?(attribute)
                }
            }
            Update.begin()
            if globalSubgraph.isValid {
                globalSubgraph.invalidate()
            }
            context.context = nil
            onDidClearContext?()
            contextGraph.invalidate()
            onDidInvalidateGraphContext?()
            Update.end()
        }
    }

    /// Attribute flag mask `0x4` passed to `AGSubgraphApply` before invalidating a subgraph (`willInvalidate(isInserted:)`
    /// in Apple's SwiftUICore [O, FASE4 Resumen #4, §3, §4]).
    @_spi(Host) public static let willInvalidateFlag = AttributeFlags(rawValue: 0x4)

    /// Attribute flag mask `0x2` passed to `AGSubgraphApply` when removing or reinserting a child subgraph
    /// (`willRemove` / `didReinsert` in Apple's SwiftUICore [O, FASE4 Resumen #3, §3]).
    @_spi(Host) public static let removableFlag = AttributeFlags(rawValue: 0x2)

    /// Combined attribute flag mask `0x6` (`0x2 | 0x4`) passed to `AGSubgraphApply` on immediate removal/invalidation
    /// [O, FASE4 Resumen #3, §3].
    @_spi(Host) public static let willRemoveAndInvalidateFlags = AttributeFlags(rawValue: 0x6)

    /// Attribute flag mask `0x1` passed to `AGSubgraphUpdate` and `AGSubgraphIsDirty` for root output rules
    /// (`AGGraphSetFlags(..., #1)` in 37 sites [O, FASE3 §3]).
    @_spi(Host) public static let updateOutputsFlag = AttributeFlags(rawValue: 0x1)

    /// The mark of what the root draws, which is worked out after everything else that is marked.
    @_spi(Host) public static let drawingFlag = AttributeFlags(rawValue: 0x8)

    /// The mark of view-level preference observers (`onPreferenceChange`), interleaved with layout/drawing to match
    /// SwiftUI [O: AtomicUI/Probes, `order`].
    @_spi(Host) public static let preferenceActionFlag = AttributeFlags(rawValue: 0x10)

    /// The marks of everything but the drawing.
    private static let allButDrawing = AttributeFlags.all.subtracting(drawingFlag)

    /// The marks of everything except drawing and interleaved view preference observers.
    private static let allButDrawingAndPreferences = AttributeFlags.all.subtracting([drawingFlag, preferenceActionFlag])

    private struct PendingTransaction {
        let transaction: Transaction
        let mutation: any GraphMutation
        /// Whether what was written before is taken in on its own, as it was in another transaction.
        var isApart = false
    }

    /// The host's underlying graph data (`GraphHost.Data`).
    @_spi(Host) public private(set) var data: Data

    /// Whether ``instantiateIfNeeded()`` has instantiated the root outputs in `data.rootSubgraph` (`GraphHost.instantiateIfNeeded()`
    /// [O, FASE2 §3.2, §3.3]). Reset to `false` by ``uninstantiate(immediately:)`` and ``invalidate()``.
    @_spi(Host) public private(set) var isInstantiated: Bool = false

    /// Hook invoked once by ``instantiateIfNeeded()`` (`instantiateOutputs()` via vtable in Apple's SwiftUICore
    /// [O, FASE2 §3.3, §4]) to build the root outputs and weak references inside `data.rootSubgraph`.
    @_spi(Host) public var onInstantiateOutputs: ((GraphHost) -> Void)?

    /// Weak references to the root outputs created by ``makeRootView(_:_:)`` in `data.rootSubgraph`
    /// (`AGCreateWeakAttribute` [O, FASE2 §4, DISENO-C3 §2]). Cleared on ``uninstantiate(immediately:)`` and
    /// ``invalidate()``.
    @_spi(Host) public private(set) var rootOutputs = ViewOutputs.Weak()

    /// Whether ``invalidate()`` has already been executed on this host.
    @_spi(Host) public private(set) var isInvalidated: Bool = false

    /// Hook invoked for each attribute matching ``willInvalidateFlag`` (`0x4`) during step 1 (`AGSubgraphApply`) of
    /// ``invalidate()`` [O, FASE2 §1.4, FASE4 §3-4].
    package var onWillInvalidateAttribute: ((AnyAttribute) -> Void)?

    /// Hook invoked right after `AGGraphSetContext(nil)` in ``invalidate()`` [O, FASE2 §1.4].
    package var onDidClearContext: (() -> Void)?

    /// Hook invoked right after `AGGraphInvalidate` (`context.invalidate()`) in ``invalidate()`` [O, FASE2 §1.4].
    package var onDidInvalidateGraphContext: (() -> Void)?

    /// Host properties marked dirty by ``setNeedsUpdate(mayDeferUpdate:values:)`` [O, FASE2 §2.1].
    @_spi(Host) public private(set) var invalidatedProperties: ViewRendererHostProperties = []

    /// The display version counter owned by this host (D1 in DISENO-C8: per host, not process-wide).
    @_spi(Host) public let displayVersionSource = DisplayVersionSource()

    /// Number of times the context's registered update callback (`AGGraphSetUpdateCallback` closure #1 [O, FASE2 §1.3])
    /// has fired.
    @_spi(Host) public private(set) var updateCallbackCount: Int = 0

    /// Optional observer invoked when the context's update callback (`AGGraphSetUpdateCallback` closure #1
    /// [O, FASE2 §1.3]) fires.
    @_spi(Host) public var onUpdateCallback: (() -> Void)?

    private var pendingTransactions: [PendingTransaction] = []
    /// The transaction of the last thing the program wrote, while it waits.
    private var lastWrite: Transaction?
    /// Whether one of those is in an object, which is read as it is and not as it was.
    private var hasObjectWrites = false
    /// Whether the changes are being taken in, or drawn.
    private var isTakingIn = false

    private var lastSerial = 0
    /// A number greater than the ones given before.
    func nextSerial() -> Int {
        lastSerial += 1
        return lastSerial
    }

    /// A virtualized scroll view has requested a layout pass to mount newly visible content.
    @_spi(Host) public private(set) var hasPendingViewportUpdate = false

    /// What waits for the changes made with it to be drawn.
    var actionsAfterDrawing: [() -> Void] = []

    /// Runs `action` once what has changed up to now is drawn, with the transaction of the caller.
    func enqueueAfterDrawing(_ action: @escaping () -> Void) {
        actionsAfterDrawing.append(action)
        // It has to be drawn again even if nothing changed.
        asyncTransaction(_currentTransaction) { _ in }
    }

    func enqueueViewportUpdate(_ action: @escaping (GraphHost) -> Void) {
        hasPendingViewportUpdate = true
        asyncTransaction(Transaction(), action)
    }

    /// Whether there are queued asynchronous transactions waiting for ``flushTransactions()``.
    @_spi(Host) public var hasPendingTransactions: Bool {
        !pendingTransactions.isEmpty
    }

    /// Whether `globalSubgraph` or any of its descendants has dirty flagged attributes (`GraphHost.needsTransaction`,
    /// `AGSubgraphIsDirty` [O, FASE2 §3.3, FASE4 §1]).
    @_spi(Host) public var needsTransaction: Bool {
        data.globalSubgraph.isDirty(flags: .all)
    }

    /// Creates a `GraphHost` over `data`, registering the update callback (`AGGraphSetUpdateCallback`, closure #1 with
    /// weak reference to `self`) and the opaque context pointer (`AGGraphSetContext`) (`GraphHost.init(data:)`,
    /// `0x1e7679888` [O, FASE2 §1.3]).
    @_spi(Host) public init(data: Data) {
        thread = .current
        self.data = data
        data.context.context = UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque())
        data.context.setUpdateCallback { [weak self] in
            guard let self else { return }
            self.handleUpdateCallback()
        }
        // A state of another host that this one reads has changed.
        data.context.setInvalidationCallback { [weak self] _ in self?.onTransactionEnqueued?() }
    }

    /// Convenience initializer that creates a new `Data` on `sharedGraph` and wraps it in a `GraphHost`.
    @_spi(Host) public convenience init(sharedGraph: Graph = Graph()) {
        self.init(data: Data(sharedGraph: sharedGraph))
    }

    deinit {
        invalidate()
    }

    /// The one that the host is used from.
    let thread: HostThread

    // MARK: - Destruction and Uninstantiation (FASE2 §1.4, FASE4 §4)

    /// Invalidates the host following `GraphHost.invalidate()` (`0x1e767dbc8`, called from `GraphHost.deinit`
    /// `0x1e767a1ac` [O, FASE2 §1.4, FASE4 §4]):
    /// 1. `AGSubgraphApply(0x4)` (`forEach(in: globalSubgraph, flags: AttributeFlags(rawValue: 0x4))`)
    /// 2. `Update.begin()`
    /// 3. `AGSubgraphInvalidate(globalSubgraph)`
    /// 4. `AGGraphSetContext(nil)` (`context.context = nil`)
    /// 5. `AGGraphInvalidate` (`context.invalidate()`)
    /// 6. `Update.end()`
    @_spi(Host) public func invalidate() {
        guard !isInvalidated else { return }
        endLifecycle()
        isInvalidated = true
        isInstantiated = false
        rootOutputs = ViewOutputs.Weak()
        pendingTransactions.removeAll()
        lastWrite = nil
        hasObjectWrites = false
        data.invalidate(
            onWillInvalidateAttribute: onWillInvalidateAttribute,
            onDidClearContext: onDidClearContext,
            onDidInvalidateGraphContext: onDidInvalidateGraphContext
        )
    }

    /// Uninstantiates the child `rootSubgraph` and recreates a fresh child subgraph under `globalSubgraph` so the host
    /// can be re-instantiated while the 7 global inputs survive (`GraphHost.uninstantiate(immediately:)`, `0x1e767e620`
    /// [O, FASE2 §1.4, §4, FASE4 §2, §4]).
    @_spi(Host) public func uninstantiate(immediately: Bool = true) {
        guard !isInvalidated else { return }
        isInstantiated = false
        rootOutputs = ViewOutputs.Weak()
        let graph = data.graph
        let oldRoot = data.rootSubgraph
        let global = data.globalSubgraph
        guard global.isValid, oldRoot.isValid else { return }

        oldRoot.forEach(GraphHost.removableFlag) { attribute in
            onWillInvalidateAttribute?(attribute)
        }
        global.removeChild(oldRoot)

        let finishInvalidation = { [weak self] in
            guard oldRoot.isValid else { return }
            oldRoot.forEach(GraphHost.willInvalidateFlag) { attribute in
                self?.onWillInvalidateAttribute?(attribute)
            }
            oldRoot.invalidate()
        }

        if immediately {
            finishInvalidation()
        } else {
            Update.enqueueAction(finishInvalidation)
        }

        let newChild = GraphHost.inScope(of: global, in: graph) {
            data.makeChildSubgraph(parent: global)
        }
        data.rootSubgraph = newChild
    }

    /// Recovers the `GraphHost` stored in `context.context` (`AGGraphGetContext` [O, FASE2 §1.3]), or `nil` if cleared.
    @_spi(Host) public static func from(context: GraphContext) -> GraphHost? {
        guard let raw = context.context else { return nil }
        return Unmanaged<GraphHost>.fromOpaque(raw).takeUnretainedValue()
    }

    /// Closure #1 of `GraphHost.init(data:)` (`0x1e767da7c` [O, FASE2 §1.3]): invoked by the engine when a top-level
    /// rule read drains a pending `setNeedsUpdate` flag on this host's `GraphContext`.
    private func handleUpdateCallback() {
        updateCallbackCount += 1
        onUpdateCallback?()
    }

    // MARK: - Updates and Transactions (FASE2 §2-3)

    /// Marks `values` as invalidated on this host and raises `needsUpdate` on the host's `GraphContext`
    /// (`GraphHost.setNeedsUpdate(mayDeferUpdate:values:)`, `0x1e767dec0`, the single call site of
    /// `AGGraphSetNeedsUpdate` in SwiftUICore [O, FASE2 §2.1]).
    ///
    /// Does not invoke the update callback immediately; the engine drains the callback on the next top-level rule read.
    @_spi(Host) public func setNeedsUpdate(
        mayDeferUpdate: Bool = true,
        values: ViewRendererHostProperties = []
    ) {
        _ = mayDeferUpdate
        invalidatedProperties.formUnion(values)
        data.context.setNeedsUpdate()
    }

    /// Enqueues an asynchronous transaction mutation (`GraphHost.asyncTransaction(_:id:mutation:style:)`,
    /// `0x1e767a3b8` [O, FASE2 §2.3]).
    ///
    /// In Apple's SwiftUICore, state and preference bridge invalidations enter through `asyncTransaction` rather than
    /// `setNeedsUpdate`.
    @_spi(Host) public func asyncTransaction<M: GraphMutation>(
        _ transaction: Transaction = Transaction(),
        mutation: M
    ) {
        pendingTransactions.append(PendingTransaction(transaction: transaction, mutation: mutation))
        onTransactionEnqueued?()
    }

    /// Enqueues what the program writes, in the transaction there is now. What it writes in different transactions is
    /// taken in one after another, so that each goes from what the one before left and is animated its own way. An object
    /// is about to change and how it was is kept nowhere, so what waits from another transaction, a state or another
    /// object, is taken in now, while the object can still be read as it was.
    func enqueueWrite<M: GraphMutation>(_ mutation: M, isAboutToHappen: Bool = false) {
        let transaction = _currentTransaction
        var isApart = lastWrite.map { !$0.goesTogether(with: transaction) } ?? false
        if isApart, isAboutToHappen, takeInChanges() { isApart = false }
        lastWrite = transaction
        if isAboutToHappen, !hasObjectWrites {
            // Before it is one of those that wait, so that it is not there twice.
            GraphHost.withObjectWrites.append(WeakHost(host: self))
            hasObjectWrites = true
        }
        pendingTransactions.append(
            PendingTransaction(transaction: transaction, mutation: mutation, isApart: isApart))
        onTransactionEnqueued?()
    }

    private struct WeakHost {
        weak var host: GraphHost?
    }

    /// The hosts with something written in an object that is still to be taken in, for each thread. Those that took it
    /// in since they were added are left out.
    private static let objectWrites = ThreadLocal<[WeakHost]>()

    /// How many hosts of this thread are waiting to take in what was written in objects, the gone ones included.
    package static var objectWritesWaitingForTesting: Int { objectWrites.value?.count ?? 0 }

    private static var withObjectWrites: [WeakHost] {
        get { (objectWrites.value ?? []).filter { $0.host?.hasObjectWrites == true } }
        set { objectWrites.value = newValue.isEmpty ? nil : newValue }
    }

    /// Takes in what was written in objects before `transaction` starts to change them again: how they were is not
    /// kept anywhere.
    static func takeInObjectWrites(before transaction: Transaction) {
        let waiting = withObjectWrites
        guard !waiting.isEmpty else { return }
        for case let host? in waiting.map(\.host) where host.lastWrite?.goesTogether(with: transaction) == false {
            host.takeInChanges()
        }
    }

    /// Takes in what is waiting, and runs what has to be done about it, without drawing it on the screen.
    ///
    /// - Returns: Whether it could be done now.
    @discardableResult
    private func takeInChanges() -> Bool {
        guard isInstantiated, !isInvalidated, !isTakingIn, !Graph.isUpdating else { return false }
        Update.begin()
        defer { Update.end() }
        flushTransactions()
        drawInBetween()
        runLifecycleEvents()
        return true
    }

    /// Computes what there is now, before the changes of the next transaction.
    private func drawInBetween() {
        let wasTakingIn = isTakingIn
        isTakingIn = true
        defer { isTakingIn = wasTakingIn }
        let token = Graph.clearUpdate()
        defer { Graph.setUpdate(token) }
        updateOutputs(at: data.time.value)
        noteLifecycle()
        presentation?.show()
    }

    /// Enqueues a closure-backed asynchronous transaction mutation.
    @_spi(Host) public func asyncTransaction(
        _ transaction: Transaction = Transaction(),
        _ body: @escaping (GraphHost) -> Void
    ) {
        asyncTransaction(transaction, mutation: ClosureGraphMutation(body))
    }

    /// Applies all queued asynchronous transactions in FIFO order and advances `transactionSeed` per transaction
    /// (`GraphHost.flushTransactions()`, called in step 2 of `ViewRendererHost.render` [O, FASE2 §2.3, §3.1]).
    @_spi(Host) public func flushTransactions() {
        let wasTakingIn = isTakingIn
        isTakingIn = true
        defer { isTakingIn = wasTakingIn }
        var passes = 0
        while !pendingTransactions.isEmpty && passes < 8 {
            passes += 1
            let queued = pendingTransactions
            hasPendingViewportUpdate = false
            pendingTransactions.removeAll(keepingCapacity: true)
            lastWrite = nil
            hasObjectWrites = false
            for entry in queued {
                if entry.isApart, isInstantiated { drawInBetween() }
                data.transaction.value = entry.transaction
                changeValues = entry.transaction.values
                changeCompletions.formUnion(entry.transaction.completions)
                if let animation = entry.transaction.animation, !entry.transaction.disablesAnimations {
                    changeAnimation = animation
                }
                let nextTxSeed = data.transactionSeed.value.advancing()
                data.transactionSeed.value = nextTxSeed
                entry.mutation.apply(to: self)
            }
        }
    }

    /// Enqueues a continuation action on `Update` (`GraphHost.continueTransaction(_:)`, `0x1e767b550` ->
    /// `Update.enqueueAction` `0x1e767b77c` [O, FASE2 §2.3]).
    ///
    /// When invoked while an update pass (`updateOutputs`) is running, the queued action runs during
    /// `Update.dispatchActions()` in ``render(at:readOutputs:)`` and, if it dirties any flagged attribute in
    /// `globalSubgraph`, triggers an immediate retry pass in the same `render` bracket [O, FASE2 §3.1].
    @_spi(Host) public func continueTransaction(_ action: @escaping (GraphHost) -> Void) {
        Update.enqueueAction { [weak self] in
            guard let self, !self.isInvalidated else { return }
            action(self)
        }
    }

    /// Instantiates the root outputs in `data.rootSubgraph` if not already instantiated (`GraphHost.instantiateIfNeeded()`,
    /// `0x1e7679af0` -> `instantiateOutputs()` [O, FASE2 §3.2, §3.3, §4]).
    @_spi(Host) public func instantiateIfNeeded() {
        guard !isInvalidated, !isInstantiated else { return }
        isInstantiated = true
        onInstantiateOutputs?(self)
    }

    /// Writes `time` into the root time input (`ViewGraph.beginNextUpdate(at:)`, `0x1e7a3cd34` [O, FASE2 §3.2]).
    ///
    /// In Apple's binary, `beginNextUpdate(at:)` reads/writes time and calls `AGGraphGetCounter` (`0x1e7a3ceb8`, selector [?]).
    @_spi(Host) public func beginNextUpdate(at time: Time) {
        if data.time.value != time {
            data.time.value = time
        }
        _ = data.graph.counter(for: .updates)
    }

    /// Runs `beginNextUpdate(at:)` followed by the synchronous output update pass:
    /// `instantiateIfNeeded()`, advance `updateSeed`, and `AGSubgraphUpdate` on `globalSubgraph`
    /// (`ViewGraph.updateOutputs(at:)` `0x1e7a36e9c` -> `beginNextUpdate(at:)` + `updateOutputs(async: false)`
    /// `0x1e7a3cf18` [O, FASE2 §3.2]).
    @_spi(Host) public func updateOutputs(at time: Time) {
        updateAllButDrawing(at: time)
        if hasViewPreferenceReaders, defersShapePaths { _ = updatePreferenceActions() }
        updateDrawing()
    }

    private func updateAllButDrawing(at time: Time) {
        beginNextUpdate(at: time)
        instantiateIfNeeded()
        let nextUpdateSeed = data.updateSeed.value.advancing()
        data.updateSeed.value = nextUpdateSeed
        let flags = (hasViewPreferenceReaders && defersShapePaths) ? Self.allButDrawingAndPreferences : Self.allButDrawing
        data.globalSubgraph.update(flags: flags)
    }

    @discardableResult
    private func updatePreferenceActions() -> Bool {
        let subgraph = data.globalSubgraph
        guard subgraph.isDirty(flags: Self.preferenceActionFlag) else { return false }
        subgraph.update(flags: Self.preferenceActionFlag)
        return true
    }

    /// Works out the drawing, once all the rest is. SwiftUI does it in this order too.
    private func updateDrawing() {
        hasPresentedDeferredPaths = false
        let subgraph = data.globalSubgraph
        let followUpFlags = (hasViewPreferenceReaders && defersShapePaths) ? Self.allButDrawingAndPreferences : Self.allButDrawing
        while subgraph.isDirty(flags: Self.drawingFlag) {
            subgraph.update(flags: Self.drawingFlag)
            // The views that are made as others are placed, such as rows, have outputs of their own.
            subgraph.update(flags: followUpFlags)
        }
    }

    /// Reads a root output `WeakAttribute` (`AGGraphGetWeakValue`, called at the end of `ViewRendererHost.render` closure #2
    /// `0x1e7a32d70` after `updateOutputs` [O, FASE2 §3.1]).
    @_spi(Host) public func readWeakRootOutput<Value>(_ output: WeakAttribute<Value>) -> Value? {
        if hasDeferredPaths, hasPresentedDeferredPaths, var list = output.value as? DisplayList {
            for index in list.items.indices where list.items[index].hasDeferredPath {
                list.items[index].resolveDeferredPath()
            }
            return list as? Value
        }
        return output.value
    }

    /// Reads the root output registered for `key` in ``rootOutputs`` via `AGGraphGetWeakValue` (`readWeakRootOutput`)
    /// [O, FASE2 §3.1, DISENO-C3 §4].
    ///
    /// Note on `update(_:flags:)` (`DISENO-C3 §4.4, §7.2`): in `SwiftAttributeGraph`, `AttributeFlags.all` is `0xFF`,
    /// which updates any attribute whose flags have at least one bit in `0x01...0xFF` (including ``updateOutputsFlag``
    /// `0x1`) and skips attributes with flags `0` (`(0 & 0xFF) == 0` [O]). Therefore ``updateOutputs(at:)`` and
    /// ``runTransaction(_:_:)`` already evaluate all `0x1`-flagged root outputs before `readOutputs` runs.
    @_spi(Host) public func readRootOutput<K: ViewOutputKey>(for key: K.Type) -> K.Value? {
        guard let weakOutput = rootOutputs[key] else { return nil }
        return readWeakRootOutput(weakOutput)
    }

    /// The animation of the changes applied since it was last taken.
    private var changeAnimation: Animation?
    /// The values under transaction keys of the last change.
    private var changeValues = TransactionValues()
    private var changeCompletions = TransactionCompletions()

    /// The animation that the changes applied since the last call were made with, if any.
    @_spi(Host) public func takeChangeAnimation() -> Animation? {
        takeChangeTransaction().animation
    }

    /// The transaction the changes since the last call were made in: its animation and its keys' values.
    @_spi(Host) public func takeChangeTransaction() -> Transaction {
        defer {
            changeAnimation = nil
            changeValues = TransactionValues()
            changeCompletions = TransactionCompletions()
        }
        var transaction = Transaction(animation: changeAnimation)
        transaction.values = changeValues
        transaction.completions = changeCompletions
        return transaction
    }

    /// Whether a geometry reader has just learned its size, so that what is drawn was built without it.
    var hasNewReaders = false

    /// The views that asked to hear about their life, see `processLifecycle()`.
    var lifecycle: [ObjectIdentifier: LifecycleState] = [:]
    /// Those that are gone and still on their way out.
    var leaving: [ObjectIdentifier: LifecycleState] = [:]
    /// Dynamic containers whose removal-order child lists need finalizing or flushing at the end of a pass.
    private var pendingRemovalGroups: [RemovalGroup] = []

    func notePendingRemovalGroup(_ group: RemovalGroup) {
        pendingRemovalGroups.append(group)
    }

    func flushRemovalGroups() {
        guard !pendingRemovalGroups.isEmpty else { return }
        let groups = pendingRemovalGroups
        pendingRemovalGroups.removeAll()
        for group in groups { group.flush() }
    }
    /// What waits for the views on their way out to be gone from the screen, with the last of them.
    private var departures: [(last: Int?, action: () -> Void)] = []
    /// Whether views that are gone may still be on the screen for a while.
    var showsDepartures: Bool { presentation != nil }

    /// Runs `action` once what goes away with the changes being taken in is not on the screen any more.
    func whenDeparturesEnd(_ action: @escaping () -> Void) { departures.append((nil, action)) }

    /// Runs what was waiting for views that are not on their way out any more. Call it after showing the drawing.
    func endDepartures() {
        guard !departures.isEmpty else { return }
        let leaving = presentation?.leaving()
        var done: [() -> Void] = []
        departures = departures.compactMap { departure in
            guard let leaving else { done.append(departure.action); return nil }
            let last = departure.last ?? leaving.upperBound
            if last < leaving.lowerBound { done.append(departure.action); return nil }
            return (last, departure.action)
        }
        for action in done { action() }
    }
    var hasDepartures: Bool { !departures.isEmpty }

    /// What has to be told to the views.
    /// Deferred lifecycle batches (`actions` run before `disappears`, flushing any synchronous `onChange` in between).
    var lifecycleEvents: [(actions: [() -> Void], disappears: [() -> Void])] = []
    /// Carries on the drags that begin here, as those of the system do, and returns whether it did. Then the host hears no
    /// more of the pointer until the next press, and of the drag, when it is over a view here, by `send(drag:)`.
    @_spi(Host) public var beginDrag: ((_DragSession) -> Bool)?
    /// Who shows the drawings with their animations, if anyone.
    @_spi(Host) public var presentation: DrawingPresentation?

    /// Called when something is waiting for the next render, such as a state written by a task.
    @_spi(Host) public var onTransactionEnqueued: (() -> Void)?

    /// State of the pointer between events, see `send(_:)`.
    var pointerState = PointerState()

    /// The size of the area the root view is shown in, or `nil` to draw it at its ideal size.
    @_spi(Host) public private(set) var viewportSize: LayoutSize?
    private var viewportInput: Attribute<LayoutSize?>?
    /// The size of the area the root view is shown in, followed by what reads it.
    var viewportExtent: LayoutSize { viewportInput?.value ?? viewportSize ?? .zero }

    /// Changes the area the root view is shown in. The view is proposed that size and centred in it.
    @_spi(Host) public func setViewportSize(_ size: LayoutSize?) {
        guard size != viewportSize else { return }
        viewportSize = size
        viewportInput?.value = size
    }

    @_spi(Host) public private(set) var rootOrigin = LayoutPoint.zero
    private var rootOriginInput: Attribute<LayoutPoint>?

    /// Says where the root view is, from the top left corner of its window with the title bar: the global coordinate
    /// space starts there [O: 28 points down in a titled window whose content is under the bar].
    @_spi(Host) public func setRootOrigin(_ origin: LayoutPoint) {
        guard origin != rootOrigin else { return }
        rootOrigin = origin
        rootOriginInput?.value = origin
    }

    /// The room at the edges of the root view that is behind something else, such as the title bar of its window.
    @_spi(Host) public private(set) var safeArea = LayoutInsets.zero
    private var safeAreaInput: Attribute<LayoutInsets>?

    /// Keeps the root view out of `insets`, but for what ignores the safe area.
    @_spi(Host) public func setSafeArea(_ insets: LayoutInsets) {
        guard insets != safeArea else { return }
        safeArea = insets
        safeAreaInput?.value = insets
    }

    private let lazyRecord = LazyDrawing.Record()
    private var drawsHiddenInput: Attribute<Bool>?

    /// The time of the frame being drawn, for what moves step by step, or `nil` when nobody draws one after another.
    @_spi(Host) public var animationTime: Double?
    private var movingScrolls: [ObjectIdentifier: LazyScroll] = [:]

    /// The frame counts of the values on their way to others, which move again when these change.
    private var movingValues: [UInt64: WeakAttribute<UInt64>] = [:]

    /// Whether a scroll view or a value is on its way somewhere and needs another frame.
    @_spi(Host) public var isMoving: Bool { !movingScrolls.isEmpty || !movingValues.isEmpty }

    /// The animation of the changes being drawn.
    var currentChangeAnimation: Animation? { changeAnimation }

    /// The transaction of the changes being drawn.
    var currentChangeTransaction: Transaction {
        var transaction = Transaction(animation: changeAnimation)
        transaction.values = changeValues
        return transaction
    }

    /// Moves the scroll views and the values that are on their way to where they are at `time`.
    @_spi(Host) public func advanceMotions(at time: Double) {
        animationTime = time
        movingScrolls = movingScrolls.filter { $0.value.step() }
        guard !movingValues.isEmpty else { return }
        let values = movingValues.values
        // The ones that still move ask for the next frame when they are worked out.
        movingValues = [:]
        for tick in values { tick.attribute?.value &+= 1 }
    }

    func keepMoving(_ tick: WeakAttribute<UInt64>) {
        if let id = tick.attribute?.id { movingValues[id] = tick }
    }

    func keepMoving(_ scroll: LazyScroll) { movingScrolls[ObjectIdentifier(scroll)] = scroll }

    // MARK: - The next update (`ViewGraph.nextUpdate.views`)

    /// The bodies that asked to be worked out again at a date, such as that of a `TimelineView`, with the date.
    private var wakes: [UInt64: (tick: WeakAttribute<UInt64>, date: Date)] = [:]

    func wake(_ tick: WeakAttribute<UInt64>, at date: Date) {
        guard let id = tick.attribute?.id else { return }
        wakes[id] = (tick, date)
    }

    /// When the views asked to be worked out again, the nearest, or `nil` when they did not: SwiftUI's
    /// `ViewGraph.nextUpdate.views.time`, which its hosting views turn into a display link, or into a timer when it is
    /// far. What moves step by step asks for the next frame, which is now.
    @_spi(Host) public var nextUpdate: Date? {
        if isMoving { return .distantPast }
        return wakes.values.lazy.map(\.date).min()
    }

    /// Whether a view asked to be worked out again for a date that the frame shown at `date` reaches.
    @_spi(Host) public func wakesViews(shownAt date: Date) -> Bool {
        wakes.values.contains { $0.date <= date }
    }

    /// When the frame being worked out will be shown, as the hosting view last said.
    private(set) var frameDate: Date?

    /// Works out again the bodies that asked for a date that the frame shown at `date` has reached.
    @_spi(Host) public func wakeViews(shownAt date: Date) {
        frameDate = date
        guard !wakes.isEmpty else { return }
        let due = wakes.filter { $0.value.date <= date }
        for (id, wake) in due {
            wakes[id] = nil
            wake.tick.attribute?.value &+= 1
        }
        // Those whose body is gone ask for nothing.
        wakes = wakes.filter { $0.value.tick.attribute != nil }
    }
    func stopMoving(_ scroll: LazyScroll) {
        if !movingScrolls.isEmpty { movingScrolls[ObjectIdentifier(scroll)] = nil }
    }

    /// Whether the views that lazy stacks leave out are drawn too, as an animation that moves them needs.
    @_spi(Host) public private(set) var drawsHiddenViews = false

    /// Draws the views that lazy stacks left out as they are now, when a change with an animation is waiting, so that
    /// it can move them from where they were.
    ///
    /// - Returns: Whether there is a new drawing.
    @_spi(Host) public func drawHiddenViewsBeforeAnimating(at time: Time) -> Bool {
        guard !drawsHiddenViews, lazyRecord.hasHidden, pendingTransactions.contains(where: {
            $0.transaction.animation != nil && !$0.transaction.disablesAnimations
        }) else { return false }
        setDrawsHiddenViews(true, at: time)
        return true
    }

    /// Leaves out again the views that lazy stacks do not show.
    ///
    /// - Returns: Whether there is a new drawing.
    @_spi(Host) public func stopDrawingHiddenViews(at time: Time) -> Bool {
        guard drawsHiddenViews else { return false }
        setDrawsHiddenViews(false, at: time)
        return true
    }

    private func setDrawsHiddenViews(_ draws: Bool, at time: Time) {
        drawsHiddenViews = draws
        drawsHiddenInput?.value = draws
        Update.begin()
        defer { Update.end() }
        let token = Graph.clearUpdate()
        defer { Graph.setUpdate(token) }
        updateOutputs(at: time)
    }

    /// Host preference keys requested by the enclosing platform host, or `nil` to accept all keys (headless tests)
    /// [O: AtomicUI/Probes, `order`, `SwiftUICore` `PreferencesInputs` / `HostPreferencesTransform`].
    private var hostPreferenceKeyIDs: Set<ObjectIdentifier>?
    /// Whether any view in this host wrote or transformed a host-requested preference key.
    var hasHostPreferences = false
    /// Whether any view in this host reads a preference via `onPreferenceChange` or preference overlays.
    var hasViewPreferenceReaders = false
    /// Whether this host has finished its initial render pass (used to match SwiftUI's initial vs update interleaving
    /// of `onPreferenceChange` with layout).
    private var hasCompletedInitialRender = false
    /// Whether custom `Shape.path(in:)` is deferred until presentation/rasterization (enabled when hosted by a
    /// platform view that renders the finalized display list after lifecycle actions and host preferences)
    /// [O: AtomicUI/Probes, `order`].
    var defersShapePaths = false
    /// Whether any custom `Shape` in this host produced a deferred path requiring resolution at presentation time.
    @_spi(Host) public var hasDeferredPaths = false
    /// Whether the current display list's deferred paths have been presented and resolved.
    @_spi(Host) public var hasPresentedDeferredPaths = false

    /// Restricts root host preference evaluation to `keys`, matching SwiftUI's `hostPreferenceKeys` filtering so
    /// preferences nobody reads are not evaluated [O: AtomicUI/Probes, `order`].
    @_spi(Host) public func registerHostPreferences(_ keys: [ObjectIdentifier]) {
        hostPreferenceKeyIDs = Set(keys)
        defersShapePaths = true
    }

    func wantsHostPreference(_ id: ObjectIdentifier) -> Bool {
        hostPreferenceKeyIDs?.contains(id) ?? true
    }

    /// The regions of the last drawing, see `hitRegions()`.
    var placedRegions: (items: [DisplayListItem], regions: [PlacedRegion])?

    /// Builds the root view input (`External<V>`) and its outputs inside `data.rootSubgraph` following the FASE4 §3
    /// owner-scope pattern (`GraphHost.inScope`), marks all returned output attributes with ``updateOutputsFlag``
    /// (`0x1`, `AGGraphSetFlags(#1)` [O, FASE3 §3]), and the one that is drawn with ``drawingFlag``, and stores weak
    /// references in ``rootOutputs``
    /// (`AGCreateWeakAttribute` [O, FASE2 §4, DISENO-C3 §2]).
    @discardableResult
    @_spi(Host) public func makeRootView<V>(
        _ view: V,
        _ make: (GraphValue<V>, ViewInputs) -> ViewOutputs
    ) -> ViewOutputs {
        let graph = data.graph
        let rootSubgraph = data.rootSubgraph
        return GraphHost.inScope(of: rootSubgraph, in: graph) {
            let input = Attribute(value: view)
            // A root that is several views stacks them.
            let inputs = ViewInputs(base: GraphInputs(host: self), owner: rootSubgraph).arranged(nil)
            var outputs = make(GraphValue(value: input), inputs)
            if let layout = outputs[LayoutOutputKey.self] {
                let viewport = Attribute(value: viewportSize)
                viewportInput = viewport
                let origin = Attribute(value: rootOrigin)
                rootOriginInput = origin
                let safeArea = Attribute(value: self.safeArea)
                safeAreaInput = safeArea
                let drawsHidden = Attribute(value: drawsHiddenViews)
                drawsHiddenInput = drawsHidden
                outputs[DisplayListOutputKey.self] = makeViewportDisplayList(
                    in: rootSubgraph, layout: layout, viewport: viewport, origin: origin, safeArea: safeArea,
                    drawsHidden: drawsHidden, record: lazyRecord)
            }
            let drawing = outputs[DisplayListOutputKey.self]?.erased
            let preferences = outputs[PreferenceOutputKey.self]?.erased
            let viewPreferences = outputs[ViewPreferenceOutputKey.self]?.erased
            for attribute in outputs.all where attribute != preferences && attribute != viewPreferences {
                attribute.flags = attribute == drawing ? GraphHost.drawingFlag : GraphHost.updateOutputsFlag
            }
            self.rootOutputs = outputs.mapToWeak()
            // On initial mount, host preferences are read before the first layout/drawing pass, matching SwiftUI's
            // initial ViewGraph updatePreferences() before layout [O: AtomicUI/Probes, `order`].
            if defersShapePaths {
                _ = outputs[PreferenceOutputKey.self]?.value
            }
            return outputs
        }
    }

    /// Executes a complete render update transaction following `ViewRendererHost.render(interval:updateDisplayList:targetTimestamp:)`
    /// (`0x1e7a2fc58`, closures #1 `0x1e7a32720` and #2 `0x1e7a32b90` [O, FASE2 §3.1]):
    /// 1. `Update.begin()`
    /// 2. `flushTransactions()`
    /// 3. `AGGraphClearUpdate()`
    /// 4. `updateGraph()`: `Update.dispatchActions()`, `updateOutputs(at:)`, `Update.dispatchActions()`; if a dispatched
    ///    continuation action (`continueTransaction`) dirtied the subgraph (`AGSubgraphIsDirty` / `needsTransaction`), or
    ///    an action wrote a state,
    ///    repeats `updateOutputs(at:)` and `Update.dispatchActions()` (bounded iterative loop, [?] exact retry cap in Apple),
    ///    then works out the drawing and reads the root output via `readOutputs` (`AGGraphGetWeakValue`
    ///    [O, FASE2 §3.1]).
    /// 5. `AGGraphSetUpdate(token)`
    /// 6. `Update.end()`
    @discardableResult
    @_spi(Host) public func render<Result>(
        at time: Time,
        readOutputs: (GraphHost) -> Result
    ) -> Result {
        Update.begin()
        defer { Update.end() }

        flushTransactions()

        let wasTakingIn = isTakingIn
        isTakingIn = true
        defer { isTakingIn = wasTakingIn }
        let token = Graph.clearUpdate()
        defer { Graph.setUpdate(token) }

        Update.dispatchActions()
        updateAllButDrawing(at: time)
        Update.dispatchActions()

        let interleavePreferences = hasViewPreferenceReaders && defersShapePaths
        let behindFlags = interleavePreferences ? Self.allButDrawingAndPreferences : Self.allButDrawing
        var retries = 0, drawings = 0
        let maxRetries = 8
        var ranPreferenceActions = false
        if interleavePreferences, hasCompletedInitialRender {
            ranPreferenceActions = updatePreferenceActions()
        }
        while true {
            let isBehind = data.globalSubgraph.isDirty(flags: behindFlags)
            // What those actions wrote is in the first drawing. What is written because of it waits for the next one.
            if retries < maxRetries, isBehind || ((drawings == 0 || ranPreferenceActions) && hasPendingTransactions) {
                retries += 1
                ranPreferenceActions = false
                flushTransactions()
                updateAllButDrawing(at: time)
                if interleavePreferences {
                    ranPreferenceActions = updatePreferenceActions()
                }
                if !ranPreferenceActions {
                    Update.dispatchActions()
                }
                continue
            } else if !isBehind, drawings <= maxRetries, data.globalSubgraph.isDirty(flags: Self.drawingFlag) {
                drawings += 1
                updateDrawing()
                if interleavePreferences, !ranPreferenceActions {
                    ranPreferenceActions = updatePreferenceActions()
                }
            } else if !isBehind, interleavePreferences, data.globalSubgraph.isDirty(flags: Self.preferenceActionFlag) {
                ranPreferenceActions = updatePreferenceActions()
            } else {
                break
            }
            Update.dispatchActions()
        }
        hasCompletedInitialRender = true

        return readOutputs(self)
    }

    /// Runs a synchronous transaction: flushes any queued transactions, calling `instantiateIfNeeded()`, writes
    /// `transaction`, advances `transactionSeed` and `updateSeed`, applies `body`, and updates `globalSubgraph`
    /// (`GraphHost.runTransaction(_:do:id:)` / `runTransaction()`, `0x1e767ef4c` / `0x1e767f178` [O, FASE2 §3.3]).
    @_spi(Host) public func runTransaction(
        _ transaction: Transaction = Transaction(),
        _ body: (GraphHost) -> Void = { _ in }
    ) {
        flushTransactions()
        instantiateIfNeeded()
        data.transaction.value = transaction
        let nextTxSeed = data.transactionSeed.value.advancing()
        data.transactionSeed.value = nextTxSeed
        body(self)
        let nextUpdateSeed = data.updateSeed.value.advancing()
        data.updateSeed.value = nextUpdateSeed
        data.globalSubgraph.update(flags: Self.allButDrawing)
        if hasViewPreferenceReaders { _ = updatePreferenceActions() }
        updateDrawing()
    }

    /// Reads a root output attribute inside the `ClearUpdate` / `SetUpdate` outer render bracket after flushing queued
    /// transactions (`ViewRendererHost.render` steps 2-5: `flushTransactions; ClearUpdate; updateGraph; SetUpdate`
    /// [O, FASE2 §3.1]).
    ///
    /// Reading a rule attribute at the top level drains the context's pending update callback if `setNeedsUpdate` was
    /// called [O, FASE2 §3, §5].
    @_spi(Host) public func readRootOutput<Value>(_ output: Attribute<Value>) -> Value {
        flushTransactions()
        let token = Graph.clearUpdate()
        defer { Graph.setUpdate(token) }
        return output.value
    }

    // MARK: - Root Input Setters (FASE2 §3.2, FASE5 §2)

    /// Writes `time` into the root `data.time` input (`ViewGraph.beginNextUpdate(at:)` [O, FASE2 §3.2]).
    @_spi(Host) public func setTime(_ time: Time) {
        data.time.value = time
    }

    /// Writes `environment` into the root `data.environment` input (`GraphHost.setEnvironment(_:)`, `0x1e767ad30`
    /// [O, FASE5 §2]).
    @_spi(Host) public func setEnvironment(_ environment: EnvironmentValues) {
        let cleaned = environment.removingTracker()
        let current = data.environment.value
        guard !current.propertyList.isIdentical(to: cleaned.propertyList) else { return }
        if !data.environment.setValue(cleaned) {
            var sentinel = EnvironmentValues()
            sentinel.seed = (cleaned.seed == Int.min) ? 0 : Int.min
            _ = data.environment.setValue(sentinel)
            _ = data.environment.setValue(cleaned)
        }
    }

    /// Writes `isHidden` into the root `data.isHiddenForReuse` input [O, FASE5 §2].
    @_spi(Host) public func setHiddenForReuse(_ isHidden: Bool) {
        data.isHiddenForReuse.value = isHidden
    }

    /// Writes `keys` into the root `data.hostPreferenceKeys` input (`GraphHost.addPreference` / `removePreference`
    /// [O, FASE2 §3.3]).
    @_spi(Host) public func setHostPreferenceKeys(_ keys: PreferenceKeys) {
        data.hostPreferenceKeys.value = keys
    }

    // MARK: - Subgraph Scope Pattern (FASE4 §2/§3)

    /// Executes `body` with `subgraph` installed as `Subgraph.current` and update state cleared (`ClearUpdate;
    /// GetCurrent; SetCurrent(subgraph); body(); SetCurrent(previous); SetUpdate` [O, FASE4 §2/§3]).
    ///
    /// In `SwiftAttributeGraph`, setting `Subgraph.current = nil` clears the thread-local getter without restoring
    /// `graph.currentSubgraph`, so when `previous` is `nil` we restore `graph.rootSubgraph` first and then clear
    /// `Subgraph.current` to `nil`.
    @_spi(Host) public static func inScope<T>(of subgraph: Subgraph, in graph: Graph, _ body: () -> T) -> T {
        let token = Graph.clearUpdate()
        let previous = Subgraph.current
        Subgraph.current = subgraph
        defer {
            if let previous, previous.isValid {
                Subgraph.current = previous
            } else {
                Subgraph.current = graph.rootSubgraph
                Subgraph.current = nil
            }
            Graph.setUpdate(token)
        }
        return body()
    }
}
