/// The shape an item was drawn from, so that a change of its `animatableData` can be animated: each step draws the
/// shape again with the data that far along, instead of fading from one path to the other.
class AnimatableShapeSource: @unchecked Sendable {
    /// The frame the shape was laid out in.
    let layoutFrame: LayoutRect

    init(layoutFrame: LayoutRect) {
        self.layoutFrame = layoutFrame
    }

    /// The shape `fraction` of the way to `other` and its path, or `nil` when `other` is another kind of shape.
    func blended(to other: AnimatableShapeSource, _ fraction: Double) -> (source: AnimatableShapeSource, path: Path)? {
        nil
    }
}

final class TypedShapeSource<S: Shape>: AnimatableShapeSource, @unchecked Sendable {
    let shape: S

    init(_ shape: S, layoutFrame: LayoutRect) {
        self.shape = shape
        super.init(layoutFrame: layoutFrame)
    }

    /// A source for `shape` when it has data to animate.
    static func make(_ shape: S, layoutFrame: LayoutRect) -> TypedShapeSource? {
        S.AnimatableData.self == EmptyAnimatableData.self ? nil : TypedShapeSource(shape, layoutFrame: layoutFrame)
    }

    override func blended(to other: AnimatableShapeSource, _ fraction: Double)
        -> (source: AnimatableShapeSource, path: Path)? {
        guard let other = other as? TypedShapeSource<S> else { return nil }
        var data = shape.animatableData
        var step = other.shape.animatableData - data
        step.scale(by: fraction)
        data += step
        var shape = other.shape
        shape.animatableData = data
        func mix(_ from: Double, _ to: Double) -> Double { from + (to - from) * fraction }
        let (from, to) = (layoutFrame, other.layoutFrame)
        let frame = LayoutRect(x: mix(from.origin.x, to.origin.x), y: mix(from.origin.y, to.origin.y),
                               width: mix(from.width, to.width), height: mix(from.height, to.height))
        let path = shape.path(in: LayoutRect(origin: .zero, size: frame.size))
            .offsetBy(dx: frame.origin.x, dy: frame.origin.y)
        return (TypedShapeSource(shape, layoutFrame: frame), path)
    }
}
