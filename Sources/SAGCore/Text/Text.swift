import SwiftAttributeGraph

/// A view that displays one or more lines of text (`SwiftUI.Text` [O, DISENO-FRONTERA §1.4, FASE8 §1]).
public struct Text: View, Equatable, Sendable {
    public typealias Body = Never

    public indirect enum Storage: Equatable, Sendable {
        case verbatim(String)
        case combined(Text, Text)
    }

    public struct Modifier: Equatable, Sendable {
        public var font: Font?
        public var foregroundColor: Color?
        public var bold: Bool = false
        public var italic: Bool = false

        public init(font: Font? = nil, foregroundColor: Color? = nil, bold: Bool = false, italic: Bool = false) {
            self.font = font
            self.foregroundColor = foregroundColor
            self.bold = bold
            self.italic = italic
        }
    }

    public var storage: Storage
    public var modifiers: [Modifier]

    public init(verbatim content: String) {
        self.storage = .verbatim(content)
        self.modifiers = []
    }

    public init<S: StringProtocol>(_ content: S) {
        self.storage = .verbatim(String(content))
        self.modifiers = []
    }

    public init(_ first: Text, _ second: Text) {
        self.storage = .combined(first, second)
        self.modifiers = []
    }

    public static func + (lhs: Text, rhs: Text) -> Text {
        Text(lhs, rhs)
    }

    public var body: Never {
        fatalError("Text.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Text>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _ViewOutputs()
    }

    /// Measures this text using the provided measurer and proposed size.
    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        measurer: PlatformTextMeasurer = DefaultTextMeasurer()
    ) -> LayoutSize {
        measurer.size(of: self, proposal: proposal)
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Text>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }

    public func font(_ font: Font?) -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.font = font
        copy.modifiers.append(mod)
        return copy
    }

    public func foregroundColor(_ color: Color?) -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.foregroundColor = color
        copy.modifiers.append(mod)
        return copy
    }

    public func bold() -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.bold = true
        copy.modifiers.append(mod)
        return copy
    }

    public func italic() -> Text {
        var copy = self
        var mod = copy.modifiers.popLast() ?? Modifier()
        mod.italic = true
        copy.modifiers.append(mod)
        return copy
    }
}
