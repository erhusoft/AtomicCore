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
        wrapNode(&outputs, owner: inputs.owner) { child in
            let opacity = min(max(value.value.opacity, 0), 1)
            // There even when nothing is faded, so that a change from or to it can be animated.
            return surrounding(child, identity: displayIdentity(value.id)) { _ in .beginOpacity(opacity) }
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
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let effect = value.value
            return surrounding(child, identity: displayIdentity(value.id)) { frame in
                .beginTransform(_viewTransform(of: effect, size: CGSize(width: frame.width, height: frame.height)))
            }
        }
        return outputs
    }
}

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
        // Without depth, a turn out of the plane only narrows the view.
        result.scaleX = cos(rotation.angle.radians * rotation.axis.y)
        result.scaleY = cos(rotation.angle.radians * rotation.axis.x)
        result.anchorX = rotation.anchor.x
        result.anchorY = rotation.anchor.y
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
