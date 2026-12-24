import Foundation

/// Types used to identify custom alignment guides (`SwiftUI.AlignmentID`).
public protocol AlignmentID: Sendable {
    /// Computes the value of the alignment guide.
    static func defaultValue(in context: ViewDimensions) -> CGFloat
}


/// A set of keyboard and pointer modifier keys (`SwiftUI.EventModifiers`).
public struct EventModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    public static let capsLock = EventModifiers(rawValue: 1 << 0)
    public static let shift = EventModifiers(rawValue: 1 << 1)
    public static let control = EventModifiers(rawValue: 1 << 2)
    public static let option = EventModifiers(rawValue: 1 << 3)
    public static let command = EventModifiers(rawValue: 1 << 4)
    public static let numericPad = EventModifiers(rawValue: 1 << 5)
    public static let function = EventModifiers(rawValue: 1 << 6)

    public static let all: EventModifiers = [.capsLock, .shift, .control, .option, .command, .numericPad, .function]
}

/// An elliptical gradient shape style (`SwiftUI.EllipticalGradient`).
public struct EllipticalGradient: ShapeStyle, Sendable {
    public let gradient: Gradient
    public let center: UnitPoint
    public let startRadiusFraction: Double
    public let endRadiusFraction: Double

    public init(
        gradient: Gradient,
        center: UnitPoint = .center,
        startRadiusFraction: Double = 0,
        endRadiusFraction: Double = 0.5
    ) {
        self.gradient = gradient
        self.center = center
        self.startRadiusFraction = startRadiusFraction
        self.endRadiusFraction = endRadiusFraction
    }

    public init(
        stops: [Gradient.Stop],
        center: UnitPoint = .center,
        startRadiusFraction: Double = 0,
        endRadiusFraction: Double = 0.5
    ) {
        self.init(gradient: Gradient(stops: stops), center: center,
                  startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    public init(
        colors: [Color],
        center: UnitPoint = .center,
        startRadiusFraction: Double = 0,
        endRadiusFraction: Double = 0.5
    ) {
        self.init(
            gradient: Gradient(colors: colors),
            center: center,
            startRadiusFraction: startRadiusFraction,
            endRadiusFraction: endRadiusFraction
        )
    }
}

/// A view that represents a shape filled with a specific shape style (`SwiftUI.FillShapeView`).
public struct FillShapeView<Content: Shape, Style: ShapeStyle, Background: View>: _RemoveGlobalActorIsolation, View {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    /// What is behind the shape, such as the same one with a line.
    public var background: Background

    public init(shape: Content, style: Style, fillStyle: FillStyle, background: Background) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
        self.background = background
    }

    public var body: some View {
        _ShapeView(shape: shape, style: style, fillStyle: fillStyle).background(background)
    }
}

/// An identifier key for custom alignment guides (`SwiftUI.AlignmentKey`).
public struct AlignmentKey: Hashable, Sendable {
    public let id: ObjectIdentifier

    public init(_ id: ObjectIdentifier) {
        self.id = id
    }

    public init<T: AlignmentID>(_ type: T.Type) {
        self.id = ObjectIdentifier(type)
    }
}

/// Context information during animation evaluation (`SwiftUI.AnimationContext`).
public struct AnimationContext<Value: VectorArithmetic>: @unchecked Sendable {
    public var state: AnimationState<Value>
    public var isLogicallyComplete: Bool
    public var environment: EnvironmentValues

    public init(
        state: AnimationState<Value> = AnimationState<Value>(value: .zero),
        isLogicallyComplete: Bool = false,
        environment: EnvironmentValues = EnvironmentValues()
    ) {
        self.state = state
        self.isLogicallyComplete = isLogicallyComplete
        self.environment = environment
    }

    public func withState<T: VectorArithmetic>(_ state: AnimationState<T>) -> AnimationContext<T> {
        AnimationContext<T>(state: state, isLogicallyComplete: isLogicallyComplete, environment: environment)
    }
}

extension EllipticalGradient: View {
    /// The gradient fills the space it is given.
    public var body: some View { Rectangle().fill(self) }
}
