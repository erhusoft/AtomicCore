import Testing
@_spi(Host) @testable import AtomicCore

@Suite @MainActor
 struct TextLineBreakingTests {
    /// The lines of `text` at ten units a character.
    private func lines(_ text: String, width: Double) -> [String] {
        let characters = Array(text)
        return _wrappedLines(characters, width: width) { Double($0.count) * 10 }.map { String(characters[$0.range]) }
    }

    @Test func linesBreakBetweenWords() {
        #expect(lines("one two three", width: 80) == ["one two ", "three"])
        #expect(lines("one two", width: 70) == ["one two"])
        #expect(lines("abcdefgh", width: 30) == ["abc", "def", "gh"])
        #expect(lines("", width: 30) == [""])
    }

    @Test func eachLineBreakStartsALine() {
        #expect(lines("a\n\nb\n", width: 100) == ["a", "", "b", ""])
    }

    @Test func aMultilineTextKeepsItsLineBreaks() {
        var text = "ab"
        var selection = _TextSelection(anchor: 1, head: 1)
        selection.apply(.insert("x\r\ny\tz"), to: &text, multiline: true)
        #expect(text == "ax\ny    zb")
        var line = "ab"
        selection = _TextSelection(anchor: 1, head: 1)
        selection.apply(.insert("x\ny"), to: &line)
        #expect(line == "axyb")
    }
}
