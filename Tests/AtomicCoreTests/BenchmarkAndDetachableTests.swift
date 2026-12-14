import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
@testable import AtomicCore

@Suite("Benchmark and Detachable Tests")
struct BenchmarkAndDetachableTests {
    // MARK: - _Test and _Benchmark Tests
    final class MockBenchmarkHost: _BenchmarkHost {
        var renderedInterval: Double?
        var scrollCompleted: Bool = false

        func _renderForTest(interval: Double) {
            renderedInterval = interval
        }

        func _renderAsyncForTest(interval: Double) -> Bool {
            true
        }

        func _performScrollTest(startOffset: CGFloat, iterations: Int, delta: CGFloat, length: CGFloat, completion: (() -> Void)?) {
            scrollCompleted = true
            completion?()
        }
    }

    struct SampleBenchmark: _Benchmark {
        var didSetup: Bool = false

        mutating func setUpTest() {
            didSetup = true
        }
    }

    @Test("_Test and _Benchmark lifecycle and measure")
    func testBenchmarkAndTest() throws {
        var bench = SampleBenchmark()
        bench.setUpTest()
        #expect(bench.didSetup)

        try bench.tearDownTestWithError()

        let host = MockBenchmarkHost()
        let measurements = bench.measure(host: host)
        #expect(!measurements.isEmpty)
        #expect(host.renderedInterval == 0.016)

        host._performScrollTest(startOffset: 0, iterations: 10, delta: 5, length: 100) {
            #expect(host.scrollCompleted)
        }
    }

    // MARK: - _Detachable Properties Tests
    struct DetachableSample: _Detachable {}

    @Test("_DetachableProperties OptionSet and defaults")
    func testDetachable() {
        let props: _DetachableProperties = [.position, .dimensions, .layout]
        #expect(props.contains(.position))
        #expect(props.contains(.dimensions))
        #expect(!props.contains(.environment))
        #expect(_DetachableProperties.all.contains(.transaction))

        #expect(!DetachableSample.matches(key: SamplePreferenceKey.self))
        #expect(DetachableSample.detachedProperties == _DetachableProperties.all)
    }

    private struct SamplePreferenceKey: PreferenceKey {
        static let defaultValue: Int = 0
        static func reduce(value: inout Int, nextValue: () -> Int) {}
    }

    // MARK: - _FormatSpecifiable Tests
    @Test("_FormatSpecifiable conformance")
    func testFormatSpecifiable() {
        let val = _FormatSpecValue(arg: Int64(42), specifier: "%lld")
        #expect(val._specifier == "%lld")
        #expect(val._arg == Int64(42))
    }

    // MARK: - _RemoveGlobalActorIsolation Test
    struct ActorAgnosticNode: _RemoveGlobalActorIsolation {}

    @Test("_RemoveGlobalActorIsolation marker")
    func testRemoveGlobalActorIsolation() {
        let node = ActorAgnosticNode()
        #expect(node != nil)
    }
}
