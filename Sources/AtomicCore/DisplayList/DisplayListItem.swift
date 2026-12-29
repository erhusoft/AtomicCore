import AtomicGraph
/// Defers evaluating a custom `Shape.path(in:)` until the finalized display list is rendered or hit-tested, matching
/// SwiftUI's render-phase path evaluation after layout, lifecycle actions, and host preferences
/// [O: AtomicUI/Probes, `order`].
final class DeferredShapePath {
    let layoutFrame: LayoutRect
    private let build: (LayoutRect) -> Path
    private var cached: (frame: LayoutRect, elements: [Path.Segment])?

    init(layoutFrame: LayoutRect, build: @escaping (LayoutRect) -> Path) {
        self.layoutFrame = layoutFrame
        self.build = build
    }

    func resolve() -> (frame: LayoutRect, elements: [Path.Segment]) {
        if let cached { return cached }
        let placed = build(layoutFrame)
        let result = (frame: placed.boundingRect, elements: placed.elements)
        cached = result
        return result
    }
}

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
    /// Lightweight classification of `content` so event traversal avoids copying `DisplayListContent?` for irrelevant items.
    var contentKind: ContentKind
    /// All but where the item is, shared by its copies until one of them changes it: a list is put together from those of
    /// the views inside, so each item is copied at every level.
    private var details: Details

    enum ContentKind: UInt8 {
        case none
        case beginClip
        case beginOpacity
        case beginTransform
        case beginNonSpatialEffect
        case endEffect
        case hitRegion
        case platformView
        case frameBoundedDrawn
        case strokeOrPath
        case other

        static func of(_ content: DisplayListContent?) -> ContentKind {
            guard let content else { return .none }
            switch content {
            case .beginClip: return .beginClip
            case .beginOpacity: return .beginOpacity
            case .beginTransform: return .beginTransform
            case .beginMask, .beginBlend, .beginShadow, .beginBlur, .beginColorMatrix, .beginFilter, .beginGroup,
                 .beginScale, .beginAnimation, .beginTransition:
                return .beginNonSpatialEffect
            case .endEffect: return .endEffect
            case .hitRegion: return .hitRegion
            case .platformView: return .platformView
            case .fillRect, .roundedRect, .ellipse, .capsule, .text, .glyphs, .image, .symbol, .encodedImage,
                 .linearGradient, .radialGradient, .conicGradient, .shaderPaint, .control, .picture:
                return .frameBoundedDrawn
            case .strokeRect, .strokeRoundedRect, .strokeEllipse, .path:
                return .strokeOrPath
            case .overlay, .lifecycle, .accessibility, .accessibilityEnd, .layer:
                return .other
            }
        }
    }

    private struct Values {
        var content: DisplayListContent?
        var accessibilityLabel: String?
        var textAccessibility: TextAccessibility?
        var matchedGeometry: MatchedGeometryScope?
        var contentTransition: ContentTransition?
        var animatableShape: AnimatableShapeSource?
        var deferredPath: DeferredShapePath?
        var foregroundGradient: DisplayListContent?
        var strokeStyle: StrokeStyle?
        var isEOFilled: Bool = false
        var hasContinuousCorners: Bool = false
        var allowsHitTesting: Bool = true
        var contentHitShapes: [ContentHitShape] = []
        var gestureCoordinateSpaces: DrawingCoordinateSpaces?
        var textStyle: _TextStyle = .plain
        var imageStyle: _ImageStyle?
        var isDrawnApart = false
        var insetsInView: EdgeInsets?
        var isPlacedExactly = false
    }

    private final class Details {
        var values: Values

        init(_ values: Values) { self.values = values }
    }

    private var values: Values {
        get { details.values }
        _modify {
            if !isKnownUniquelyReferenced(&details) { details = Details(details.values) }
            yield &details.values
        }
    }

    /// Optional structured graphics primitive for direct backend rasterization.
    @_spi(Host) public var content: DisplayListContent? {
        _read { yield details.values.content }
        set {
            contentKind = ContentKind.of(newValue)
            values.content = newValue
        }
    }
    /// What is read for a text or an image in place of what it is: nothing when it is empty.
    @_spi(Host) public internal(set) var accessibilityLabel: String? {
        _read { yield details.values.accessibilityLabel }
        set { values.accessibilityLabel = newValue }
    }
    /// What a text says of itself besides its label.
    var textAccessibility: TextAccessibility? {
        _read { yield details.values.textAccessibility }
        set { if newValue != nil || textAccessibility != nil { values.textAccessibility = newValue } }
    }
    var matchedGeometry: MatchedGeometryScope? {
        _read { yield details.values.matchedGeometry }
        set { values.matchedGeometry = newValue }
    }
    var contentTransition: ContentTransition? {
        _read { yield details.values.contentTransition }
        set { values.contentTransition = newValue }
    }
    /// The shape a path was drawn from, when its data can be animated.
    var animatableShape: AnimatableShapeSource? {
        _read { yield details.values.animatableShape }
        set { values.animatableShape = newValue }
    }
    /// Deferred custom shape path resolved at presentation/hit-testing time.
    var deferredPath: DeferredShapePath? {
        _read { yield details.values.deferredPath }
        set { values.deferredPath = newValue }
    }

    /// Whether this item carries a deferred custom shape path waiting to be resolved at presentation time.
    @_spi(Host) public var hasDeferredPath: Bool { details.values.deferredPath != nil }

    /// Resolves a deferred custom shape path in place, updating `frame`, `size`, and `.path` elements.
    @_spi(Host) public mutating func resolveDeferredPath() {
        guard let deferred = details.values.deferredPath else { return }
        let resolved = deferred.resolve()
        let dx = frame.x - deferred.layoutFrame.origin.x
        let dy = frame.y - deferred.layoutFrame.origin.y
        frame = LayoutPoint(x: resolved.frame.origin.x + dx, y: resolved.frame.origin.y + dy)
        size = resolved.frame.size
        if case let .path(description, r, g, b, a, isStroke, width, _)? = details.values.content {
            content = .path(description: description, colorRed: r, colorGreen: g, colorBlue: b, colorAlpha: a,
                            isStroke: isStroke, lineWidth: width, elements: resolved.elements)
        }
        deferredPath = nil
    }
    var foregroundGradient: DisplayListContent? {
        _read { yield details.values.foregroundGradient }
        set { values.foregroundGradient = newValue }
    }
    /// The whole style of a stroke, when it has more than a line width.
    var strokeStyle: StrokeStyle? {
        _read { yield details.values.strokeStyle }
        set { values.strokeStyle = newValue }
    }
    /// Whether a filled path keeps out the parts it encloses an even number of times.
    var isEOFilled: Bool {
        get { details.values.isEOFilled }
        set { values.isEOFilled = newValue }
    }
    /// Whether the corners of a rounded rectangle or a capsule are of the continuous style.
    var hasContinuousCorners: Bool {
        get { details.values.hasContinuousCorners }
        set { values.hasContinuousCorners = newValue }
    }
    @_spi(Host) public internal(set) var allowsHitTesting: Bool {
        get { details.values.allowsHitTesting }
        set { values.allowsHitTesting = newValue }
    }
    var contentHitShapes: [ContentHitShape] {
        _read { yield details.values.contentHitShapes }
        set { values.contentHitShapes = newValue }
    }
    var gestureCoordinateSpaces: DrawingCoordinateSpaces? {
        _read { yield details.values.gestureCoordinateSpaces }
        set { values.gestureCoordinateSpaces = newValue }
    }
    /// How a text item is set: weight, decorations, spacing and lines. Plain for any other item.
    @_spi(Host) public var textStyle: _TextStyle {
        _read { yield details.values.textStyle }
        set { values.textStyle = newValue }
    }

    /// How an image is drawn, when that is more than its pixels stretched over the frame.
    var imageStyle: _ImageStyle? {
        _read { yield details.values.imageStyle }
        set { values.imageStyle = newValue }
    }

    /// How far inside its view the item is, when it does not fill it: the view is what goes on whole pixels.
    var insetsInView: EdgeInsets? {
        _read { yield details.values.insetsInView }
        set { values.insetsInView = newValue }
    }

    /// Whether the item goes where it says, and not on whole pixels.
    var isPlacedExactly: Bool {
        get { details.values.isPlacedExactly }
        set { values.isPlacedExactly = newValue }
    }

    /// Whether a text renderer draws the text of the item, which is here only to be read.
    @_spi(Host) public internal(set) var isDrawnApart: Bool {
        get { details.values.isDrawnApart }
        set { values.isDrawnApart = newValue }
    }

    /// Creates an item.
    @_spi(Host) public init(
        frame: LayoutPoint,
        size: LayoutSize,
        version: DisplayVersion,
        identity: UInt32,
        payload: Int,
        content: DisplayListContent? = nil
    ) {
        self.init(frame: frame, size: size, version: version, identity: identity, payload: payload, content: content,
                  isPlacedExactly: false)
    }

    init(frame: LayoutPoint, size: LayoutSize, version: DisplayVersion, identity: UInt32, payload: Int,
         content: DisplayListContent?, isPlacedExactly: Bool) {
        self.frame = frame
        self.size = size
        self.version = version
        self.identity = identity
        self.payload = payload
        self.contentKind = ContentKind.of(content)
        details = Details(Values(content: content, isPlacedExactly: isPlacedExactly))
    }

    /// The item somewhere else, still sharing the rest.
    func placed(in rect: LayoutRect) -> DisplayListItem {
        var item = self
        item.frame = rect.origin
        item.size = rect.size
        return item
    }

    /// Whether it is drawn with the same content, wherever each is.
    func hasSameContent(as other: DisplayListItem) -> Bool {
        if details === other.details { return true }
        guard deferredPath === other.deferredPath else { return false }
        return content == other.content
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
