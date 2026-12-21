import Testing
import Foundation
@testable import AtomicCore

@Suite("Layout Primitives and Internal Adaptors Tests")
@MainActor
struct LayoutPrimitivesAndInternalAdaptorsTests {

    @Test("_Placement position and size")
    func placementBasics() {
        let placement = _Placement(position: CGPoint(x: 10, y: 20), size: CGSize(width: 100, height: 50))
        #expect(placement.position == CGPoint(x: 10, y: 20))
        #expect(placement.size == CGSize(width: 100, height: 50))
    }

    @Test("_ProposedSize dimensions")
    func proposedSizeBasics() {
        let size = _ProposedSize(width: 200, height: 300)
        #expect(size.width == 200)
        #expect(size.height == 300)

        let unspecified = _ProposedSize.unspecified
        #expect(unspecified.width == nil)
        #expect(unspecified.height == nil)
    }

    @Test("_Velocity components")
    func velocityBasics() {
        let vel = _Velocity(dx: 15.5, dy: -20.0)
        #expect(vel.dx == 15.5)
        #expect(vel.dy == -20.0)

        let zeroVel = _Velocity.zero
        #expect(zeroVel.dx == 0.0)
        #expect(zeroVel.dy == 0.0)
    }

    @Test("_ScaledValue scaling factor")
    func scaledValueBasics() {
        let scaled = _ScaledValue(value: 12.0, scale: 2.0)
        #expect(scaled.value == 12.0)
        #expect(scaled.scale == 2.0)
        #expect(scaled.scaledValue == 24.0)
    }

    @Test("_UnaryViewAdaptor body")
    func unaryViewAdaptorBasics() {
        let adaptor = _UnaryViewAdaptor(content: Text("Unary"))
        #expect(type(of: adaptor) == _UnaryViewAdaptor<Text>.self)
    }

    @Test("_RendererConfiguration properties")
    func rendererConfigurationBasics() {
        let config = _RendererConfiguration(rasterizationScale: 2.0, colorSpace: .sRGB)
        #expect(config.rasterizationScale == 2.0)
        #expect(config.colorSpace == .sRGB)
    }

    @Test("_IdentifiedViewProxy identifier")
    func identifiedViewProxyBasics() {
        let proxy = _IdentifiedViewProxy(identifier: "item-42")
        #expect(proxy.identifier == AnyHashable("item-42"))
    }
}
