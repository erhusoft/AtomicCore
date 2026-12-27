import AtomicGraph

/// The place of a branch or a `ForEach` among the elements of its container, for the elements it makes with it.
final class LifecycleSlot {
    let around: LifecycleSlot?
    let serial: Int

    init(around: LifecycleSlot?, serial: Int) {
        self.around = around
        self.serial = serial
    }

    var path: [Int] { (around?.path ?? []) + [serial] }
}

/// When something was made, among the rest of its part of the tree. What is made later is told first.
struct LifecycleOrder: Comparable {
    /// Set for the elements that are made at once with their container, which are in the order they are written.
    var slot: LifecycleSlot?
    var major: Int
    var minor = 0

    static func < (one: LifecycleOrder, other: LifecycleOrder) -> Bool {
        if one.slot === other.slot { return (one.major, one.minor) < (other.major, other.minor) }
        return one.path.lexicographicallyPrecedes(other.path)
    }

    static func == (one: LifecycleOrder, other: LifecycleOrder) -> Bool { one.path == other.path }

    private var path: [Int] { (slot?.path ?? []) + [major, minor] }
}

/// A part of the tree that comes and goes on its own, such as the content of a branch or an element of a `ForEach`. It
/// tells in which order the views inside hear of what happens to them.
final class LifecycleScope {
    let parent: LifecycleScope?
    let order: LifecycleOrder
    /// The branch or the row it was written in, when it is an element of a container: with it goes the element.
    let around: LifecycleScope?
    /// Whether what is inside goes away before anything else happens, as the content of an `AnyView` and a view with the
    /// identity transition do.
    var goesFirst: Bool
    /// Whether it was taken out of the tree.
    var hasLeft = false

    init(parent: LifecycleScope?, order: LifecycleOrder, around: LifecycleScope? = nil, goesFirst: Bool = false) {
        self.parent = parent
        self.order = order
        self.around = around
        self.goesFirst = goesFirst
    }

    /// What was taken out of the tree with this inside, if anything was.
    var departed: LifecycleScope? { hasLeft ? self : around?.departed }

    /// This scope and those it is part of, from the outermost.
    var path: [LifecycleScope] {
        var path: [LifecycleScope] = []
        var scope: LifecycleScope? = self
        while let next = scope {
            path.append(next)
            scope = next.parent
        }
        return path.reversed()
    }
}

/// The container that a view is an element of.
///
/// SwiftUI goes over what is written in a container first, which is when it takes note of each `onChange`, and makes its
/// elements afterwards. All of them are parts of the container, however deep in branches they are written.
struct LifecycleContainer {
    let order: Int
    /// Identifies the layout container for flattening/wrapping, which may differ from `order` when an inner container
    /// (like `GridRow` inside `Grid`) shares its parent's lifecycle container [O: AtomicUI/Probes, `nesting`].
    let layout: Int
    /// Where the container is.
    let scope: LifecycleScope?
    /// The branch or the row that is being gone over.
    var written: LifecycleScope?
    /// The branch or the `ForEach` that is making its first elements.
    var slot: LifecycleSlot?
    /// The view around several elements that hears of its life with the first and the last of them.
    var group: LifecycleMarker.Identity?
}

/// When a view hears of its life among the others, as in SwiftUI: what is around a part of the tree that comes and goes
/// before what is inside, and in the same part what was made last first.
struct LifecyclePlace {
    let path: [LifecycleScope]
    let order: LifecycleOrder

    init(scope: LifecycleScope?, order: LifecycleOrder) {
        path = scope?.path ?? []
        self.order = order
    }

    func isBefore(_ other: LifecyclePlace) -> Bool {
        for (one, two) in zip(path, other.path) where one !== two { return one.order > two.order }
        return path.count == other.path.count ? order > other.order : path.count < other.path.count
    }

    /// The outermost part of those it is in that is gone.
    var element: LifecycleScope? { path.first { $0.departed != nil } }

    var goesFirst: Bool { element?.departed?.goesFirst ?? false }
}

/// The type of a view that may stand for a different number of views as it changes.
protocol _VaryingView {
    /// - Parameter alone: Whether it is where only one view goes, and not in a container.
    static func _varies(alone: Bool) -> Bool
}

extension ForEach: _VaryingView where Content: View {
    static func _varies(alone: Bool) -> Bool { true }
}

extension Optional: _VaryingView where Wrapped: View {
    static func _varies(alone: Bool) -> Bool { true }
}

extension _ConditionalContent: _VaryingView where TrueContent: View, FalseContent: View {
    static func _varies(alone: Bool) -> Bool { true }
}

extension AnyView: _VaryingView {
    static func _varies(alone: Bool) -> Bool { !alone }
}

extension EmptyView: _VaryingView {
    static func _varies(alone: Bool) -> Bool { true }
}

extension Group: _VaryingView where Content: View {
    static func _varies(alone: Bool) -> Bool { _viewVaries(Content.self, alone: alone) }
}

extension ModifiedContent: _VaryingView where Content: View, Modifier: ViewModifier {
    static func _varies(alone: Bool) -> Bool { _viewVaries(Content.self, alone: alone) }
}

extension TupleView: _VaryingView {
    static func _varies(alone: Bool) -> Bool { false }
}

private struct VaryingKey: Hashable {
    let type: ObjectIdentifier
    let alone: Bool
}

private nonisolated(unsafe) var knownVarying: [VaryingKey: Bool] = [:]

/// Whether views of `type` may stand for a different number of views as they change, themselves or through the body of a
/// view of the app.
/// - Parameter alone: Whether it is where only one view goes, and not in a container: an `AnyView` is that one.
func _viewVaries(_ type: any View.Type, alone: Bool = false) -> Bool {
    let key = VaryingKey(type: ObjectIdentifier(type), alone: alone)
    if let known = knownVarying[key] { return known }
    // A view whose body holds itself does not go round for ever.
    knownVarying[key] = false
    func body<V: View>(of type: V.Type) -> Bool {
        V.Body.self != Never.self && !isWhole(type) && _viewVaries(V.Body.self, alone: alone)
    }
    let varies = if let varying = type as? any _VaryingView.Type { varying._varies(alone: alone) } else { body(of: type) }
    knownVarying[key] = varies
    return varies
}

/// Whether views of `type` are several views written one after another, and not all of them may be missing.
func _viewIsSeveral(_ type: any View.Type) -> Bool {
    guard let several = type as? any _SeveralViews.Type else { return false }
    let key = ObjectIdentifier(type)
    if let known = knownSeveral[key] { return known }
    let isSeveral = several._isAny
    knownSeveral[key] = isSeveral
    return isSeveral
}

private nonisolated(unsafe) var knownSeveral: [ObjectIdentifier: Bool] = [:]

private protocol _SeveralViews {
    /// Whether at least one of them is always there.
    static var _isAny: Bool { get }
}

extension TupleView: _SeveralViews {
    fileprivate static var _isAny: Bool {
        storedFields(of: T.self)?.contains { ($0.type as? any View.Type).map { !_viewVaries($0) } ?? false } ?? false
    }
}

/// A view made of another with modifiers, which is for a container what the one inside is.
@_spi(Host) public protocol _ViewAround {}

private nonisolated(unsafe) var knownWhole: [ObjectIdentifier: Bool] = [:]

/// Whether views of `type` are one view for the container they are in whatever they are made of, as the controls are.
/// The body of a view of the app, on the other hand, is as if it were written there.
func isWhole<V: View>(_ type: V.Type) -> Bool {
    guard V.Body.self != Never.self else { return false }
    let key = ObjectIdentifier(type)
    if let known = knownWhole[key] { return known }
    let name = _typeName(type, qualified: true)
    let whole = ["AtomicCore.", "AtomicUI.", "AtomicKit."].contains(where: name.hasPrefix) && !_viewSplits(type)
        && !(type is any _ViewAround.Type)
    knownWhole[key] = whole
    return whole
}
