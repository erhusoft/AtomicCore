import Foundation
import struct AtomicGraphics.CGSize

// MARK: - TimelineSchedule

/// A schedule that emits a sequence of dates controlling view updates over time.
public protocol TimelineSchedule {
    typealias Mode = TimelineScheduleMode

    associatedtype Entries: Sequence where Self.Entries.Element == Date

    /// Computes the sequence of dates starting from the given date.
    func entries(from startDate: Date, mode: Self.Mode) -> Self.Entries
}

extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    /// A periodic schedule that emits dates at a fixed interval.
    public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule {
        PeriodicTimelineSchedule(from: startDate, by: interval)
    }
}

extension TimelineSchedule where Self == EveryMinuteTimelineSchedule {
    /// A schedule that emits dates on minute boundaries.
    public static var everyMinute: EveryMinuteTimelineSchedule {
        EveryMinuteTimelineSchedule()
    }
}

extension TimelineSchedule {
    /// An explicit timeline schedule from an arbitrary sequence of dates.
    public static func explicit<S: Sequence>(_ dates: S) -> ExplicitTimelineSchedule<[Date]> where S.Element == Date {
        ExplicitTimelineSchedule(Array(dates))
    }
}

// MARK: - TextAttribute & Custom Attributes

/// A custom styling attribute attached to formatted text runs.
public protocol TextAttribute: Hashable, Sendable {}

extension Text {
    /// Attaches a custom text attribute to this text view.
    public func customAttribute<T: TextAttribute>(_ value: T) -> Text {
        // Preserves declarative structure in cross-platform core
        self
    }
}

// MARK: - TextProxy

/// A proxy providing dimensional layout measurements for a text layout.
public struct TextProxy: @unchecked Sendable {
    private let textSize: AtomicGraphics.CGSize

    public init(textSize: AtomicGraphics.CGSize.PlatformValue = .init(width: 100, height: 20)) {
        self.textSize = .init(platformValue: textSize)
    }

    /// Measures the size that fits within the given proposed view size.
    public func sizeThatFits(_ proposal: ProposedViewSize) -> AtomicGraphics.CGSize.PlatformValue {
        AtomicGraphics.CGSize(
            width: proposal.width ?? textSize.width,
            height: proposal.height ?? textSize.height
        ).platformValue
    }
}

// MARK: - TextRenderer

/// A custom renderer responsible for drawing lines and glyphs of text.
public protocol TextRenderer: Animatable {
    /// Draws the text layout into the graphics context.
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext)

    /// Computes the required dimensions for rendering the given text.
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> AtomicGraphics.CGSize.PlatformValue

    /// The display insets or padding applied around the rendered text.
    var displayPadding: EdgeInsets { get }
}

extension TextRenderer {
    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }

    public func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> AtomicGraphics.CGSize.PlatformValue {
        text.sizeThatFits(proposal)
    }

    public var displayPadding: EdgeInsets {
        EdgeInsets()
    }
}

/// A view modifier that applies a custom text renderer to child text views.
public struct _TextRendererViewModifier<Renderer: TextRenderer>: ViewModifier, @unchecked Sendable {
    public var renderer: Renderer

    public init(renderer: Renderer) {
        self.renderer = renderer
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension View {
    /// Overrides the text rendering pipeline with a custom renderer.
    public func textRenderer<T: TextRenderer>(_ renderer: T) -> some View {
        modifier(_TextRendererViewModifier(renderer: renderer))
    }
}

// MARK: - _VAlignment

/// Internal vertical alignment primitives used for layout alignment calculations.
public enum _VAlignment: Hashable, Sendable {
    case top
    case center
    case bottom
}

// MARK: - SystemFormatStyle

/// Standard system formatting markers for date, time, and currency.
public enum SystemFormatStyle: Sendable {
    // Namespace marker enum conforming to Sendable
}
