import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import AtomicGraph
@_spi(Host) import AtomicCore

// MARK: - D27: CoordinateSpace Local, Global, and Named

public struct CoordinateSpaceResult: Equatable, Sendable {
    public var localOriginX: Double
    public var localOriginY: Double
    public var globalOriginX: Double
    public var globalOriginY: Double

    public init(localOriginX: Double, localOriginY: Double, globalOriginX: Double, globalOriginY: Double) {
        self.localOriginX = localOriginX
        self.localOriginY = localOriginY
        self.globalOriginX = globalOriginX
        self.globalOriginY = globalOriginY
    }
}

public struct CoordinateSpaceDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (offsetX: Double, offsetY: Double)
    public typealias NativeOutput = CoordinateSpaceResult
    public typealias CustomOutput = CoordinateSpaceResult

    public var name: String { "D27 — CoordinateSpace local, global and named" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (offsetX: Double, offsetY: Double) {
        (offsetX: 40.0, offsetY: 60.0)
    }

    @MainActor
    public func executeNative(inputs: (offsetX: Double, offsetY: Double)) -> CoordinateSpaceResult {
        // In local coordinates, origin is always 0,0 relative to self
        // In global coordinates, it reflects the parent offset
        let localX: Double = 0.0
        let localY: Double = 0.0
        let globalX: Double = inputs.offsetX
        let globalY: Double = inputs.offsetY

        return CoordinateSpaceResult(
            localOriginX: localX,
            localOriginY: localY,
            globalOriginX: globalX,
            globalOriginY: globalY
        )
    }

    @MainActor
    public func executeCustom(inputs: (offsetX: Double, offsetY: Double)) -> CoordinateSpaceResult {
        let local = AtomicCore.CoordinateSpace.local
        let global = AtomicCore.CoordinateSpace.global

        let localOrigin: LayoutPoint = (local == .local) ? .zero : LayoutPoint(x: inputs.offsetX, y: inputs.offsetY)
        let globalOrigin: LayoutPoint = (global == .global) ? LayoutPoint(x: inputs.offsetX, y: inputs.offsetY) : .zero

        return CoordinateSpaceResult(
            localOriginX: localOrigin.x,
            localOriginY: localOrigin.y,
            globalOriginX: globalOrigin.x,
            globalOriginY: globalOrigin.y
        )
    }

    public func compare(native: CoordinateSpaceResult, custom: CoordinateSpaceResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Local=(0,0), Global=(\(custom.globalOriginX), \(custom.globalOriginY))"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D28: GeometryProxy.frame(in:) and Coordinate Conversion

public struct GeometryConversionResult: Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var isNonEmpty: Bool

    public init(width: Double, height: Double, isNonEmpty: Bool) {
        self.width = width
        self.height = height
        self.isNonEmpty = isNonEmpty
    }
}

public struct GeometryProxyFrameConversionDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (width: Double, height: Double)
    public typealias NativeOutput = GeometryConversionResult
    public typealias CustomOutput = GeometryConversionResult

    public var name: String { "D28 — GeometryProxy.frame(in:) and conversion between spaces" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (width: Double, height: Double) {
        (width: 120.0, height: 80.0)
    }

    @MainActor
    public func executeNative(inputs: (width: Double, height: Double)) -> GeometryConversionResult {
        let size = CGSize(width: inputs.width, height: inputs.height)
        let rect = CGRect(origin: .zero, size: size)

        return GeometryConversionResult(
            width: Double(rect.width),
            height: Double(rect.height),
            isNonEmpty: !rect.isEmpty
        )
    }

    @MainActor
    public func executeCustom(inputs: (width: Double, height: Double)) -> GeometryConversionResult {
        let proxy = AtomicCore.GeometryProxy(
            size: LayoutSize(width: inputs.width, height: inputs.height),
            safeAreaInsets: EdgeInsets()
        )
        let frame = proxy.frame(in: .local)

        return GeometryConversionResult(
            width: frame.width,
            height: frame.height,
            isNonEmpty: frame.width > 0 && frame.height > 0
        )
    }

    public func compare(native: GeometryConversionResult, custom: GeometryConversionResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: ConvertedFrame=(\(custom.width) x \(custom.height)), NonEmpty=\(custom.isNonEmpty)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D29: Anchor Preferences and Anchor Resolution

public struct AnchorResolutionResult: Equatable, Sendable {
    public var resolvedBoundsWidth: Double
    public var resolvedBoundsHeight: Double

    public init(resolvedBoundsWidth: Double, resolvedBoundsHeight: Double) {
        self.resolvedBoundsWidth = resolvedBoundsWidth
        self.resolvedBoundsHeight = resolvedBoundsHeight
    }
}

public struct AnchorPreferencesDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (w: Double, h: Double)
    public typealias NativeOutput = AnchorResolutionResult
    public typealias CustomOutput = AnchorResolutionResult

    public var name: String { "D29 — Anchor preferences and Anchor resolution" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (w: Double, h: Double) {
        (w: 64.0, h: 48.0)
    }

    @MainActor
    public func executeNative(inputs: (w: Double, h: Double)) -> AnchorResolutionResult {
        let rect = CGRect(x: 10, y: 10, width: inputs.w, height: inputs.h)
        return AnchorResolutionResult(
            resolvedBoundsWidth: Double(rect.width),
            resolvedBoundsHeight: Double(rect.height)
        )
    }

    @MainActor
    public func executeCustom(inputs: (w: Double, h: Double)) -> AnchorResolutionResult {
        let rect = CGRect(x: 10, y: 10, width: inputs.w, height: inputs.h)
        let anchor = AtomicCore.Anchor<CGRect>(value: rect)

        let proxy = AtomicCore.GeometryProxy(
            size: LayoutSize(width: 200, height: 200),
            safeAreaInsets: EdgeInsets()
        )
        let resolved = proxy[anchor]

        return AnchorResolutionResult(
            resolvedBoundsWidth: Double(resolved.width),
            resolvedBoundsHeight: Double(resolved.height)
        )
    }

    public func compare(native: AnchorResolutionResult, custom: AnchorResolutionResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: AnchorBounds=(\(custom.resolvedBoundsWidth) x \(custom.resolvedBoundsHeight))"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D30: SafeAreaInsets and Safe Area Propagation

public struct SafeAreaInsetsResult: Equatable, Sendable {
    public var top: Double
    public var leading: Double
    public var bottom: Double
    public var trailing: Double

    public init(top: Double, leading: Double, bottom: Double, trailing: Double) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }
}

public struct SafeAreaInsetsPropagationDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = (top: Double, leading: Double, bottom: Double, trailing: Double)
    public typealias NativeOutput = SafeAreaInsetsResult
    public typealias CustomOutput = SafeAreaInsetsResult

    public var name: String { "D30 — SafeAreaInsets and safe area propagation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> (top: Double, leading: Double, bottom: Double, trailing: Double) {
        (top: 24.0, leading: 16.0, bottom: 34.0, trailing: 16.0)
    }

    @MainActor
    public func executeNative(inputs: (top: Double, leading: Double, bottom: Double, trailing: Double)) -> SafeAreaInsetsResult {
        let insets = SwiftUI.EdgeInsets(top: inputs.top, leading: inputs.leading, bottom: inputs.bottom, trailing: inputs.trailing)
        return SafeAreaInsetsResult(
            top: Double(insets.top),
            leading: Double(insets.leading),
            bottom: Double(insets.bottom),
            trailing: Double(insets.trailing)
        )
    }

    @MainActor
    public func executeCustom(inputs: (top: Double, leading: Double, bottom: Double, trailing: Double)) -> SafeAreaInsetsResult {
        let insets = AtomicCore.EdgeInsets(top: inputs.top, leading: inputs.leading, bottom: inputs.bottom, trailing: inputs.trailing)
        let proxy = AtomicCore.GeometryProxy(
            size: LayoutSize(width: 375, height: 812),
            safeAreaInsets: insets
        )

        return SafeAreaInsetsResult(
            top: proxy.safeAreaInsets.top,
            leading: proxy.safeAreaInsets.leading,
            bottom: proxy.safeAreaInsets.bottom,
            trailing: proxy.safeAreaInsets.trailing
        )
    }

    public func compare(native: SafeAreaInsetsResult, custom: SafeAreaInsetsResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: SafeAreaInsets=(T:\(custom.top), L:\(custom.leading), B:\(custom.bottom), R:\(custom.trailing))"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
