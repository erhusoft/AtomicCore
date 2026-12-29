import Foundation
import AtomicGraph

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

/// The names of the space of the closest scroll view, whatever its axis or the one that scrolls along an axis.
enum ScrollCoordinateSpace: Hashable {
    case any, horizontal, vertical
}

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    /// The space of the closest scroll view the view is in (`SwiftUI.CoordinateSpaceProtocol.scrollView`).
    public static var scrollView: NamedCoordinateSpace { NamedCoordinateSpace(name: ScrollCoordinateSpace.any) }

    /// The space of the closest scroll view that scrolls along `axis`
    /// (`SwiftUI.CoordinateSpaceProtocol.scrollView(axis:)`).
    public static func scrollView(axis: Axis) -> Self {
        NamedCoordinateSpace(name: axis == .vertical ? ScrollCoordinateSpace.vertical : .horizontal)
    }
}

/// Named frames established while a subtree draws, in the coordinates of the root view.
struct DrawingCoordinateSpaces: Equatable, @unchecked Sendable {
    var frames: [AnyHashable: LayoutRect] = [:]
    /// Where the root view is in its window, which the global space is measured from.
    var root = LayoutPoint.zero
    @TaskLocal static var current = DrawingCoordinateSpaces()
}

private struct _NamedCoordinateSpaceModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let name: AnyHashable

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        wrapNode(&outputs, in: inputs) { child in
            let name = modifier.value.value.name
            return child.redrawing { frame in
                LayoutEngineBox.markDependsOnOrigin()
                var spaces = DrawingCoordinateSpaces.current
                spaces.frames[name] = frame
                return DrawingCoordinateSpaces.$current.withValue(spaces) { child.items(in: frame) }
            }
        }
        return outputs
    }
}

nonisolated extension View {
    @_spi(Host) nonisolated public func _assignCoordinateSpace(name: AnyHashable) -> some View {
        modifier(_NamedCoordinateSpaceModifier(name: name))
    }
}
