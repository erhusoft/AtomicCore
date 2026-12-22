import Foundation
import AtomicGraph

/// Where a menu finds its items: the buttons of its content, as they are when it is opened.
/// One line of a menu of actions.
public indirect enum _MenuEntry {
    /// A button: its title, what it does and the keys that press it.
    case action(title: String, action: () -> Void, shortcut: _KeyShortcut? = nil)
    /// A button that cannot be chosen now.
    case disabled(title: String)
    /// A line between groups, from a `Divider`.
    case separator
    /// The title of a group, from the header of a `Section`.
    case header(title: String)
    /// A `Menu` inside the menu.
    case submenu(title: String, entries: [_MenuEntry])

    /// The buttons that can be chosen, in order, submenus included: what a menu of plain titles can show.
    public static func actions(in entries: [_MenuEntry]) -> [(title: String, action: () -> Void)] {
        entries.flatMap { entry -> [(title: String, action: () -> Void)] in
            switch entry {
            case let .action(title, action, _): [(title, action)]
            case let .submenu(_, children): actions(in: children)
            case .disabled, .separator, .header: []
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
public final class _MenuSource {
    public var entries: () -> [_MenuEntry] = { [] }

    /// The buttons that can be chosen, in order.
    public func items() -> [(title: String, action: () -> Void)] {
        _MenuEntry.actions(in: entries())
    }

    public init() {}
}

/// Keeps the content of a menu in the hierarchy without drawing it, and tells `source` how to list its entries.
///
/// The content is drawn apart and read back in order: a press region is a button, titled by the texts inside it, or a
/// submenu when it carries entries of its own; a thin line outside buttons is a separator; a text outside buttons is a
/// header, or a disabled button when it is faded.
public struct _MenuSourceModifier: ViewModifier {
    public var source: _MenuSource

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_MenuSourceModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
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
    let buttons = drawn.filter {
        if case let .hitRegion(region)? = $0.content { region.kind == .press } else { false }
    }
    var entries: [_MenuEntry] = []
    for item in drawn {
        switch item.content {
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
        case let .text(string, _, _, _, _, _, _, _, alpha)? where !buttons.contains(where: { inside(item, rect($0)) }):
            entries.append(alpha < 0.45 ? .disabled(title: string) : .header(title: string))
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
public struct _MenuButtonModifier: ViewModifier {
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
        addHitRegion(&outputs, owner: inputs.owner, source: modifier.value, environment: inputs.base.environment) {
            let source = $0.source
            return HitRegion(id: $1, kind: .press, action: $0.present, pressing: $0.pressing, menu: { source.entries() })
        }
        return outputs
    }
}

extension View {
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
