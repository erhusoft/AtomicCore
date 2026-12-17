import AtomicGraph

extension LayoutEngineBox {
    /// This node, drawing between the start and the end of an effect over `area` of its frame.
    func surrounded(
        identity: UInt32,
        by begin: @escaping (_ area: LayoutRect) -> (DisplayListContent, LayoutRect)
    ) -> LayoutEngineBox {
        redrawing { frame in
            let (content, area) = begin(frame)
            func marker(_ content: DisplayListContent) -> DisplayListItem {
                DisplayListItem(
                    frame: area.origin,
                    size: area.size,
                    version: DisplayVersion(value: 1),
                    identity: identity,
                    payload: 5,
                    content: content)
            }
            return [marker(content)] + self.items(in: frame) + [marker(.endEffect)]
        }
    }
}

extension _ClipEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_ClipEffect<ClipShape>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let clip = value.value
            let shape = clip.shape
            return child.surrounded(identity: displayIdentity(value.id)) { frame in
                // The shape may not fill the frame, as a circle in a rectangle does not.
                var size = shape.sizeThatFits(ProposedLayoutSize(width: frame.width, height: frame.height))
                if shape is Circle {
                    let side = min(size.width, size.height)
                    size = LayoutSize(width: side, height: side)
                }
                let area = LayoutRect(
                    origin: LayoutPoint(
                        x: frame.origin.x + (frame.width - size.width) / 2,
                        y: frame.origin.y + (frame.height - size.height) / 2),
                    size: size)
                let content: DisplayListContent
                switch shape.displayListContent {
                case .roundedRect(let radius, _, _, _, _):
                    content = .beginClip(cornerRadius: min(radius, min(size.width, size.height) / 2), isEllipse: false)
                case .capsule:
                    content = .beginClip(cornerRadius: min(size.width, size.height) / 2, isEllipse: false)
                case .ellipse:
                    content = .beginClip(cornerRadius: 0, isEllipse: true)
                case .fillRect where shape is Rectangle:
                    content = .beginClip(cornerRadius: 0, isEllipse: false)
                default:
                    let local = LayoutRect(x: 0, y: 0, width: area.width, height: area.height)
                    content = .beginClip(cornerRadius: 0, isEllipse: false,
                        elements: shape.path(in: local).elements, isEOFilled: clip.style.isEOFilled)
                }
                return (content, area)
            }
        }
        return outputs
    }
}

extension _ShadowEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_ShadowEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let shadow = value.value
            let content = DisplayListContent.beginShadow(
                radius: Double(shadow.radius),
                x: Double(shadow.offset.width),
                y: Double(shadow.offset.height),
                red: shadow.color.red,
                green: shadow.color.green,
                blue: shadow.color.blue,
                alpha: shadow.color.opacity)
            return child.surrounded(identity: displayIdentity(value.id)) { (content, $0) }
        }
        return outputs
    }
}

extension View {
    /// Rounds the corners of this view.
    nonisolated public func cornerRadius(_ radius: Double) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radius))
    }
}
