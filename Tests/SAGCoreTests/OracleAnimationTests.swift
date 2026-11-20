import Foundation
import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

/// Compares `AnimatableValueRule` with the SwiftUI oracle output (`parity/SwiftUIProbe/out/oracle-run-1.txt`, 21
/// scenarios). The rule is fed the same times as the SwiftUI samples. Values must match within 5 units, the tolerance
/// used by the oracle runner for restart speeds [O, DISENO-C9 §7]. The test is skipped when the oracle output is not
/// present (it lives outside this repository).
let oracleAnimationPath: String = {
    let here = URL(fileURLWithPath: #filePath)
    return here
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("parity/SwiftUIProbe/out/oracle-run-1.txt")
        .path
}()

var oracleAnimationFileExists: Bool { FileManager.default.fileExists(atPath: oracleAnimationPath) }

@Suite("OracleAnimationTests", .enabled(if: oracleAnimationFileExists))
struct OracleAnimationTests {
    private func simulate(dest: Double, delay: Double?, samples: [(Double, Double)]) -> [String] {
        let graph = Graph()
        let source = graph.makeInput(0.0)
        let time = graph.makeInput(0.0)
        let transaction = graph.makeInput(Transaction(animationDuration: 1.0))
        let rule = graph.makeStatefulRule(AnimatableValueRule(source: source, transaction: transaction, time: time))
        _ = graph.value(of: rule)
        graph.setValue(100.0, for: source)
        _ = graph.value(of: rule)

        var problems: [String] = []
        let offset = delay ?? 0
        if let delay {
            graph.setValue(delay, for: time)
            _ = graph.value(of: rule)
            graph.setValue(dest, for: source)
        }
        for (t, expected) in samples {
            graph.setValue(offset + t, for: time)
            let actual = graph.value(of: rule)
            if abs(actual - expected) > 5 {
                problems.append(String(format: "t=%.3f expected=%.1f actual=%.1f", offset + t, expected, actual))
            }
        }
        return problems
    }

    @Test
    func everyOracleScenarioMatchesSwiftUI() throws {
        let text = try String(contentsOfFile: oracleAnimationPath, encoding: .utf8)
        var failures: [String] = []
        for line in text.split(separator: "\n") {
            let fields = line.split(separator: "|", omittingEmptySubsequences: false)
            let name = String(fields[0])
            let dest = Double(fields[1].dropFirst("dest=".count)) ?? 0
            let delayText = fields[2].dropFirst("delay=".count)
            let delay: Double? = delayText == "none" ? nil : Double(delayText)
            let samples: [(Double, Double)] = fields[fields.count - 1].split(separator: " ").map { pair in
                let parts = pair.split(separator: ",")
                return (Double(parts[0]) ?? 0, Double(parts[1]) ?? 0)
            }
            let problems = simulate(dest: dest, delay: delay, samples: samples)
            if !problems.isEmpty {
                failures.append("\(name) dest=\(Int(dest)) delay=\(delayText): \(problems.count) samples off, first: \(problems[0])")
            }
        }
        #expect(failures.isEmpty, "\(failures.count) oracle scenarios differ: \(failures.joined(separator: " ; "))")
    }
}
