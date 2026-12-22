import AtomicGraph
import Foundation
import AtomicRender

/// The selection that the tagged views inside a selection control take part in.
public struct _OptionSelection {
    public var selected: AnyHashable
    public var select: (AnyHashable) -> Void
    public var pressed: AnyHashable?
    public var hovered: AnyHashable?
    public var press: (AnyHashable, Bool) -> Void = { _, _ in }
    public var hover: (AnyHashable, Bool) -> Void = { _, _ in }

    public init(selected: AnyHashable, select: @escaping (AnyHashable) -> Void) {
        self.selected = selected
        self.select = select
    }
}

/// How the tagged views of a selection control look.
public enum _OptionAppearance: Equatable, Sendable {
    case plain
    case segmented
    /// A segmented picker whose chrome the platform draws over the options: they only place their text.
    case segmentedNative
    case radio
}

/// Shows a menu of titles, with the one at `selected` marked, and calls `choose` with the one picked.
public typealias _OptionMenuPresenter = (_ titles: [String], _ selected: Int?, _ choose: @escaping (Int) -> Void) -> Void

private struct OptionSelectionKey: EnvironmentKey {
    static var defaultValue: _OptionSelection? { nil }
}

private struct OptionAppearanceKey: EnvironmentKey {
    static var defaultValue: _OptionAppearance { .plain }
}

private struct OptionMenuPresenterKey: EnvironmentKey {
    static var defaultValue: _OptionMenuPresenter? { nil }
}

extension EnvironmentValues {
    public var _optionSelection: _OptionSelection? {
        get { self[OptionSelectionKey.self] }
        set { self[OptionSelectionKey.self] = newValue }
    }

    public var _optionAppearance: _OptionAppearance {
        get { self[OptionAppearanceKey.self] }
        set { self[OptionAppearanceKey.self] = newValue }
    }

    /// Set by the platform, which owns the menus.
    public var _optionMenuPresenter: _OptionMenuPresenter? {
        get { self[OptionMenuPresenterKey.self] }
        set { self[OptionMenuPresenterKey.self] = newValue }
    }
}

/// Marks views that already carry an explicit `.tag(...)` so `ForEach` does not double-tag them.
protocol _HasExplicitTag {}
extension _TagTraitWritingModifier: _HasExplicitTag {}
extension ModifiedContent: _HasExplicitTag where Modifier: _HasExplicitTag {}

func wrapOptionNode(
    _ child: LayoutEngineBox,
    tag: AnyHashable,
    identity: UInt64,
    values: EnvironmentValues
) -> LayoutEngineBox {
    guard let selection = values._optionSelection else { return child.redrawing { child.items(in: $0) } }
    let region = HitRegion(id: identity, kind: .option, action: { selection.select(tag) },
                           pressing: { selection.press(tag, $0) }, tag: tag)
    let hover = HitRegion(id: identity, kind: .hover, hover: { location, changed in
        if changed { selection.hover(tag, location != nil) }
    })
    let appearance = values._optionAppearance
    let palette = _ControlPalette(values.colorScheme)
    let selected = selection.selected == tag
    // Room around the content for what marks it: leading, trailing and above and below.
    let (leading, trailing, vertical): (Double, Double, Double) = switch appearance {
    case .plain: (0, 0, 0)
    case .segmented: (10, 10, 3)
    case .segmentedNative: (0, 0, 0)
    case .radio: (19, 0, 0)
    }
    return LayoutEngineBox(
        priority: child.priority,
        measure: { proposal in
            let size = child.size(ProposedLayoutSize(
                width: proposal.width.map { max(0, $0 - leading - trailing) },
                height: proposal.height.map { max(0, $0 - vertical * 2) }))
            return LayoutSize(width: size.width + leading + trailing, height: size.height + vertical * 2)
        },
        draw: { frame in
            let small = displayIdentity(identity)
            func item(_ x: Double, _ y: Double, _ width: Double, _ height: Double,
                      _ content: DisplayListContent) -> DisplayListItem {
                DisplayListItem(
                    frame: LayoutPoint(x: x, y: y), size: LayoutSize(width: width, height: height),
                    version: DisplayVersion(value: 1), identity: small, payload: 4, content: content)
            }
            var option = hitItem(region, frame: frame, identity: small)
            option.allowsHitTesting = values.isEnabled
            var items = [option]
            if values.isEnabled { items.append(hitItem(hover, frame: frame, identity: small &+ 1)) }
            let pressed = selection.pressed == tag
            if appearance != .segmentedNative, appearance != .radio || !drawsNativeRadio, pressed || selection.hovered == tag {
                let dark = values.colorScheme == .dark
                let shade: Double = dark ? 1 : 0
                items.append(item(frame.origin.x, frame.origin.y, frame.width, frame.height, .roundedRect(
                    cornerRadius: 4, colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: pressed ? 0.14 : 0.07)))
            }
            if appearance == .segmented, selected {
                items.append(item(frame.origin.x, frame.origin.y, frame.width, frame.height, .roundedRect(
                    cornerRadius: 5, colorRed: palette.segment.red, colorGreen: palette.segment.green, colorBlue: palette.segment.blue, colorAlpha: palette.segment.opacity)))
            }
            if appearance == .radio {
                #if os(macOS)
                let circle = RenderControl(.radio, size: values.controlSize.renderSizeCore, isOn: selected,
                                           isPressed: pressed, isEnabled: values.isEnabled).resolved(in: values)
                items.append(item(frame.origin.x, frame.origin.y + (frame.height - 14) / 2, 14, 14, .control(circle)))
                #else
                let top = frame.origin.y + (frame.height - 13) / 2
                items.append(item(frame.origin.x, top, 13, 13, .strokeEllipse(
                    colorRed: 0.6, colorGreen: 0.6, colorBlue: 0.6, colorAlpha: 1, lineWidth: 1)))
                if selected {
                    items.append(item(frame.origin.x + 3, top + 3, 7, 7, .ellipse(
                        colorRed: 0, colorGreen: 0.48, colorBlue: 1, colorAlpha: 1)))
                }
                #endif
            }
            return items + child.items(in: LayoutRect(
                x: frame.origin.x + leading, y: frame.origin.y + vertical,
                width: frame.width - leading - trailing, height: frame.height - vertical * 2))
        })
}

/// Whether the platform draws the circle of a radio button, which then shows that it is pressed by itself.
private var drawsNativeRadio: Bool {
    #if os(macOS)
    true
    #else
    false
    #endif
}

/// The tag of a view, for the container that places it.
struct NodeTag: LayoutValueKey {
    static var defaultValue: AnyHashable? { nil }
}

extension _TagTraitWritingModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_TagTraitWritingModifier<V>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let environment = inputs.base.environment
        wrapNode(&outputs, owner: inputs.owner) { child in
            let node = wrapOptionNode(child, tag: AnyHashable(value.value.tag), identity: UInt64(value.id.rawValue),
                                      values: environment.value)
            node.layoutValues = child.layoutValues
            node.layoutValues[NodeTag.self] = AnyHashable(value.value.tag)
            return node
        }
        return outputs
    }
}

/// Draws, in place of the options it is applied to, a button with the title of the selected one that opens a menu of
/// all of them. The titles are the texts each tagged option draws.
public struct _OptionMenuModifier: ViewModifier {
    /// Whether only the title chosen is drawn, with room after it for an arrow that others draw.
    var isPlain = false

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_OptionMenuModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs.arranged(nil))
        let source = modifier.value
        let environment = inputs.base.environment
        let pressed = inputs.owner.apply { Attribute(value: false) }
        let hovered = inputs.owner.apply { Attribute(value: false) }
        let weakPressed = WeakAttribute(pressed)
        let weakHovered = WeakAttribute(hovered)
        weak let host = inputs.base.host
        wrapNode(&outputs, owner: inputs.owner) { child in
            let values = environment.value
            let isPressed = pressed.value
            let isHovered = hovered.value
            let measurer = values.textMeasurer
            let presenter = values._optionMenuPresenter
            let selection = values._optionSelection
            let enabled = values.isEnabled
            let identity = UInt64(source.id.rawValue)
            let isPlain = source.value.isPlain
            let metrics = isPlain ? _PopupMetrics(height: 16, titleInset: 0, chevronSpace: 22, fontSize: 13)
                : values.controlSize.popupMetrics
            let font = Font.resolve(.system(size: metrics.fontSize))
            /// The options the content draws, with their titles.
            func options() -> [(region: HitRegion, title: String)] {
                var found: [(region: HitRegion, title: String)] = []
                for item in child.items(in: LayoutRect(size: child.size(ProposedLayoutSize.unspecified))) {
                    switch item.content {
                    case .hitRegion(let region)? where region.kind == .option:
                        found.append((region, ""))
                    case .text(let string, _, _, _, _, _, _, _, _)? where !found.isEmpty:
                        found[found.count - 1].title += string
                    default:
                        break
                    }
                }
                return found
            }
            func title() -> String {
                options().first { $0.region.tag == selection?.selected }?.title ?? "Select"
            }
            func textSize(_ string: String) -> LayoutSize {
                measurer.size(of: Text(string).font(.system(size: metrics.fontSize)), proposal: .unspecified)
            }
            let node = LayoutEngineBox(
                priority: child.priority,
                measure: { proposal in
                    // Measuring the children here would measure them again while the row measures itself.
                    let width = isPlain ? textSize(title()).width + metrics.chevronSpace : proposal.width ?? (options().map { textSize($0.title).width }.max() ?? 0) + metrics.titleInset + metrics.chevronSpace
                    return LayoutSize(width: width, height: metrics.height)
                },
                draw: { frame in
                    let small = displayIdentity(identity)
                    func item(_ x: Double, _ y: Double, _ width: Double, _ height: Double,
                              _ content: DisplayListContent) -> DisplayListItem {
                        DisplayListItem(
                            frame: LayoutPoint(x: x, y: y), size: LayoutSize(width: width, height: height),
                            version: DisplayVersion(value: 1), identity: small, payload: 4, content: content)
                    }
                    let dark = values.colorScheme == .dark
                    func text(_ string: String, x: Double) -> DisplayListItem {
                        let size = textSize(string)
                        return item(x, frame.origin.y + ((frame.height - size.height) / 2).rounded(.down), size.width, size.height, .text(
                            string: string, fontName: font.name, fontSize: font.size, isBold: font.isBold,
                            isItalic: false, colorRed: dark ? 1 : 0, colorGreen: dark ? 1 : 0,
                            colorBlue: dark ? 1 : 0, colorAlpha: 216 / 255.0))
                    }
                    let bezel = RenderControl(.popupButton, size: values.controlSize.renderSizeCore,
                                              isPressed: isPressed, isEnabled: enabled).resolved(in: values)
                    var drawn = isPlain ? []
                        : [item(frame.origin.x, frame.origin.y, frame.width, frame.height, .control(bezel))]
                    if enabled, isHovered, !isPressed, !isPlain {
                        let shade: Double = dark ? 1 : 0
                        drawn.append(item(frame.origin.x, frame.origin.y, frame.width, frame.height, .roundedRect(
                            cornerRadius: 5, colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: 0.05)))
                    }
                    drawn.append(text(title(), x: frame.origin.x + metrics.titleInset))
                    guard enabled else { return drawn.faded(by: disabledOpacity) }
                    let region = HitRegion(id: identity, kind: .press, action: {
                        let found = options()
                        presenter?(
                            found.map(\.title), found.firstIndex { $0.region.tag == selection?.selected }
                        ) { index in
                            guard found.indices.contains(index) else { return }
                            found[index].region.action()
                        }
                    }, pressing: { isDown in
                        if let attr = weakPressed.attribute, attr.value != isDown {
                            attr.value = isDown
                            host?.setNeedsUpdate()
                        }
                    })
                    let hover = HitRegion(id: identity, kind: .hover, hover: { point, changed in
                        guard changed, let attr = weakHovered.attribute else { return }
                        attr.value = point != nil
                        host?.setNeedsUpdate()
                    })
                    return [hitItem(region, frame: frame, identity: small),
                            hitItem(hover, frame: frame, identity: small &+ 1)] + drawn
                })
            node.setBaseline(top: ((metrics.height - textSize("Ag").height) / 2).rounded(.down),
                             of: Text(verbatim: "Ag").font(.system(size: metrics.fontSize)), in: values)
            return node
        }
        return outputs
    }
}

extension View {
    /// Makes the tagged views inside part of `selection`.
    nonisolated public func _optionSelection(_ selection: _OptionSelection) -> some View {
        environment(\._optionSelection, selection)
    }

    nonisolated public func _optionMenu(isPlain: Bool = false) -> ModifiedContent<Self, _OptionMenuModifier> {
        modifier(_OptionMenuModifier(isPlain: isPlain))
    }
}
