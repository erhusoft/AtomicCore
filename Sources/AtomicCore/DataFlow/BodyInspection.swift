import AtomicGraph
import Foundation
#if canImport(os)
import os
#endif

/// The body that is being computed, for `_printChanges()`.
struct BodyInspection {
    nonisolated(unsafe) static var current: BodyInspection?

    /// The attribute of the view or the modifier whose body it is.
    let source: Any
    let properties: DynamicPropertyCache.Instance?
    let observation: BodyObservation

    /// Says why the body of a value of type `Source` is computed: `@self` when the value is another one, `@identity` when
    /// it is a new place in the tree, the dynamic properties that changed, and `@dependencies` when an `@Observable` object
    /// that was read did.
    static func changes<Source>(of type: Source.Type) -> String {
        let name = shortName(of: type)
        guard let current, let source = current.source as? Attribute<Source>,
              let (value, isAnother) = Graph.changedValue(of: source) else { return "\(name): @self changed." }
        let before = current.observation.marks
        var parts = isAnother || before == nil ? ["@self"] : []
        if let properties = current.properties, !properties.isEmpty {
            if before == nil { parts.append("@identity") }
            let now = properties.marks(of: value)
            var old = before?[...]
            for (name, marks) in now {
                let known = old.map { Array($0.prefix(marks.count)) }
                old = old?.dropFirst(marks.count)
                if known.map({ !isSame($0, marks) }) ?? true { parts.append(name) }
            }
            current.observation.marks = now.flatMap(\.marks)
        } else {
            current.observation.marks = []
        }
        if parts.isEmpty, current.observation.hasChanged { parts.append("@dependencies") }
        return parts.isEmpty ? "\(name): unchanged." : "\(name): \(parts.joined(separator: ", ")) changed."
    }

    private static func isSame(_ one: [Any?], _ other: [Any?]) -> Bool {
        func isSame<T>(_ one: T, _ other: Any) -> Bool { (other as? T).map { compareValues(one, $0) } ?? false }
        return one.count == other.count && zip(one, other).allSatisfy { one, other in
            guard let one, let other else { return one == nil && other == nil }
            return isSame(one, other)
        }
    }

    /// The name of a type without those of the modules.
    private static func shortName(of type: Any.Type) -> String {
        var name = _typeName(type, qualified: true)
        for (pattern, short) in [(#"\(unknown context at \$[0-9a-f]+\)\."#, ""), (#"\b[A-Za-z_]\w*\.((?:[A-Za-z_]\w*\.)*[A-Za-z_]\w*)"#, "$1")] {
            name = name.replacingOccurrences(of: pattern, with: short, options: .regularExpression)
        }
        return name
    }

    static func log(_ text: String) {
        #if canImport(os)
        if #available(macOS 11, *) {
            Logger(subsystem: "com.apple.SwiftUI", category: "Changed Body Properties").info("\(text, privacy: .public)")
            return
        }
        #endif
        print(text)
    }
}

nonisolated extension View {
    /// Prints what made the body that is being computed change. Call it inside `body` while debugging.
    @MainActor public static func _printChanges() { print(BodyInspection.changes(of: Self.self)) }

    /// Writes in the log what made the body that is being computed change. Call it inside `body` while debugging.
    @MainActor public static func _logChanges() { BodyInspection.log(BodyInspection.changes(of: Self.self)) }
}

nonisolated extension ViewModifier {
    /// Prints what made the body that is being computed change. Call it inside `body` while debugging.
    @MainActor public static func _printChanges() { print(BodyInspection.changes(of: Self.self)) }

    /// Writes in the log what made the body that is being computed change. Call it inside `body` while debugging.
    @MainActor public static func _logChanges() { BodyInspection.log(BodyInspection.changes(of: Self.self)) }
}
