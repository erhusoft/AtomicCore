import Testing
@testable import AtomicCore

@Suite @MainActor
 struct TextHistoryTests {
    private final class Input {
        var text = ""
        var selection = _TextSelection(anchor: 0, head: 0)
        let history = _TextHistory()

        init(_ text: String = "") {
            self.text = text
            selection = _TextSelection(anchor: text.count, head: text.count)
        }

        func send(_ events: TextInputEvent...) {
            for event in events { history.apply(event, to: &text, selection: &selection) }
        }

        func type(_ string: String) {
            for character in string { send(.insert(String(character))) }
        }
    }

    @Test func typingIsUndoneAWordAtATime() {
        let input = Input()
        input.type("hello world")
        input.send(.undo)
        #expect(input.text == "hello ")
        #expect(input.selection == _TextSelection(anchor: 6, head: 6))
        input.send(.undo)
        #expect(input.text == "")
        input.send(.redo)
        #expect(input.text == "hello ")
        input.send(.redo)
        #expect(input.text == "hello world")
        #expect(input.selection.head == 11)
        input.send(.redo)
        #expect(input.text == "hello world")
    }

    @Test func movingTheCursorStartsANewStep() {
        let input = Input()
        input.type("ab")
        input.send(.move(.left, extending: false))
        input.type("c")
        input.send(.undo)
        #expect(input.text == "ab")
        #expect(input.selection.head == 1)
    }

    @Test func deletingIsItsOwnStep() {
        let input = Input()
        input.type("abc")
        input.send(.deleteBackward, .deleteBackward)
        #expect(input.text == "a")
        input.send(.undo)
        #expect(input.text == "abc")
        input.send(.undo)
        #expect(input.text == "")
    }

    @Test func pastingAndReplacingASelectionAreOneStepEach() {
        let input = Input("one")
        input.send(.insert(" two"))
        input.send(.selectAll, .insert("x"))
        input.send(.undo)
        #expect(input.text == "one two")
        #expect(input.selection == _TextSelection(anchor: 0, head: 7))
        input.send(.undo)
        #expect(input.text == "one")
    }

    @Test func aNewEditForgetsWhatCouldBeRedone() {
        let input = Input()
        input.type("ab")
        input.send(.undo)
        input.type("c")
        input.send(.redo)
        #expect(input.text == "c")
    }

    @Test func aTextChangedFromOutsideHasNothingToUndo() {
        let input = Input()
        input.type("ab")
        input.text = "other"
        input.send(.undo)
        #expect(input.text == "other")
    }

    @Test func onlyTheLastStepsAreKept() {
        let input = Input()
        for _ in 0..<(_TextHistory.limit + 5) { input.send(.insert("ab")) }
        for _ in 0..<(_TextHistory.limit + 5) { input.send(.undo) }
        #expect(input.text.count == 10)
    }
}
