/// What can be undone and redone in one text input.
///
/// Characters typed one after another are undone a word at a time, and characters deleted one after another all
/// at once. Moving the cursor ends a step.
public final class _TextHistory: _Replaceable {
    private enum Kind {
        case typing
        case deleting
        case other
    }

    private struct State {
        var text: String
        var selection: _TextSelection
    }

    private struct Step {
        var kind: Kind
        var before: State
        var after: State
        var endsWord = false
    }

    /// How many steps are kept. Each one holds the whole text.
    static let limit = 200

    private var undone: [Step] = []
    private var done: [Step] = []
    /// How the input was left, to notice what changed since.
    private var last: State?
    /// Whether the last step can still grow.
    private var isStepOpen = false

    public init() {}

    public var _isReplaceable: Bool { done.isEmpty && undone.isEmpty }

    /// Keeps the next edit separate after a cursor action or a focus change.
    public func endCoalescing() {
        isStepOpen = false
    }

    /// Edits `text` as `_TextSelection.apply` does, and takes `.undo` and `.redo`.
    public func apply(_ event: TextInputEvent, to text: inout String, selection: inout _TextSelection,
                      multiline: Bool = false) {
        if let last, last.text != text {
            // Something else changed the text, so the steps no longer apply to it.
            done = []
            undone = []
            self.last = nil
            isStepOpen = false
        }
        selection = selection.clamped(to: text.count)
        let before = State(text: text, selection: selection)
        switch event {
        case .undo:
            guard let step = done.popLast() else { return }
            undone.append(step)
            (text, selection) = (step.before.text, step.before.selection)
            (last, isStepOpen) = (step.before, false)
        case .redo:
            guard let step = undone.popLast() else { return }
            done.append(step)
            (text, selection) = (step.after.text, step.after.selection)
            (last, isStepOpen) = (step.after, false)
        default:
            selection.apply(event, to: &text, multiline: multiline)
            guard text != before.text else {
                isStepOpen = false
                return
            }
            record(event, from: before, to: State(text: text, selection: selection))
        }
    }

    private func record(_ event: TextInputEvent, from before: State, to after: State) {
        let kind: Kind
        var isSpace = false
        switch event {
        case .insert(let typed) where typed.count == 1:
            kind = .typing
            isSpace = typed.first?.isWhitespace == true
        case .deleteBackward where before.selection.isEmpty, .delete(.right) where before.selection.isEmpty:
            kind = .deleting
        default:
            kind = .other
        }
        undone = []
        // A step goes on while nothing else happened in between.
        let continues = kind != .other && isStepOpen && before.selection.isEmpty
            && last?.selection == before.selection && done.last?.kind == kind
            && !(done.last?.endsWord == true && !isSpace)
        if continues {
            done[done.count - 1].after = after
            done[done.count - 1].endsWord = isSpace
        } else {
            done.append(Step(kind: kind, before: before, after: after, endsWord: isSpace))
            if done.count > Self.limit { done.removeFirst() }
        }
        (last, isStepOpen) = (after, true)
    }
}
