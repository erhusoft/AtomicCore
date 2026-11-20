import SwiftAttributeGraph

/// A stateful rule that evaluates a single display list item [O, FASE8 §1 #13, §2.2 `ShapeStyledDisplayList`].
///
/// Inputs:
/// - Geometry and identity that do not affect content seed: `position`, `containerPosition`, `view`
/// - Visual content properties that do affect content seed: `styles`, `size`, `environment`, `transform`, `insets`
///
/// On each execution:
/// 1. Increments `versionSource` to advance the host-owned display version (D1).
/// 2. Reads all inputs to register dependencies.
/// 3. Checks if any content inputs changed using `anyInputsChanged(excluding: [position, containerPosition, view])`.
/// 4. If content changed (or on first execution when `contentSeed == 0`), computes a new seed via `DisplaySeed.of(version:)`.
///    Otherwise, preserves the stored `contentSeed`.
/// 5. Produces a `DisplayListItem` with the latest frame, size, version, identity, and content payload.
@_spi(Host) public struct DisplayListItemRule<V, S, T>: StatefulRule {
    public typealias Value = DisplayListItem

    /// The persistent content seed representing the item's visual state.
    public private(set) var contentSeed: UInt16 = 0

    /// Stable item identity.
    public let identity: UInt32
    /// The host's version source (D1).
    public let versionSource: DisplayVersionSource

    /// Position in local coordinates.
    public let position: Attribute<LayoutPoint>
    /// Position of the enclosing container.
    public let containerPosition: Attribute<LayoutPoint>
    /// View payload.
    public let view: Attribute<V>

    /// Style attributes affecting content.
    public let styles: Attribute<S>
    /// Size of the item.
    public let size: Attribute<LayoutSize>
    /// Environment values.
    public let environment: Attribute<EnvironmentValues>
    /// Transform properties.
    public let transform: Attribute<T>
    /// Insets around the item.
    public let insets: Attribute<LayoutInsets>

    /// Creates a display list item rule.
    public init(
        identity: UInt32,
        versionSource: DisplayVersionSource,
        position: Attribute<LayoutPoint>,
        containerPosition: Attribute<LayoutPoint>,
        view: Attribute<V>,
        styles: Attribute<S>,
        size: Attribute<LayoutSize>,
        environment: Attribute<EnvironmentValues>,
        transform: Attribute<T>,
        insets: Attribute<LayoutInsets>
    ) {
        self.identity = identity
        self.versionSource = versionSource
        self.position = position
        self.containerPosition = containerPosition
        self.view = view
        self.styles = styles
        self.size = size
        self.environment = environment
        self.transform = transform
        self.insets = insets
    }

    public mutating func updateValue(_ context: inout RuleContext<DisplayListItem>) {
        let version = versionSource.next()

        let pos = position.value
        let cPos = containerPosition.value
        _ = view.value
        _ = styles.value
        let sz = size.value
        _ = environment.value
        _ = transform.value
        _ = insets.value

        let contentChanged = context.anyInputsChanged(excluding: [
            position.erased,
            containerPosition.erased,
            view.erased
        ])

        if contentSeed == 0 || contentChanged {
            contentSeed = DisplaySeed.of(version: version)
        }

        // PROVISIONAL [?]: the frame origin is taken as position + container position. Apple's frame rule is not
        // measured here; see DISENO-C8-DISPLAY-LIST.md §8.
        let combinedOrigin = LayoutPoint(x: pos.x + cPos.x, y: pos.y + cPos.y)
        // PROVISIONAL [?]: the payload stands in for the item's drawing content, which is not modelled yet.
        context.value = DisplayListItem(
            frame: combinedOrigin,
            size: sz,
            version: version,
            identity: identity,
            payload: Int(contentSeed)
        )
    }
}
