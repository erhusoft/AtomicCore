import AtomicGraph
import Foundation

/// The node `child` with `effect` applied to all that it draws.
private func surrounding(_ child: LayoutEngineBox, identity: UInt32, _ effect: @escaping (LayoutRect) -> DisplayListContent)
    -> LayoutEngineBox {
    child.redrawing { frame in
        func marker(_ content: DisplayListContent) -> DisplayListItem {
            DisplayListItem(
                frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1), identity: identity,
                payload: 6, content: content)
        }
        return [marker(effect(frame))] + child.items(in: frame) + [marker(.endEffect)]
    }
}

extension _OpacityEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_OpacityEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, index in
            let opacity = min(max(value.value.opacity, 0), 1)
            // There even when nothing is faded, so that a change from or to it can be animated.
            return surrounding(child, identity: displayIdentity(value.id).copied(index)) { _ in .beginOpacity(opacity) }
        }
        return outputs
    }
}

extension GeometryEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        // What the known effects draw is animated from one drawing to the next.
        let value = Self.self is any _DrawnEffect.Type ? modifier.value : animated(modifier.value, inputs: inputs)
        wrapNode(&outputs, inputs: inputs) { child, index in
            let effect = value.value
            return surrounding(child.drawingEverything(), identity: displayIdentity(value.id).copied(index)) { frame in
                .beginTransform(_viewTransform(of: effect, size: CGSize(width: frame.width, height: frame.height)))
            }
        }
        return outputs
    }
}

/// An effect whose drawings part of the way are known from its first and its last ones.
protocol _DrawnEffect {}
extension _RotationEffect: _DrawnEffect {}
extension _ScaleEffect: _DrawnEffect {}
extension _TransformEffect: _DrawnEffect {}
extension _Rotation3DEffect: _DrawnEffect {}
extension _ProjectionEffect: _DrawnEffect {}

/// The turns and sizes of the effects that are known keep their parts; any other gives its matrix.
private func _viewTransform(of effect: some GeometryEffect, size: CGSize) -> _ViewTransform {
    var result = _ViewTransform()
    switch effect {
    case let rotation as _RotationEffect:
        result.angle = rotation.angle.radians
        result.anchorX = rotation.anchor.x
        result.anchorY = rotation.anchor.y
    case let scale as _ScaleEffect:
        result.scaleX = scale.scale.width
        result.scaleY = scale.scale.height
        result.anchorX = scale.anchor.x
        result.anchorY = scale.anchor.y
    case let rotation as _Rotation3DEffect:
        result.projective = rotation.effectValue(size: size)
    default:
        let matrix = effect.effectValue(size: size)
        result.a = matrix.m11
        result.b = matrix.m12
        result.c = matrix.m21
        result.d = matrix.m22
        result.tx = matrix.m31
        result.ty = matrix.m32
    }
    return result
}

extension _CompositingGroupEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_CompositingGroupEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        // What is inside is drawn together first, and the effects outside apply to it.
        wrapNode(&outputs, inputs: inputs) { child, index in
            surrounding(child, identity: displayIdentity(value.id).copied(index)) { _ in .beginGroup }
        }
        return outputs
    }
}

extension _DrawingGroupEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_DrawingGroupEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        // Drawn as one layer like a compositing group; the renderer already draws every layer offscreen.
        wrapNode(&outputs, inputs: inputs) { child, index in
            surrounding(child, identity: displayIdentity(value.id).copied(index)) { _ in .beginGroup }
        }
        return outputs
    }
}

/// Sets where a view is drawn among its siblings (`zIndex`).
public struct _ZIndexModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var index: Double

    public init(index: Double) {
        self.index = index
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ZIndexModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let node = child.redrawing { child.items(in: $0) }
            node.zIndex = value.value.index
            return node
        }
        return outputs
    }
}

/// Makes a grid cell take several columns (`gridCellColumns`).
public struct _GridCellColumnsModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var count: Int

    public init(count: Int) {
        self.count = count
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_GridCellColumnsModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let node = child.redrawing { child.items(in: $0) }
            node.gridColumns = max(1, value.value.count)
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Draws this view and what is inside it as one layer before the effects applied after it, such as opacity
    /// (`SwiftUI.View.compositingGroup()`).
    nonisolated public func compositingGroup() -> some View {
        modifier(_CompositingGroupEffect())
    }

    /// Draws this view and what is inside it as one layer before it is shown (`SwiftUI.View.drawingGroup(opaque:colorMode:)`).
    nonisolated public func drawingGroup(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear) -> some View {
        Group {
            if opaque {
                background(Color.black)
            } else {
                self
            }
        }
        .modifier(_DrawingGroupEffect(opaque: opaque, colorMode: colorMode))
        .environment(\._colorRenderingMode, colorMode)
    }

    /// Makes this grid cell take `count` columns of its row (`SwiftUI.View.gridCellColumns(_:)`).
    nonisolated public func gridCellColumns(_ count: Int) -> some View {
        modifier(_GridCellColumnsModifier(count: count))
    }
}

extension _GeometryGroupEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_GeometryGroupEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, index in
            var group = _ViewTransform()
            group.isGeometryGroup = true
            return surrounding(child, identity: displayIdentity(value.id).copied(index)) { _ in .beginTransform(group) }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Makes the views inside take their place within this view as it is drawn, so while it moves with an animation,
    /// a view that appears inside or does not move on its own moves with it (`SwiftUI.View.geometryGroup()`).
    nonisolated public func geometryGroup() -> some View {
        modifier(_GeometryGroupEffect())
    }
}
