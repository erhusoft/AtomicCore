/// Properties invalidated on a renderer host (`SwiftUI.ViewRendererHostProperties`, passed to
/// `ViewRendererHost.invalidateProperties(_:mayDeferUpdate:)` and `GraphHost.setNeedsUpdate(mayDeferUpdate:values:)`
/// [O, FASE2 §2.1]).
///
/// The exact bit values in Apple's binary are [?]; the option cases reflect the causes observed in FASE2 §2.1
/// (environment, geometry/size, time, root view/content).
@_spi(Host) public struct ViewRendererHostProperties: OptionSet, Equatable, Sendable {
    @_spi(Host) public let rawValue: UInt32

    @_spi(Host) public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// Root view / content property (`ImageRendererHost.content.setter` [O, FASE2 §2.1]) [?].
    @_spi(Host) public static let rootView = ViewRendererHostProperties(rawValue: 1 << 0)

    /// Environment property (`CAHostingLayer.environmentOverride.didset` [O, FASE2 §2.1]) [?].
    @_spi(Host) public static let environment = ViewRendererHostProperties(rawValue: 1 << 1)

    /// Geometry, bounds, scale, or proposed size (`CAHostingLayer.bounds.setter`, `contentsScale.didset`,
    /// `ImageRenderer.scale.didset`, `ImageRendererHost.proposedSize.didset` [O, FASE2 §2.1]) [?].
    @_spi(Host) public static let size = ViewRendererHostProperties(rawValue: 1 << 2)

    /// Time property [?].
    @_spi(Host) public static let time = ViewRendererHostProperties(rawValue: 1 << 3)

    /// All host properties.
    @_spi(Host) public static let all: ViewRendererHostProperties = [.rootView, .environment, .size, .time]
}
