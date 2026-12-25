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
    /// An item of a menu, checked when it is the one chosen.
    case menuItem
}

/// The control a menu of options opens from.
public struct _OptionMenuAnchor {
    /// The identity of the area that was pressed, among the items drawn.
    public var region: UInt64
    public var controlSize: ControlSize
    /// The size of the titles of the control, which are also those of its menu.
    public var fontSize: Double
}

/// Shows a menu of titles over `anchor`, with the one at `selected` marked, and calls `choose` with the one picked.
public typealias _OptionMenuPresenter = (
    _ titles: [String], _ selected: Int?, _ anchor: _OptionMenuAnchor, _ choose: @escaping (Int) -> Void
) -> Void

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
    // The tag set further in is the one that counts.
    guard let selection = values._optionSelection, child.layoutValues[NodeTag.self] == nil else {
        let node = child.redrawing { child.items(in: $0) }
        node.layoutValues = child.layoutValues
        return node
    }
    let region = HitRegion(id: identity, kind: .option, action: { selection.select(tag) },
                           pressing: { selection.press(tag, $0) }, tag: tag)
    let hover = HitRegion(id: identity, kind: .hover, hover: { location, changed in
        if changed { selection.hover(tag, location != nil) }
    })
    let appearance = values._optionAppearance
    let palette = _ControlPalette(values.colorScheme)
    let selected = selection.selected == tag
    let scope = _AccessibilityScope.option(region, isSelected: selected, isEnabled: values.isEnabled)
    if appearance == .menuItem {
        return LayoutEngineBox(priority: child.priority, measure: { child.size($0) }, draw: { frame in
            let item = HitRegion(id: identity, kind: .press, action: { selection.select(tag) })
            var mark = MenuItemMark(role: .item, details: _MenuItemDetails(mark: selected ? .on : nil),
                                    label: child.items(in: frame))
            mark.read(values)
            item.menuItem = mark
            return [hitItem(item, frame: frame, identity: displayIdentity(identity))]
        })
    }
    // The circle of a radio button and the room between it and its title, for each size of controls.
    #if os(macOS) || os(Windows)
    let (circle, room): (Double, Double) = switch values.controlSize {
    case .mini: (10, 1)
    case .small: (12, 4)
    case .regular: (14, 5)
    case .large, .extraLarge: (16, 5)
    }
    #else
    let (circle, room) = (13.0, 6.0)
    #endif
    // Room around the content for what marks it: leading, trailing and above and below.
    let (leading, trailing, vertical): (Double, Double, Double) = switch appearance {
    case .plain, .menuItem: (0, 0, 0)
    case .segmented: (10, 10, 3)
    case .segmentedNative: (0, 0, 0)
    case .radio: (circle + room, 0, 0)
    }
    let node = LayoutEngineBox(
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
            var items: [DisplayListItem] = []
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
                #if os(macOS) || os(Windows)
                let button = RenderControl(.radio, size: values.controlSize.renderSizeCore, isOn: selected,
                                           isPressed: pressed, isEnabled: values.isEnabled).resolved(in: values)
                items.append(item(frame.origin.x, frame.origin.y + (frame.height - circle) / 2, circle, circle, .control(button)))
                #else
                let top = frame.origin.y + (frame.height - circle) / 2
                items.append(item(frame.origin.x, top, circle, circle, .strokeEllipse(
                    colorRed: 0.6, colorGreen: 0.6, colorBlue: 0.6, colorAlpha: 1, lineWidth: 1)))
                if selected {
                    items.append(item(frame.origin.x + 3, top + 3, 7, 7, .ellipse(
                        colorRed: 0, colorGreen: 0.48, colorBlue: 1, colorAlpha: 1)))
                }
                #endif
            }
            items += child.items(in: LayoutRect(
                x: frame.origin.x + leading, y: frame.origin.y + vertical,
                width: frame.width - leading - trailing, height: frame.height - vertical * 2))
            if values.isEnabled { items = inside(hitItem(hover, frame: frame, identity: small &+ 1), items) }
            return inside(option, items)
                .described(by: scope, in: frame)
        })
    if appearance == .radio { node.spacingSource = .node(child, keeping: .all) }
    node.forwardGuides(of: child) {
        LayoutRect(x: leading, y: vertical, width: $0.width - leading - trailing, height: $0.height - vertical * 2)
    }
    return node
}

extension _AccessibilityScope {
    /// One of the choices of a control.
    static func option(_ region: HitRegion, isSelected: Bool, isEnabled: Bool) -> _AccessibilityScope {
        let press = press(region, as: .radioButton, isEnabled: isEnabled)
        var details = press.details
        details.number = isSelected ? 1 : 0
        if isSelected { details.traits = .isSelected }
        return _AccessibilityScope(identity: press.identity, details: details, children: .combined)
    }
}

/// Whether the platform draws the circle of a radio button, which then shows that it is pressed by itself.
private var drawsNativeRadio: Bool {
    #if os(macOS) || os(Windows)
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
        wrapNode(&outputs, in: inputs) { child in
            let node = wrapOptionNode(child, tag: AnyHashable(value.value.tag), identity: UInt64(value.id.rawValue),
                                      values: environment.value)
            node.layoutValues = child.layoutValues
            if node.layoutValues[NodeTag.self] == nil { node.layoutValues[NodeTag.self] = AnyHashable(value.value.tag) }
            return node
        }
        return outputs
    }
}

/// The tag a `ForEach` gives a view that has none of its own.
struct _ImplicitTagModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let tag: AnyHashable

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<_ImplicitTagModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            let node = wrapOptionNode(child, tag: value.value.tag, identity: UInt64(value.id.rawValue),
                                      values: environment.value)
            node.layoutValues = child.layoutValues
            return node
        }
        return outputs
    }
}

private struct HidesMenuIndicatorKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the buttons that open a menu have no arrow.
    @_spi(Host) public var _hidesMenuIndicator: Bool {
        get { self[HidesMenuIndicatorKey.self] }
        set { self[HidesMenuIndicatorKey.self] = newValue }
    }
}

/// Draws, in place of the options it is applied to, a button with the title of the selected one that opens a menu of
/// all of them. The titles are the texts each tagged option draws.
public struct _OptionMenuModifier: _RemoveGlobalActorIsolation, ViewModifier {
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
            let toolbar = values._isInToolbar && !isPlain ? _ToolbarMetrics(values.controlSize) : nil
            var metrics = isPlain ? _PopupMetrics(height: 16, titleInset: 0, chevronSpace: 22, fontSize: 13)
                : values.controlSize.popupMetrics
            if let toolbar {
                (metrics.height, metrics.titleInset) = (toolbar.height, toolbar.menuPadding)
                metrics.chevronSpace = toolbar.menuGap + toolbar.menuArrow.width + toolbar.menuEnd
            }
            let hasArrow = isPlain || toolbar != nil || !values._hidesMenuIndicator
            if !hasArrow { metrics.chevronSpace = metrics.titleInset }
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
                Text(string).font(.system(size: metrics.fontSize))
                    .sizeThatFits(proposal: .unspecified, measurer: measurer, scale: values.displayScale)
            }
            /// How far below the top of the control its title starts.
            func titleTop() -> Double {
                let title = Text(verbatim: "Ag").font(.system(size: metrics.fontSize)), size = textSize("Ag")
                // A point over the middle in the larger ones.
                guard let toolbar else {
                    return ((metrics.height - size.height) / 2).rounded(.down) - (!isPlain && metrics.height >= 20 ? 1 : 0)
                }
                return toolbar.baseline - TextBaselines.of(title, size: size, measurer: measurer).first.rounded()
            }
            let node = LayoutEngineBox(
                priority: child.priority,
                measure: { proposal in
                    // Measuring the children here would measure them again while the row measures itself.
                    let proposal = toolbar == nil ? proposal : .unspecified
                    let width = isPlain ? textSize(title()).width + metrics.chevronSpace
                        : proposal.width.map { Double($0) } ?? (options().map { textSize($0.title).width }.max() ?? 0) + metrics.titleInset + metrics.chevronSpace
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
                        return item(x, frame.origin.y + ((frame.height - metrics.height) / 2).rounded(.down) + titleTop(), size.width, size.height, .text(
                            string: string, fontName: font.name, fontSize: font.size, isBold: font.isBold,
                            isItalic: false, colorRed: dark ? 1 : 0, colorGreen: dark ? 1 : 0,
                            colorBlue: dark ? 1 : 0, colorAlpha: enabled ? 216 / 255.0 : disabledInk))
                    }
                    func toolbarButton(_ toolbar: _ToolbarMetrics, _ title: String) -> [DisplayListItem] {
                        let look = _ToolbarLook(values), arrow = toolbar.popupArrow
                        let ink = enabled && !look.isActive ? _ToolbarLook.dimmedInk : look.labelInk(isPressed: isPressed)
                        var name = text(title, x: frame.origin.x + metrics.titleInset)
                        name.content = .text(string: title, fontName: font.name, fontSize: font.size, isBold: font.isBold, isItalic: false,
                                             colorRed: dark ? 1 : 0, colorGreen: dark ? 1 : 0, colorBlue: dark ? 1 : 0, colorAlpha: ink)
                        name.frame.y = Double(frame.minY) + titleTop()
                        let mark = arrow.item(at: Double(frame.maxX) - toolbar.menuEnd - toolbar.menuArrow.width / 2, in: frame, ink: ink,
                                              isDark: dark, identity: small)
                        return look.bezel(in: frame, fill: look.fill(isPressed: isPressed, isHovered: isHovered), hasLine: true,
                                          radius: toolbar.radius, identity: small) + [name, mark]
                    }
                    var bezel = RenderControl(.popupButton, size: values.controlSize.renderSizeCore,
                                              isPressed: isPressed, isEnabled: enabled).resolved(in: values)
                    bezel.showsIndicator = hasArrow
                    // AppKit draws the border of the ones with no arrow a little out of the place of the others.
                    let (inset, drop): (Double, Double) = switch values.controlSize {
                    case _ where hasArrow: (0, 0)
                    case .mini: (4, -1)
                    case .small: (1, 1)
                    case .regular: (0, -1)
                    case .large, .extraLarge: (2, 0)
                    }
                    var drawn = isPlain ? []
                        : [item(frame.origin.x + inset, frame.origin.y + drop, frame.width - 2 * inset, frame.height, .control(bezel))]
                    if enabled, isHovered, !isPressed, !isPlain, toolbar == nil {
                        let shade: Double = dark ? 1 : 0
                        drawn.append(item(frame.origin.x, frame.origin.y, frame.width, frame.height, .roundedRect(
                            cornerRadius: 5, colorRed: shade, colorGreen: shade, colorBlue: shade, colorAlpha: 0.05)))
                    }
                    let title = title()
                    if let toolbar {
                        drawn = toolbarButton(toolbar, title)
                    } else {
                        drawn.append(text(title, x: frame.origin.x + metrics.titleInset))
                    }
                    if !isPlain { drawn = drawn.asOneControl(in: frame, identity: small) }
                    func described(_ items: [DisplayListItem], opening region: HitRegion?) -> [DisplayListItem] {
                        var details = _AccessibilityDetails()
                        details.role = .popUpButton
                        details.value = title
                        details.isDisabled = region == nil ? true : nil
                        details.actions = region.map { region in
                            [_AccessibilityAction(.press) { _ = region._activateFromAccessibility() }]
                        } ?? []
                        return items.described(by: _AccessibilityScope(identity: small, details: details, children: .replaced), in: frame)
                    }
                    guard enabled else { return described(drawn, opening: nil) }
                    let region = HitRegion(id: identity, kind: .press, action: {
                        let found = options()
                        presenter?(
                            found.map(\.title), found.firstIndex { $0.region.tag == selection?.selected },
                            _OptionMenuAnchor(region: identity, controlSize: values.controlSize, fontSize: metrics.fontSize)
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
                    region.isControl = true
                    let hover = HitRegion(id: identity, kind: .hover, hover: { point, changed in
                        guard changed, let attr = weakHovered.attribute else { return }
                        attr.value = point != nil
                        host?.setNeedsUpdate()
                    })
                    return described(inside(hitItem(region, frame: frame, identity: small),
                                            inside(hitItem(hover, frame: frame, identity: small &+ 1), drawn)), opening: region)
                })
            node.setBaseline(top: titleTop(),
                             of: Text(verbatim: "Ag").font(.system(size: metrics.fontSize)), in: values)
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Makes the tagged views inside part of `selection`.
    nonisolated public func _optionSelection(_ selection: _OptionSelection) -> some View {
        environment(\._optionSelection, selection)
    }

    nonisolated public func _optionMenu(isPlain: Bool = false) -> ModifiedContent<Self, _OptionMenuModifier> {
        modifier(_OptionMenuModifier(isPlain: isPlain))
    }
}
