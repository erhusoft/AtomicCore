import Testing
@_spi(Host) @testable import AtomicCore

@Suite @MainActor
 struct TextEditingTests {
    /// Applies `events` to `start`, where `|` is the cursor and `[` `]` the ends of a selection made left to right.
    private func edit(_ start: String, _ events: TextInputEvent...) -> String {
        var text = ""
        var anchor: Int?
        var head = 0
        for character in start {
            switch character {
            case "|": head = text.count
            case "[": anchor = text.count
            case "]": head = text.count
            default: text.append(character)
            }
        }
        var selection = _TextSelection(anchor: anchor ?? head, head: head)
        for event in events {
            selection.apply(event, to: &text)
        }
        var shown = Array(text).map(String.init)
        if selection.isEmpty {
            shown.insert("|", at: selection.head)
        } else {
            shown.insert("]", at: selection.range.upperBound)
            shown.insert("[", at: selection.range.lowerBound)
        }
        return shown.joined()
    }

    @Test func typingAndDeletingHappenAtTheCursor() {
        #expect(edit("ab|cd", .insert("xy")) == "abxy|cd")
        #expect(edit("ab|cd", .deleteBackward) == "a|cd")
        #expect(edit("ab|cd", .delete(.right)) == "ab|d")
        #expect(edit("|ab", .deleteBackward) == "|ab")
        #expect(edit("ab|", .delete(.right)) == "ab|")
        #expect(edit("a|b", .insert("\n\u{7}")) == "a|b")
    }

    @Test func aSelectionIsReplacedOrDeleted() {
        #expect(edit("a[bc]d", .insert("x")) == "ax|d")
        #expect(edit("a[bc]d", .deleteBackward) == "a|d")
        #expect(edit("a[bc]d", .delete(.wordLeft)) == "a|d")
    }

    @Test func theCursorMovesAndExtends() {
        #expect(edit("ab|c", .move(.left, extending: false)) == "a|bc")
        #expect(edit("|abc", .move(.left, extending: false)) == "|abc")
        #expect(edit("a[bc]d", .move(.left, extending: false)) == "a|bcd")
        #expect(edit("a[bc]d", .move(.right, extending: false)) == "abc|d")
        #expect(edit("ab|cd", .move(.right, extending: true), .move(.right, extending: true)) == "ab[cd]")
        #expect(edit("ab|cd", .move(.right, extending: true), .move(.left, extending: true)) == "ab|cd")
        #expect(edit("ab|cd", .move(.start, extending: true)) == "[ab]cd")
        #expect(edit("ab|cd", .move(.end, extending: false)) == "abcd|")
        #expect(edit("a|b", .selectAll) == "[ab]")
    }

    @Test func wordsAreSkippedWhole() {
        #expect(edit("one two|", .move(.wordLeft, extending: false)) == "one |two")
        #expect(edit("one, |two", .move(.wordLeft, extending: false)) == "|one, two")
        #expect(edit("|one two", .move(.wordRight, extending: false)) == "one| two")
        #expect(edit("one two|", .delete(.wordLeft)) == "one |")
    }

    @Test func offsetsBeyondTheTextAreBroughtBack() {
        var text = "ab"
        var selection = _TextSelection(anchor: 9, head: 9)
        selection.apply(.insert("c"), to: &text)
        #expect(text == "abc" && selection == _TextSelection(anchor: 3, head: 3))
    }
}
