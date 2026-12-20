import AtomicGraph
/// One item of a display list [O, FASE8 §1 `DisplayList.Item`]. Equality compares only `identity` and `version`; the
/// frame and the payload do not take part [O, FASE8 §1 `Item.==`].
///
/// `payload` stands for the item's value (the drawing content). Its real shape is SwiftUI's and is not modelled here [?].
@_spi(Host) public struct DisplayListItem: Equatable {
    /// Origin of the item's frame, in its parent's coordinates.
    @_spi(Host) public var frame: LayoutPoint
    /// Size of the item's frame.
    @_spi(Host) public var size: LayoutSize
    /// The version that produced the item.
    @_spi(Host) public var version: DisplayVersion
    /// The identity of the item within its list.
    @_spi(Host) public var identity: UInt32
    /// Stand-in for the item's drawing content.
    @_spi(Host) public var payload: Int
    /// Optional structured graphics primitive for direct backend rasterization.
    @_spi(Host) public var content: DisplayListContent?
    @_spi(Host) public internal(set) var accessibilityName: _AccessibilityName?
    @_spi(Host) public internal(set) var isHiddenFromAccessibility = false
    /// What assistive technologies are told of the item besides its name.
    @_spi(Host) public internal(set) var accessibilityDetails: _AccessibilityDetails?
    var matchedGeometry: MatchedGeometryScope?
    var contentTransition: ContentTransition?
    /// The shape a path was drawn from, when its data can be animated.
    var animatableShape: AnimatableShapeSource?
    var foregroundGradient: DisplayListContent?
    /// The whole style of a stroke, when it has more than a line width.
    var strokeStyle: StrokeStyle?
    /// Whether a filled path keeps out the parts it encloses an even number of times.
    var isEOFilled = false
    var allowsHitTesting = true
    var contentHitShapes: [ContentHitShape] = []
    var gestureCoordinateSpaces: DrawingCoordinateSpaces?
    /// How a text item is set: weight, decorations, spacing and lines. Plain for any other item.
    @_spi(Host) public var textStyle: _TextStyle = .plain

    /// Creates an item.
    @_spi(Host) public init(
        frame: LayoutPoint,
        size: LayoutSize,
        version: DisplayVersion,
        identity: UInt32,
        payload: Int,
        content: DisplayListContent? = nil
    ) {
        self.frame = frame
        self.size = size
        self.version = version
        self.identity = identity
        self.payload = payload
        self.content = content
    }

    /// Equal when identity and version are equal.
    @_spi(Host) public static func == (lhs: DisplayListItem, rhs: DisplayListItem) -> Bool {
        lhs.identity == rhs.identity && lhs.version == rhs.version
    }
}

/// The identity of the items drawn for one attribute. Its slot is reused once it is gone, so the generation of the
/// slot, in the high bits, is mixed in to tell the new owner apart.
func displayIdentity(_ raw: UInt64) -> UInt32 {
    UInt32(truncatingIfNeeded: raw) &+ UInt32(truncatingIfNeeded: raw >> 48) &* 0x9E37_79B1
}
