import Foundation
import AtomicGraph

/// Where a menu finds its items: the buttons of its content, as they are when it is opened.
/// One line of a menu of actions.
public indirect enum _MenuEntry {
    /// A button: its title, what it does and the keys that press it.
    case action(title: String, action: () -> Void, shortcut: _KeyShortcut? = nil, details: _MenuItemDetails = .init())
    /// A button that cannot be chosen now, or a text.
    case disabled(title: String, shortcut: _KeyShortcut? = nil, details: _MenuItemDetails = .init())
    /// A line between groups, from a `Divider`.
    case separator
    /// The title of a group, from the header of a `Section`.
    case header(title: String)
    /// A `Menu` inside the menu.
    case submenu(title: String, entries: [_MenuEntry], details: _MenuItemDetails = .init())

    /// The buttons that can be chosen, in order, submenus included: what a menu of plain titles can show.
    public static func actions(in entries: [_MenuEntry]) -> [(title: String, action: () -> Void)] {
        entries.flatMap { entry -> [(title: String, action: () -> Void)] in
            switch entry {
            case let .action(title, action, _, _): [(title, action)]
            case let .submenu(_, children, _): actions(in: children)
            case .disabled, .separator, .header: []
            }
        }
    }
}

/// What an item of a menu shows beside its title.
public struct _MenuItemDetails {
    /// A check, or a dash for what stands for several values that are not the same.
    public enum Mark: Sendable { case on, mixed }
    public enum Badge: Sendable { case count(Int), text(String) }

    public var mark: Mark?
    public var subtitle: String?
    public var toolTip: String?
    public var badge: Badge?
    /// The first image of its label.
    @_spi(Host) public var image: DisplayListContent?
    /// What it shows instead when it is chosen and when it is not, for an item of a palette.
    @_spi(Host) public var stateImages: (on: DisplayListContent, off: DisplayListContent)?
    /// The keys that make this item take the place of the one before it.
    public var alternate: EventModifiers?
    /// Whether a submenu shows its items side by side.
    public var isPalette = false

    public init(mark: Mark? = nil, isPalette: Bool = false) {
        self.mark = mark
        self.isPalette = isPalette
    }
}

/// How the items of a palette look when they are chosen.
public enum _MenuStateImages: Equatable, Sendable {
    /// Like the others: each item makes its own image for each state.
    case own
    /// With a variant of their symbol.
    case variant(SymbolVariants)
}

/// What a view inside a menu is there. It travels in the hit region that stands for the view, with its action and its
/// keys.
struct MenuItemMark {
    enum Role {
        case item
        /// An item that only says something.
        case text
        case header
        case separator
        case submenu(_MenuSource)
    }

    var role: Role
    var details = _MenuItemDetails()
    /// Whether the label is made of several views: the second text goes under the first.
    var isSplit = false
    var isEnabled = true
    /// Whether a submenu without a title takes those of its items.
    var isNamedByItems = false
    var stateImages: _MenuStateImages?
    /// The label, drawn.
    var label: [DisplayListItem] = []

    /// Takes what the views around the item say of it.
    mutating func read(_ values: EnvironmentValues) {
        isEnabled = values.isEnabled
        details.badge = values._menuBadge
        details.alternate = values._menuAlternate
        stateImages = values._menuStateImages
    }

    /// The images of the item in each state, in place of the only one it has.
    private func images(of image: DisplayListContent) -> (on: DisplayListContent, off: DisplayListContent)? {
        switch stateImages {
        case nil: return nil
        case .own?: return (image, image)
        case let .variant(variant)?:
            switch image {
            case let .symbol(name, size, red, green, blue, alpha, mode):
                return (.symbol(name: variant.applied(to: name), pointSize: size, red: red, green: green, blue: blue,
                                alpha: alpha, mode: mode), image)
            case let .image(name, bundle, true):
                return (.image(name: variant.applied(to: name), bundle: bundle, isSystem: true), image)
            default: return (image, image)
            }
        }
    }

    func entry(action: @escaping () -> Void, shortcut: _KeyShortcut?, toolTip: String?) -> _MenuEntry {
        var texts: [String] = []
        var details = details
        details.toolTip = toolTip
        func read(_ items: [DisplayListItem]) {
            for item in items {
                switch item.content {
                case let .text(string, _, _, _, _, _, _, _, _)?: texts.append(string)
                case .symbol?, .encodedImage?, .image?: details.image = details.image ?? item.content
                case let .hitRegion(region)?: read(region.menuItem?.label ?? [])
                default: break
                }
            }
        }
        read(label)
        if case .item = role, let image = details.image, let images = images(of: image) {
            details.image = nil
            details.stateImages = images
        }
        let title = texts.first ?? ""
        if isSplit, texts.count > 1 { details.subtitle = texts[1] }
        switch role {
        case .separator: return .separator
        case .header: return .header(title: title)
        case .text: return .disabled(title: title, details: details)
        case .item:
            return isEnabled ? .action(title: title, action: action, shortcut: shortcut, details: details)
                : .disabled(title: title, shortcut: shortcut, details: details)
        case let .submenu(source):
            let entries = source.entries()
            let name = title.isEmpty && isNamedByItems ? _MenuEntry.titles(of: entries).joined(separator: " / ") : title
            return .submenu(title: name, entries: entries, details: details)
        }
    }
}

extension _MenuEntry {
    static func titles(of entries: [_MenuEntry]) -> [String] {
        entries.compactMap {
            switch $0 {
            case let .action(title, _, _, _), let .disabled(title, _, _), let .submenu(title, _, _): title
            case .separator, .header: nil
            }
        }
    }
}

/// Makes a view inside a menu an item of it.
public struct _MenuItemModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let mark: MenuItemMark
    let action: () -> Void

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_MenuItemModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let environment = inputs.base.environment
        wrapNode(&outputs, owner: inputs.owner) { child in
            let item = value.value
            let values = environment.value
            let identity = UInt64(value.id.rawValue)
            return LayoutEngineBox(priority: child.priority, measure: { child.size($0) }, draw: { frame in
                var mark = item.mark
                mark.read(values)
                mark.label = child.items(in: frame)
                let region = HitRegion(id: identity, kind: .press, action: item.action)
                region.menuItem = mark
                return [hitItem(region, frame: frame, identity: displayIdentity(identity))]
            })
        }
        return outputs
    }
}

/// Makes items of the texts of a menu that are not in one, so that they carry what the views around say of an item.
struct _LooseMenuTextModifier: _RemoveGlobalActorIsolation, ViewModifier {
    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let environment = inputs.base.environment
        let identity = UInt64(modifier.value.id.rawValue)
        wrapNode(&outputs, owner: inputs.owner) { child in
            let values = environment.value
            guard values._isInMenu else { return child }
            return child.redrawing { frame in
                let drawn = child.items(in: frame)
                let regions = drawn.filter { if case .hitRegion? = $0.content { true } else { false } }
                return drawn.enumerated().map { index, item in
                    guard case .text? = item.content, !regions.contains(where: {
                        LayoutRect(origin: $0.frame, size: $0.size).contains(item.frame)
                    }) else { return item }
                    let region = HitRegion(id: identity &+ UInt64(index), kind: .press)
                    var mark = MenuItemMark(role: .text, label: [item])
                    mark.read(values)
                    region.menuItem = mark
                    return hitItem(region, frame: LayoutRect(origin: item.frame, size: item.size),
                                   identity: displayIdentity(identity))
                }
            }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Lets the texts inside that are items of a menu by themselves show the badge, or take the keys, of an item.
    nonisolated public func _menuItemTexts() -> some View { modifier(_LooseMenuTextModifier()) }

    /// Makes this view, the label, an item of the menu it is in, which does `action`.
    public func _menuItem(
        _ details: _MenuItemDetails = .init(), isSplit: Bool = false, action: @escaping () -> Void
    ) -> ModifiedContent<Self, _MenuItemModifier> {
        modifier(_MenuItemModifier(mark: MenuItemMark(role: .item, details: details, isSplit: isSplit), action: action))
    }

    /// Makes this view an item of the menu it is in that only shows it.
    public func _menuText() -> ModifiedContent<Self, _MenuItemModifier> {
        modifier(_MenuItemModifier(mark: MenuItemMark(role: .text), action: {}))
    }

    /// Makes this view the title of the items that follow it in the menu.
    public func _menuHeader() -> ModifiedContent<Self, _MenuItemModifier> {
        modifier(_MenuItemModifier(mark: MenuItemMark(role: .header), action: {}))
    }
}

/// A line between the items of a menu.
public struct _MenuSeparator: _RemoveGlobalActorIsolation, View {
    public init() {}

    public var body: some View {
        Color.clear.modifier(_MenuItemModifier(mark: MenuItemMark(role: .separator), action: {}))
    }
}

/// A menu inside the menu it is in.
public struct _Submenu<Label: View, Content: View>: _RemoveGlobalActorIsolation, View {
    @State private var source = _MenuSource()
    let details: _MenuItemDetails
    let isNamedByItems: Bool
    let label: Label
    let content: Content

    public init(_ details: _MenuItemDetails = .init(), isNamedByItems: Bool = false,
                @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.details = details
        self.isNamedByItems = isNamedByItems
        self.label = label()
        self.content = content()
    }

    public var body: some View {
        // The items go behind, unseen, and are read once the menu is.
        ZStack {
            label
            Color.clear.frame(width: 0, height: 0)
        }
        .modifier(_MenuItemModifier(mark: MenuItemMark(role: .submenu(source), details: details,
                                                       isNamedByItems: isNamedByItems), action: {}))
        .background(_MenuContent(source: source) { content })
    }
}

private struct IsInMenuKey: EnvironmentKey { static var defaultValue: Bool { false } }
private struct MenuBadgeKey: EnvironmentKey { static var defaultValue: _MenuItemDetails.Badge? { nil } }
private struct MenuAlternateKey: EnvironmentKey { static var defaultValue: EventModifiers? { nil } }
private struct MenuStateImagesKey: EnvironmentKey { static var defaultValue: _MenuStateImages? { nil } }

extension EnvironmentValues {
    /// Whether the views are the items of a menu.
    public var _isInMenu: Bool {
        get { self[IsInMenuKey.self] }
        set { self[IsInMenuKey.self] = newValue }
    }

    /// What an item of a menu shows at its trailing end.
    public var _menuBadge: _MenuItemDetails.Badge? {
        get { self[MenuBadgeKey.self] }
        set { self[MenuBadgeKey.self] = newValue }
    }

    /// The keys that show an item of a menu instead of the one before it.
    public var _menuAlternate: EventModifiers? {
        get { self[MenuAlternateKey.self] }
        set { self[MenuAlternateKey.self] = newValue }
    }

    /// How the options of a palette look when they are chosen; `nil` for the look of the system.
    public var _menuStateImages: _MenuStateImages? {
        get { self[MenuStateImagesKey.self] }
        set { self[MenuStateImagesKey.self] = newValue }
    }
}

extension _ViewInputs {
    /// The inputs of the items of a menu.
    var inMenu: _ViewInputs {
        let parent = base.environment
        var inputs = self
        inputs.base = GraphInputs(time: base.time, environment: owner.apply {
            Attribute(ChildEnvironment(parent: parent) {
                $0._isInMenu = true
                $0._menuBadge = nil
                $0._menuAlternate = nil
                $0._menuStateImages = nil
                $0._optionSelection = nil
            })
        }, transaction: base.transaction, host: base.host)
        return inputs
    }
}

/// The items of a menu one after another, with a line around each section and its header over it.
public struct _MenuLines<Content: View>: _RemoveGlobalActorIsolation, View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack {
            Group(sections: content) { sections in
                ForEach(sections) { section in
                    if section.isLoose {
                        section.content
                    } else {
                        _MenuSeparator()
                        section.header._menuHeader()
                        section.content
                        _MenuSeparator()
                    }
                }
            }
        }
    }
}

/// Shows a menu of entries; each action runs when it is chosen.
public typealias _ActionMenuPresenter = (_ entries: [_MenuEntry]) -> Void

private struct ActionMenuPresenterKey: EnvironmentKey {
    static var defaultValue: _ActionMenuPresenter? { nil }
}

extension EnvironmentValues {
    /// Set by the platform, which owns the menus.
    public var _actionMenuPresenter: _ActionMenuPresenter? {
        get { self[ActionMenuPresenterKey.self] }
        set { self[ActionMenuPresenterKey.self] = newValue }
    }
}

/// Lists the entries of a menu as they are now. `_menuSource` fills it.
public final class _MenuSource: _Replaceable {
    public var entries: () -> [_MenuEntry] = { [] }

    /// Its view says what the entries are whenever it is evaluated.
    public var _isReplaceable: Bool { true }

    /// The buttons that can be chosen, in order.
    public func items() -> [(title: String, action: () -> Void)] {
        _MenuEntry.actions(in: entries())
    }

    public init() {}
}

/// The content of a menu of a view: nothing until the menu is opened, since an app may have hundreds of menus that
/// nobody opens. It stays until another menu is opened, so that what is chosen in it finds its state.
public struct _MenuContent<Content: View>: _RemoveGlobalActorIsolation, View {
    let source: _MenuSource
    let content: Content

    public init(source: _MenuSource, @ViewBuilder content: () -> Content) {
        self.source = source
        self.content = content()
    }

    public var body: Never { fatalError("_MenuContent has no body") }

    nonisolated public static func _makeView(view: _GraphValue<_MenuContent<Content>>, inputs: _ViewInputs) -> _ViewOutputs {
        let value = view.value
        let isOpen = inputs.owner.apply { Attribute(value: false) }
        var outputs = makeBranchOutputs(inputs: inputs.inMenu, selection: { isOpen.value }, make: { key, inputs in
            guard key == AnyHashable(true) else { return _ViewOutputs() }
            let content = inputs.owner.apply { Attribute(MenuLinesRule(view: value)) }
            return _MenuLines<Content>._makeView(view: _GraphValue(value: content), inputs: inputs)
        })
        guard let lines = outputs[LayoutOutputKey.self] else { return outputs }
        let place = OpenMenus.Place(isOpen: WeakAttribute(isOpen), lines: WeakAttribute(lines))
        setNode(makeLayoutOutput(in: inputs.owner) {
            // Read again whenever the content changes while it is open.
            _ = lines.value
            value.value.source.entries = { OpenMenus.open(place) }
            return LayoutEngineBox(measure: { _ in .zero }, draw: { _ in [] })
        }, in: &outputs, owner: inputs.owner)
        return outputs
    }
}

private struct MenuLinesRule<Content: View>: Rule {
    let view: Attribute<_MenuContent<Content>>

    var value: _MenuLines<Content> {
        let content = view.value.content
        return _MenuLines { content }
    }
}

/// The menus whose content is in the hierarchy: the last one opened, with those inside it.
private enum OpenMenus {
    struct Place {
        let isOpen: WeakAttribute<Bool>
        let lines: WeakAttribute<LayoutComputer>

        func set(_ value: Bool) {
            guard let attribute = isOpen.attribute, attribute.value != value else { return }
            attribute.value = value
        }
    }

    nonisolated(unsafe) private static var open: [Place] = []
    /// Reading a menu reads those inside it.
    nonisolated(unsafe) private static var depth = 0

    static func open(_ place: Place) -> [_MenuEntry] {
        if depth == 0 {
            let others = open.filter { $0.isOpen != place.isOpen }
            open.removeAll()
            others.forEach { $0.set(false) }
        }
        depth += 1
        defer { depth -= 1 }
        place.set(true)
        if !open.contains(where: { $0.isOpen == place.isOpen }) { open.append(place) }
        guard let engine = place.lines.attribute?.value.engine else { return [] }
        return menuEntries(in: engine.items(in: LayoutRect(size: engine.size(ProposedLayoutSize.unspecified))))
    }
}

/// Keeps the content of a menu in the hierarchy without drawing it, and tells `source` how to list its entries.
///
/// The content is drawn apart and read back in order: a press region is a button, titled by the texts inside it, or a
/// submenu when it carries entries of its own; a thin line outside buttons is a separator, and a text outside buttons is
/// an item that does nothing. The views of the framework say what they are with `_MenuItemModifier`.
public struct _MenuSourceModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var source: _MenuSource

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_MenuSourceModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs.inMenu)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            value.value.source.entries = {
                menuEntries(in: child.items(in: LayoutRect(size: child.size(ProposedLayoutSize.unspecified))))
            }
            return LayoutEngineBox(priority: child.priority, measure: { _ in .zero }, draw: { _ in [] })
        }
        return outputs
    }
}

/// Reads the entries of a menu from its content, drawn.
private func menuEntries(in drawn: [DisplayListItem]) -> [_MenuEntry] {
    func rect(_ item: DisplayListItem) -> LayoutRect { LayoutRect(origin: item.frame, size: item.size) }
    func inside(_ item: DisplayListItem, _ area: LayoutRect) -> Bool {
        item.frame.x >= area.origin.x && item.frame.x < area.origin.x + area.width
            && item.frame.y >= area.origin.y && item.frame.y < area.origin.y + area.height
    }
    // What a text field holds is not an item.
    let buttons = drawn.filter {
        if case let .hitRegion(region)? = $0.content { region.kind == .press || region.kind == .textInput } else { false }
    }
    func toolTip(of area: LayoutRect) -> String? {
        drawn.lazy.compactMap { item -> String? in
            guard case let .hitRegion(region)? = item.content, region.kind == .help else { return nil }
            let place = rect(item)
            let isAround = place.minX <= area.minX + 0.5 && place.minY <= area.minY + 0.5
                && place.maxX >= area.maxX - 0.5 && place.maxY >= area.maxY - 0.5
            return isAround ? region.tag as? String : nil
        }.first
    }
    var entries: [_MenuEntry] = []
    for item in drawn {
        switch item.content {
        case let .hitRegion(region)? where region.menuItem != nil:
            guard let mark = region.menuItem else { continue }
            let entry = mark.entry(action: region.action, shortcut: region.shortcut, toolTip: toolTip(of: rect(item)))
            // A section without a header has none here either.
            if case .header(title: "") = entry { continue }
            entries.append(entry)
        case let .hitRegion(region)? where region.kind == .press:
            let area = rect(item)
            let title = drawn.compactMap { other -> String? in
                guard case let .text(string, _, _, _, _, _, _, _, _)? = other.content, inside(other, area) else { return nil }
                return string
            }.joined(separator: " ")
            let children = region.menu()
            if children.isEmpty {
                entries.append(.action(title: title, action: region.action, shortcut: region.shortcut))
            } else {
                // The arrow a `Menu` draws beside its label is not part of its title.
                let name = title.replacingOccurrences(of: "\u{2335}", with: "").trimmingCharacters(in: .whitespaces)
                entries.append(.submenu(title: name, entries: children))
            }
        case let .text(string, _, _, _, _, _, _, _, _)? where !buttons.contains(where: { inside(item, rect($0)) }):
            entries.append(.disabled(title: string))
        case .symbol?, .image?, .encodedImage?:
            guard !buttons.contains(where: { inside(item, rect($0)) }) else { continue }
            var details = _MenuItemDetails()
            details.image = item.content
            entries.append(.disabled(title: "", details: details))
        case .fillRect? where item.size.height <= 1.5 && item.size.height > 0
                && !buttons.contains(where: { inside(item, rect($0)) }):
            entries.append(.separator)
        default:
            break
        }
    }
    return entries
}

/// The modifier with which a `Menu` marks its button: pressing runs `present`, and a menu that holds it lists
/// `source` as a submenu.
public struct _MenuButtonModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var source: _MenuSource
    public var present: () -> Void
    public var pressing: (Bool) -> Void = { _ in }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_MenuButtonModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, inputs: inputs, source: modifier.value, environment: inputs.base.environment,
                     accessibility: { .press($1, as: .popUpButton, isEnabled: $2) }) {
            let source = $0.source
            let region = HitRegion(id: $1, kind: .press, action: $0.present, pressing: $0.pressing, menu: { source.entries() })
            region.isControl = true
            return region
        }
        return outputs
    }
}

nonisolated extension View {
    /// Marks this view as the button of a menu whose entries are in `source`.
    nonisolated public func _menuButton(
        _ source: _MenuSource,
        pressing: @escaping (Bool) -> Void = { _ in },
        present: @escaping () -> Void
    ) -> ModifiedContent<Self, _MenuButtonModifier> {
        modifier(_MenuButtonModifier(source: source, present: present, pressing: pressing))
    }

    nonisolated public func _menuSource(_ source: _MenuSource) -> ModifiedContent<Self, _MenuSourceModifier> {
        modifier(_MenuSourceModifier(source: source))
    }
}
