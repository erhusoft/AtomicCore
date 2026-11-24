import Foundation

/// A coordinate space in which views and points are positioned.
public enum CoordinateSpace: Hashable, @unchecked Sendable {
    case global
    case local
    case named(AnyHashable)
}

/// A protocol for types that can represent a coordinate space.
public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

/// A coordinate space identified by a name.
public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable, Hashable, @unchecked Sendable {
    public let name: AnyHashable

    public init(name: some Hashable) {
        self.name = AnyHashable(name)
    }

    public var coordinateSpace: CoordinateSpace {
        .named(name)
    }
}

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    public static func named(_ name: some Hashable) -> NamedCoordinateSpace {
        NamedCoordinateSpace(name: name)
    }
}

/// The local coordinate space of the current view.
public struct LocalCoordinateSpace: CoordinateSpaceProtocol, Equatable, Hashable, Sendable {
    public init() {}

    public var coordinateSpace: CoordinateSpace {
        .local
    }
}

extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace {
    public static var local: LocalCoordinateSpace {
        LocalCoordinateSpace()
    }
}

/// The global coordinate space of the window.
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol, Equatable, Hashable, Sendable {
    public init() {}

    public var coordinateSpace: CoordinateSpace {
        .global
    }
}

extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace {
    public static var global: GlobalCoordinateSpace {
        GlobalCoordinateSpace()
    }
}
