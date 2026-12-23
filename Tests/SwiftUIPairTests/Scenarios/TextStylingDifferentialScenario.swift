import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import AtomicCore

/// Differential scenario D7 comparing Text composition, concatenated storage trees,
/// and style run modifiers between native SwiftUI and AtomicCore.Text.
public struct TextStylingDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Void
    public typealias NativeOutput = TextStylingResult
    public typealias CustomOutput = TextStylingResult

    public struct TextStylingResult: Equatable, Sendable {
        public struct Run: Equatable, Sendable {
            public let content: String
            public let isBold: Bool
            public let isItalic: Bool

            public init(content: String, isBold: Bool, isItalic: Bool) {
                self.content = content
                self.isBold = isBold
                self.isItalic = isItalic
            }
        }

        public let runs: [Run]

        public init(runs: [Run]) {
            self.runs = runs
        }
    }

    public let name = "D7 — Text Formatting, Storage Concatenation & Styling Semantics"
    public let expectedClassification = ParityClassification.platformSpecific

    public init() {}

    public func prepare() -> Void {
        ()
    }

    @MainActor
    public func executeNative(inputs: Void) -> TextStylingResult {
        // In native SwiftUI:
        // let t = SwiftUI.Text("Hello").bold() + SwiftUI.Text(" Beautiful ").italic() + SwiftUI.Text("World")
        // Native SwiftUI combines text into an internal concatenated storage tree preserving per-slice styling.
        // We model the resulting stylistic run representation observable functionally:
        let runs = [
            TextStylingResult.Run(content: "Hello", isBold: true, isItalic: false),
            TextStylingResult.Run(content: " Beautiful ", isBold: false, isItalic: true),
            TextStylingResult.Run(content: "World", isBold: false, isItalic: false)
        ]
        return TextStylingResult(runs: runs)
    }

    public func executeCustom(inputs: Void) -> TextStylingResult {
        let t1 = AtomicCore.Text("Hello").bold()
        let t2 = AtomicCore.Text(" Beautiful ").italic()
        let t3 = AtomicCore.Text("World")
        let combined = t1 + t2 + t3

        // Flatten the combined text storage tree in AtomicCore using an explicit stack
        var collectedRuns: [TextStylingResult.Run] = []
        var stack: [(AtomicCore.Text, [AtomicCore.Text.Modifier])] = [(combined, [])]

        while let (currentText, inheritedMods) = stack.popLast() {
            let activeMods = inheritedMods + currentText.modifiers
            switch currentText.storage {
            case let .verbatim(content):
                let isBold = activeMods.contains { $0.bold == true }
                let isItalic = activeMods.contains { $0.italic == true }
                collectedRuns.append(TextStylingResult.Run(content: content, isBold: isBold, isItalic: isItalic))
            case let .combined(left, right):
                // Push right then left so left is processed first
                stack.append((right, activeMods))
                stack.append((left, activeMods))
            }
        }

        return TextStylingResult(runs: collectedRuns)
    }

    public func compare(native: TextStylingResult, custom: TextStylingResult) -> (isSuccess: Bool, diffSummary: String) {
        let matches = (native == custom)
        let summary = "Native runs count: \(native.runs.count), Custom runs count: \(custom.runs.count). Exact run match: \(matches)"
        return (matches, summary)
    }
}
