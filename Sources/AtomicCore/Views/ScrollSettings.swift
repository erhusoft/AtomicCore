import AtomicGraph
import AtomicGraphics
import Foundation

/// What the modifiers around a scroll view ask of it.
@_spi(Host) public struct _ScrollSettings {
    /// The room left around the content, inside what scrolls.
    public var contentMargins = EdgeInsets()
    /// Whether the content leaves room for the bar in its own margins, as a form does.
    public var barIsInMargins = false
    /// The room left around the scroll indicators.
    public var indicatorMargins = EdgeInsets()
    public var isClipDisabled = false
    /// Whether what scrolls does not show behind the safe area around it.
    public var staysInSafeArea = false
    /// Whether the bars show only their knob, without the strip behind it, as in a sidebar.
    public var hidesBarStrip = false
    /// What is shown at first, and what stays in place when the content or the scroll view change size.
    public var initialAnchor: UnitPoint?
    public var sizeChangesAnchor: UnitPoint?
    /// Where content smaller than the scroll view goes.
    public var alignmentAnchor: UnitPoint?
    /// How far each line of a wheel with notches goes: a row, where there are rows.
    public var wheelLine = Self.wheelLine
    public static let wheelLine = 10.0
    var phaseObservers: [(ScrollPhase, ScrollPhase, ScrollGeometry) -> Void] = []
    var visibilityObservers: [ScrollTargetVisibilityObserver] = []

    public init() {}
}

/// Hears which of the marked views of a scroll view are shown.
final class ScrollTargetVisibilityObserver {
    let threshold: Double
    let update: ([AnyHashable]) -> Void
    var last: [AnyHashable]?

    init(threshold: Double, update: @escaping ([AnyHashable]) -> Void) {
        self.threshold = threshold
        self.update = update
    }
}

private struct ScrollSettingsKey: EnvironmentKey {
    static var defaultValue: _ScrollSettings { _ScrollSettings() }
}

extension EnvironmentValues {
    @_spi(Host) public var _scrollSettings: _ScrollSettings {
        get { self[ScrollSettingsKey.self] }
        set { self[ScrollSettingsKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Hears how the scroll views within go from resting to moving and back
    /// (`SwiftUI.View.onScrollPhaseChange(_:)`).
    nonisolated public func onScrollPhaseChange(
        _ action: @escaping (_ oldPhase: ScrollPhase, _ newPhase: ScrollPhase) -> Void
    ) -> some View {
        _onScrollPhaseChange { old, new, _ in action(old, new) }
    }

    @_spi(Host) nonisolated public func _onScrollPhaseChange(
        _ action: @escaping (ScrollPhase, ScrollPhase, ScrollGeometry) -> Void
    ) -> some View {
        transformEnvironment(\._scrollSettings) { $0.phaseObservers.append(action) }
    }

    /// Ties the identifier of the view at `anchor` of the scroll views within to `id`, both ways
    /// (`SwiftUI.View.scrollPosition(id:anchor:)`).
    nonisolated public func scrollPosition<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View {
        let position = Binding<ScrollPosition>(
            get: { id.wrappedValue.map { ScrollPosition(id: $0) } ?? .positionedByUser }, set: { _ in })
        return environment(\._scrollPositionRequest, _ScrollPositionRequest(position: position, anchor: anchor) { shown in
            if let shown = shown.base as? ID, id.wrappedValue != shown { id.wrappedValue = shown }
        })
        .environment(\._marksScrollTargets, true)
    }

    /// Calls `action` when at least `threshold` of this view starts or stops being shown by the scroll view around it
    /// (`SwiftUI.View.onScrollVisibilityChange(threshold:_:)`).
    nonisolated public func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping (Bool) -> Void) -> some View {
        modifier(_ScrollVisibilityModifier(threshold: threshold, action: action))
    }

    /// Calls `action` with the identifiers of the views shown by at least `threshold` in the scroll view within, each
    /// time they change (`SwiftUI.View.onScrollTargetVisibilityChange(idType:threshold:_:)`).
    nonisolated public func onScrollTargetVisibilityChange<ID: Hashable>(
        idType: ID.Type, threshold: Double = 0.5, _ action: @escaping ([ID]) -> Void
    ) -> some View {
        modifier(_ScrollTargetVisibilityModifier(threshold: threshold) { action($0.compactMap { $0.base as? ID }) })
    }
}

private struct _ScrollTargetVisibilityModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let threshold: Double
    let action: ([AnyHashable]) -> Void
    @State private var observer = Holder()

    final class Holder {
        var value: ScrollTargetVisibilityObserver?
        var action: ([AnyHashable]) -> Void = { _ in }
    }

    func body(content: Content) -> some View {
        let holder = observer
        holder.action = action
        let observer = holder.value ?? ScrollTargetVisibilityObserver(threshold: threshold) { [weak holder] in holder?.action($0) }
        holder.value = observer
        return content.transformEnvironment(\._scrollSettings) { $0.visibilityObservers.append(observer) }
            .environment(\._marksScrollTargets, true)
    }
}

/// How much of `frame` is inside `visible`, from 0 to 1.
func visibleFraction(of frame: LayoutRect, in visible: LayoutRect) -> Double {
    let width = min(frame.maxX, visible.maxX) - max(frame.minX, visible.minX)
    let height = min(frame.maxY, visible.maxY) - max(frame.minY, visible.minY)
    guard width >= 0, height >= 0 else { return 0 }
    func part(_ inside: Double, _ whole: Double) -> Double { whole > 0 ? inside / whole : 1 }
    return part(width, frame.width) * part(height, frame.height)
}

struct _ScrollVisibilityModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let threshold: Double
    let action: (Bool) -> Void

    func body(content: Content) -> some View {
        content
    }

    private final class Last { var isVisible = false }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let last = Last()
        weak let host = inputs.base.host
        wrapNode(&outputs, in: inputs) { child in
            let modifier = value.value
            return child.redrawing { frame in
                if let visible = LazyDrawing.followed.visible {
                    let fraction = visibleFraction(of: frame, in: visible)
                    let isVisible = fraction > 0 && fraction >= modifier.threshold
                    if isVisible != last.isVisible, let host {
                        last.isVisible = isVisible
                        host.asyncTransaction { _ in modifier.action(isVisible) }
                    }
                }
                return child.items(in: frame)
            }
        }
        return outputs
    }
}

// MARK: - Transitions while scrolling

/// Changes how a view is drawn as it comes into and goes out of the scroll view around it.
@_spi(Host) public struct _ScrollTransitionModifier<Effect: VisualEffect>: _RemoveGlobalActorIsolation, ViewModifier {
    /// How a side of the scroll view changes the view.
    public struct Side {
        /// How much of the view has to be shown for it to be at rest, from 0 to 1.
        public var visibleFraction: Double
        /// How far in from the edge of the scroll view it is measured, in points.
        public var inset: Double
        /// Whether the effect follows the scroll, or it is on or off.
        public var isInteractive: Bool
        public var isIdentity: Bool
        public var animation: Animation?
        public var curve: (Double) -> Double

        public init(visibleFraction: Double, inset: Double, isInteractive: Bool, isIdentity: Bool, animation: Animation?,
                    curve: @escaping (Double) -> Double) {
            self.visibleFraction = visibleFraction
            self.inset = inset
            self.isInteractive = isInteractive
            self.isIdentity = isIdentity
            self.animation = animation
            self.curve = curve
        }
    }

    let axis: Axis?
    let topLeading: Side
    let bottomTrailing: Side
    /// The effect at rest (0), before the view comes in (-1 when it is past the end, 1 when before the start).
    let effect: (Int) -> Effect

    public init(axis: Axis?, topLeading: Side, bottomTrailing: Side, effect: @escaping (Int) -> Effect) {
        self.axis = axis
        self.topLeading = topLeading
        self.bottomTrailing = bottomTrailing
        self.effect = effect
    }

    public func body(content: Content) -> some View {
        content
    }

    /// How far the view is into the transition of a side: below 0 the top, above 0 the bottom.
    private func progress(of frame: LayoutRect, in visible: LayoutRect, scrollsVertically: Bool) -> Double {
        let isVertical = axis.map { $0 == .vertical } ?? scrollsVertically
        let start = isVertical ? frame.minY : frame.minX, end = isVertical ? frame.maxY : frame.maxX
        let length = max(1, end - start)
        func amount(_ hidden: Double, _ side: Side) -> Double {
            guard !side.isIdentity else { return 0 }
            let hidden = hidden + side.inset
            if side.isInteractive {
                return side.curve(min(1, max(0, hidden / (length * max(side.visibleFraction, 0.0001)))))
            }
            return hidden > length * (1 - side.visibleFraction) ? 1 : 0
        }
        let top = amount((isVertical ? visible.minY : visible.minX) - start, topLeading)
        let bottom = amount(end - (isVertical ? visible.maxY : visible.maxX), bottomTrailing)
        return top > bottom ? -top : bottom
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value, environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            let modifier = value.value
            let identity = displayIdentity(value.id)
            func steps(_ phase: Int) -> [_VisualEffectStep] {
                (modifier.effect(phase) as? any _VisualEffectSteps)?._steps ?? []
            }
            let rest = steps(0)
            return child.redrawing { frame in
                let drawing = LazyDrawing.followed
                guard let visible = drawing.visible else { return child.items(in: frame) }
                let progress = modifier.progress(of: frame, in: visible, scrollsVertically: drawing.scrollsVertically)
                guard progress != 0 else {
                    return _VisualEffectModifier<Effect>.apply(rest, to: child, in: frame, identity: identity,
                                                               environment: environment)
                }
                let far = steps(progress < 0 ? -1 : 1)
                let mixed = zip(rest, far).map { $0.interpolated(to: $1, amount: abs(progress)) }
                return _VisualEffectModifier<Effect>.apply(
                    rest.count == far.count ? mixed : far, to: child.drawingEverything(), in: frame, identity: identity,
                    environment: environment)
            }
        }
        return outputs
    }
}

extension _VisualEffectStep {
    /// The step `amount` of the way to `other`, when both are of the same kind.
    func interpolated(to other: Self, amount: Double) -> Self {
        func mix(_ from: Double, _ to: Double) -> Double { from + (to - from) * amount }
        func mix(_ from: UnitPoint, _ to: UnitPoint) -> UnitPoint {
            UnitPoint(x: from.x + (to.x - from.x) * amount, y: from.y + (to.y - from.y) * amount)
        }
        switch (self, other) {
        case let (.offset(a), .offset(b)):
            return .offset(.init(width: mix(a.width, b.width), height: mix(a.height, b.height)))
        case let (.opacity(a), .opacity(b)): return .opacity(mix(a, b))
        case let (.scale(a, p), .scale(b, q)):
            return .scale(.init(width: mix(a.width, b.width), height: mix(a.height, b.height)), mix(p, q))
        case let (.rotation(a, p), .rotation(b, q)): return .rotation(mix(a, b), mix(p, q))
        case let (.blur(a, opaque), .blur(b, _)): return .blur(mix(a, b), opaque: opaque)
        case let (.rotation3D(a), .rotation3D(b)):
            return .rotation3D(_Rotation3DEffect(
                angle: .radians(mix(a.angle.radians, b.angle.radians)), axis: b.axis, anchor: b.anchor,
                anchorZ: CGFloat(mix(Double(a.anchorZ), Double(b.anchorZ))),
                perspective: CGFloat(mix(Double(a.perspective), Double(b.perspective)))))
        case let (.content(.beginColorMatrix(a)), .content(.beginColorMatrix(b))):
            return .content(.beginColorMatrix(a.interpolated(to: b, amount: amount)))
        default: return amount < 0.5 ? self : other
        }
    }
}
