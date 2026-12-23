// The macros of AtomicCore and AtomicUI.
//
// A program the compiler starts and talks to over its input and output: each message is its length, in 8 bytes, and a
// JSON text. It reads the little of Swift it needs by itself, so that the packages do not build the whole of
// swift-syntax.
import Foundation

#if os(Windows)
import ucrt
_ = _setmode(0, _O_BINARY)
_ = _setmode(1, _O_BINARY)
#endif

typealias JSON = [String: Any]

func readMessage() -> JSON? {
    func read(_ count: Int) -> Data? {
        var data = Data()
        while data.count < count {
            guard let more = try? FileHandle.standardInput.read(upToCount: count - data.count), !more.isEmpty else { return nil }
            data.append(more)
        }
        return data
    }
    guard let header = read(8) else { return nil }
    let count = header.reversed().reduce(0) { $0 << 8 | Int($1) }
    return read(count).flatMap { try? JSONSerialization.jsonObject(with: $0) as? JSON }
}

func send(_ message: JSON) {
    guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
    var count = UInt64(data.count).littleEndian
    FileHandle.standardOutput.write(withUnsafeBytes(of: &count) { Data($0) } + data)
}

struct MacroError: Error { let message: String }

/// A stored property as it is written.
struct Property {
    var name = ""
    var type: String?
    var value: String?

    init(_ source: String) throws {
        let text = Array(source)
        var index = 0, depth = 0, start: Int?, part = 0
        var pieces = ["", "", ""]

        /// Passes a comment, or a text between quotes, which is kept.
        func skip() -> Bool {
            func has(_ prefix: String) -> Bool { text[index...].starts(with: prefix) }
            if has("//") {
                while index < text.count, !text[index].isNewline { index += 1 }
            } else if has("/*") {
                var nested = 0
                repeat {
                    if has("/*") { nested += 1; index += 2 } else if has("*/") { nested -= 1; index += 2 } else { index += 1 }
                } while nested > 0 && index < text.count
            } else if text[index] == "\"" || text[index] == "#" && text[index...].drop(while: { $0 == "#" }).first == "\"" {
                let first = index
                while text[index] == "#" { index += 1 }
                let hashes = String(text[first..<index])
                let quotes = has("\"\"\"") ? "\"\"\"" : "\""
                index += quotes.count
                while index < text.count, !has(quotes + hashes) {
                    if hashes.isEmpty, text[index] == "\\" { index += 1 }
                    index += 1
                }
                index = min(index + quotes.count + hashes.count, text.count)
                if start != nil { pieces[part] += String(text[first..<index]) }
            } else {
                return false
            }
            return true
        }

        while index < text.count {
            if skip() { continue }
            let character = text[index]
            if "([{".contains(character) { depth += 1 } else if ")]}".contains(character) { depth -= 1 }
            if start == nil {
                // The word `var`, outside the parentheses of an attribute.
                let isWord = character.isLetter || character == "_"
                if isWord {
                    let first = index
                    while index < text.count, text[index].isLetter || text[index].isNumber || text[index] == "_" { index += 1 }
                    if depth == 0, text[first..<index].elementsEqual("var") { start = index }
                } else {
                    index += 1
                }
                continue
            }
            if depth == 0, character == ":", part == 0 { part = 1 } else if depth == 0, character == "=", part < 2 { part = 2 } else {
                pieces[part].append(character)
            }
            index += 1
        }
        func piece(_ index: Int) -> String? {
            let text = pieces[index].trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        guard start != nil, let name = piece(0) else { throw MacroError(message: "'@Entry' can only be on a 'var'") }
        self.name = name
        type = piece(1)
        value = piece(2)
    }

    /// The type without its `?`, when it has one.
    var wrappedType: String? {
        guard let type else { return nil }
        if type.hasSuffix("?") { return String(type.dropLast()) }
        guard type.hasPrefix("Optional<"), type.hasSuffix(">") else { return nil }
        return String(type.dropFirst(9).dropLast())
    }
}

func source(_ syntax: Any?) -> String? { (syntax as? JSON)?["source"] as? String }

/// The key of an entry: a value for the environment, a transaction, a container or what has the focus.
func entryKey(_ property: Property, in contexts: [String]) throws -> String {
    let kinds = [("EnvironmentValues", "AtomicCore.EnvironmentKey"), ("Transaction", "AtomicCore.TransactionKey"),
                 ("ContainerValues", "AtomicCore.ContainerValueKey"), ("FocusedValues", "AtomicUI.FocusedValueKey")]
    let extended = contexts.lazy.compactMap { context -> String? in
        guard let range = context.range(of: #"\bextension\s+[\w.]+"#, options: .regularExpression) else { return nil }
        return context[range].split(whereSeparator: { $0.isWhitespace || $0 == "." }).last.map(String.init)
    }.first
    guard let kind = kinds.first(where: { $0.0 == extended }) else {
        throw MacroError(message: "'@Entry' macro can only attach to var declarations inside extensions of "
                         + "EnvironmentValues, Transaction, ContainerValues, or FocusedValues")
    }
    let name = property.name.trimmingCharacters(in: ["`"])
    if kind.0 == "FocusedValues" {
        guard let type = property.wrappedType, property.value == nil || property.value == "nil" else {
            throw MacroError(message: "'@Entry' properties of FocusedValues must be optional and have no other default than nil")
        }
        return "private struct __Key_\(name): \(kind.1) {\n    typealias Value = \(type)\n}"
    }
    guard let value = property.value ?? property.wrappedType.map({ _ in "nil" }) else {
        throw MacroError(message: "'@Entry' requires a default value for a type that is not optional")
    }
    let type = property.type.map { ": \($0)" } ?? ""
    return """
    private struct __Key_\(name): \(kind.1) {
        @AtomicCore.__EntryDefaultValue
        static var defaultValue\(type) = \(value)
    }
    """
}

func expand(_ request: JSON) throws -> String {
    let macro = (request["macro"] as? JSON)?["typeName"] as? String
    let role = request["macroRole"] as? String
    switch macro {
    case "EntryMacro":
        let property = try Property(source(request["declSyntax"]) ?? "")
        if role == "accessor" {
            let key = "__Key_\(property.name.trimmingCharacters(in: ["`"])).self"
            return "{\n    get {\n        self[\(key)]\n    }\n    set {\n        self[\(key)] = newValue\n    }\n}"
        }
        return try entryKey(property, in: (request["lexicalContext"] as? [Any] ?? []).compactMap(source))
    case "EntryDefaultValueMacro":
        return "{\n    get {\n        \(try Property(source(request["declSyntax"]) ?? "").value ?? "nil")\n    }\n}"
    case "NothingMacro":
        return ""
    default:
        throw MacroError(message: "unknown macro '\(macro ?? "")'")
    }
}

while let message = readMessage() {
    if message["getCapability"] != nil {
        send(["getCapabilityResult": ["capability": ["protocolVersion": 7]]])
        continue
    }
    guard let request = (message["expandAttachedMacro"] ?? message["expandFreestandingMacro"]) as? JSON else {
        send(["getCapabilityResult": ["capability": ["protocolVersion": 7]]])
        continue
    }
    do {
        send(["expandMacroResult": ["expandedSource": try expand(request), "diagnostics": []] as JSON])
    } catch {
        let location = ((request["attributeSyntax"] ?? request["syntax"]) as? JSON)?["location"] as? JSON
        let diagnostic: JSON = [
            "message": (error as? MacroError)?.message ?? "\(error)", "severity": "error",
            "position": ["fileName": location?["fileName"] ?? "", "offset": location?["offset"] ?? 0] as JSON,
            "highlights": [], "notes": [], "fixIts": []
        ]
        send(["expandMacroResult": ["expandedSource": "", "diagnostics": [diagnostic]] as JSON])
    }
}
