import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
@testable import AtomicCore

@Suite("Benchmark and Detachable Tests")
@MainActor
struct BenchmarkAndDetachableTests {
    // MARK: - _Test and _Benchmark Tests
    final class MockBenchmarkHost: _BenchmarkHost {
        var renderedInterval: Double?
        var scrollCompleted: Bool = false
        var scrollArguments: (startOffset: AtomicCore.CGFloat, iterations: Int, delta: AtomicCore.CGFloat, length: AtomicCore.CGFloat)?

        func _renderForTest(interval: Double) {
            renderedInterval = interval
        }

        func _renderAsyncForTest(interval: Double) -> Bool {
            true
        }

        func _performScrollTest(startOffset: AtomicCore.CGFloat, iterations: Int, delta: AtomicCore.CGFloat, length: AtomicCore.CGFloat, completion: (() -> Void)?) {
            scrollArguments = (startOffset, iterations, delta, length)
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

        let benchmarkHost: any _BenchmarkHost = host
        benchmarkHost._performScrollTest(startOffset: 2.25, iterations: 10, delta: -5.5, length: 100.75) {
            #expect(host.scrollCompleted)
        }
        #expect(host.scrollArguments?.startOffset == 2.25)
        #expect(host.scrollArguments?.iterations == 10)
        #expect(host.scrollArguments?.delta == -5.5)
        #expect(host.scrollArguments?.length == 100.75)
    }

    @Test
    func defaultScrollBenchmarkCallsCompletionOnce() {
        final class DefaultHost: _BenchmarkHost {}
        let host: any _BenchmarkHost = DefaultHost()
        var completions = 0
        host._performScrollTest(startOffset: 0, iterations: 0, delta: 0, length: 0) {
            completions += 1
        }
        #expect(completions == 1)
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
