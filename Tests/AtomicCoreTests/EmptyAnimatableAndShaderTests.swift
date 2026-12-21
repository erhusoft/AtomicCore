import Foundation
import Testing
@testable import AtomicCore

@Suite("EmptyAnimatableAndShaderTests")
@MainActor
struct EmptyAnimatableAndShaderTests {
    @Test func emptyAnimatableDataObeysVectorArithmeticIdentity() {
        var value = EmptyAnimatableData.zero
        #expect(value.magnitudeSquared == 0)
        value.scale(by: 42.0)
        #expect(value == .zero)
        #expect(EmptyAnimatableData.zero + EmptyAnimatableData.zero == .zero)
        #expect(EmptyAnimatableData.zero - EmptyAnimatableData.zero == .zero)
    }

    @Test func shaderLibraryBuildsFunctionsAndTypedArguments() {
        let library = ShaderLibrary.default
        let fn = library.ripple
        #expect(fn.name == "ripple")
        #expect(fn.library == .default)

        let shader = fn(.float(2.5), .float2(10, 20), .boundingRect, .color(.blue))
        #expect(shader.function == fn)
        #expect(shader.arguments.count == 4)
        #expect(shader == fn(.float(2.5), .float2(10, 20), .boundingRect, .color(.blue)))

        let dataLib = ShaderLibrary(data: Data([1, 2, 3]))
        #expect(dataLib != library)
        let urlLib = ShaderLibrary(url: URL(fileURLWithPath: "/tmp/test.metallib"))
        #expect(urlLib != dataLib)
    }
}
