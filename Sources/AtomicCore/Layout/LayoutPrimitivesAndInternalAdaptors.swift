import Foundation

// MARK: - _Placement

/// An internal structure defining placement position and size for a child view.
public struct _Placement: Equatable, Sendable {
    public var position: CGPoint
    public var size: CGSize

    public init(position: CGPoint, size: CGSize) {
        self.position = position
        self.size = size
    }
}

// MARK: - _ProposedSize

/// An internal representation of proposed layout dimensions.
public struct _ProposedSize: Equatable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?

    public init(width: CGFloat? = nil, height: CGFloat? = nil) {
        self.width = width
        self.height = height
    }

    public static let unspecified = _ProposedSize(width: nil, height: nil)
    public static let zero = _ProposedSize(width: 0, height: 0)
    public static let infinity = _ProposedSize(width: .infinity, height: .infinity)
}

// MARK: - _Velocity

/// An internal structure representing 2D velocity vectors.
public struct _Velocity: Equatable, Sendable {
    public var dx: Double
    public var dy: Double

    public init(dx: Double, dy: Double) {
        self.dx = dx
        self.dy = dy
    }

    public static let zero = _Velocity(dx: 0.0, dy: 0.0)
}

// MARK: - _ScaledValue

/// An internal representation of a value paired with a display scaling factor.
public struct _ScaledValue: Equatable, Sendable {
    public var value: Double
    public var scale: Double

    public init(value: Double, scale: Double) {
        self.value = value
        self.scale = scale
    }

    public var scaledValue: Double {
        value * scale
    }
}

// MARK: - _UnaryViewAdaptor

/// An internal adaptor view wrapping a single child view into a unary view container.
public struct _UnaryViewAdaptor<Content: View>: _RemoveGlobalActorIsolation, View, Sendable where Content: Sendable {
    public var content: Content

    public init(content: Content) {
        self.content = content
    }

    public var body: some View {
        content
    }
}

// MARK: - _RendererConfiguration

/// An internal structure configuring graphics rendering pipelines.
public struct _RendererConfiguration: Equatable, Sendable {
    public enum ColorSpace: String, Equatable, Sendable {
        case sRGB
        case displayP3
    }

    public var rasterizationScale: CGFloat
    public var colorSpace: ColorSpace

    public init(rasterizationScale: CGFloat = 1.0, colorSpace: ColorSpace = .sRGB) {
        self.rasterizationScale = rasterizationScale
        self.colorSpace = colorSpace
    }
}

// MARK: - _IdentifiedViewProxy

/// An internal proxy representing an identified view in a hierarchy.
public struct _IdentifiedViewProxy: Equatable {
    public var identifier: AnyHashable

    public init<H: Hashable>(identifier: H) {
        self.identifier = AnyHashable(identifier)
    }
}

extension _IdentifiedViewProxy: @unchecked Sendable {}
