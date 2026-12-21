import Testing
import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif
@testable import AtomicCore

@Suite("TransformEffectsTests")
@MainActor
struct TransformEffectsTests {
    @Test
    func testAngleConversions() {
        let a1 = Angle(degrees: 180)
        #expect(abs(a1.radians - Double.pi) < 1e-10)

        let a2 = Angle.radians(Double.pi / 2)
        #expect(abs(a2.degrees - 90.0) < 1e-10)

        #expect(a2 < a1)
    }

    @Test
    func testProjectionTransformInvert() {
        var t = ProjectionTransform(CGAffineTransform(a: 2, b: 0, c: 0, d: 2, tx: 10, ty: 20))
        #expect(!t.isIdentity)
        #expect(t.isAffine)

        let inverted = t.inverted()
        #expect(abs(inverted.m11 - 0.5) < 1e-10)
        #expect(abs(inverted.m31 - (-5.0)) < 1e-10)
    }

    @Test
    func testPlatformAffineOperationsPreserveLocalComposition() {
        let transform = CGAffineTransform(a: 2, b: 1, c: -1, d: 3, tx: 5, ty: 7)
            .translatedBy(x: 4, y: 2)
            .scaledBy(x: 2, y: 3)
            .rotated(by: .pi / 2)
        #expect(abs(transform.a - (-3)) < 1e-10)
        #expect(abs(transform.b - 9) < 1e-10)
        #expect(abs(transform.c - (-4)) < 1e-10)
        #expect(abs(transform.d - (-2)) < 1e-10)
        #expect(transform.tx == 11)
        #expect(transform.ty == 17)
    }

    @Test
    func testRotationEffectEvaluation() {
        let effect = _RotationEffect(angle: Angle(degrees: 90), anchor: .center)
        let transform = effect.effectValue(size: CGSize(width: 100, height: 100))
        #expect(transform.isAffine)

        let view = Text("Rotated").rotationEffect(Angle(degrees: 45))
        #expect(view.modifier.angle == Angle(degrees: 45))
        #expect(view.modifier.anchor == .center)
    }

    @Test
    func testScaleEffectEvaluation() {
        let effect = _ScaleEffect(scale: CGSize(width: 2, height: 3), anchor: .topLeading)
        let transform = effect.effectValue(size: CGSize(width: 50, height: 50))
        #expect(transform.isAffine)

        let view = Text("Scaled").scaleEffect(x: 1.5, y: 2.5)
        #expect(view.modifier.scale == CGSize(width: 1.5, height: 2.5))
    }

    @Test
    func testTransformedShapes() {
        let circle = Circle()
        let offsetCircle = circle.offset(x: 10, y: 20)
        #expect(offsetCircle.offset.width == 10)
        #expect(offsetCircle.offset.height == 20)

        let scaledCircle = circle.scale(2.0)
        #expect(scaledCircle.scale == CGSize(width: 2.0, height: 2.0))

        let transformed = circle.transform(CGAffineTransform.identity)
        #expect(transformed.transform == CGAffineTransform.identity)
    }

    @Test
    func testTransitionsAndModifiers() {
        let offsetTransition = OffsetTransition(CGSize(width: 10, height: 20))
        #expect(offsetTransition.offset == CGSize(width: 10, height: 20))

        let scaleTransition = ScaleTransition(0.5, anchor: .bottomTrailing)
        #expect(scaleTransition.scale == 0.5)
        #expect(scaleTransition.anchor == .bottomTrailing)

        let view3D = Text("3D").rotation3DEffect(.degrees(30), axis: (x: 1, y: 0, z: 0))
        #expect(view3D.modifier.angle == .degrees(30))
        #expect(view3D.modifier.axis.x == 1)

        let hueView = Text("Hue").hueRotation(.degrees(60))
        #expect(hueView.modifier.angle == .degrees(60))
    }
}
