import AtomicGraph
import Foundation

struct StaticTextSelection: Equatable {
    var selection = _TextSelection(anchor: 0, head: 0)
    var focused = false
    /// How many times what the text shows has gone out of date.
    var ticks = 0
}

/// What is chosen in a text that is in a row of a lazy stack.
final class TextSelectionMemory: Remembering {
    private let selection: WeakAttribute<StaticTextSelection>

    init(selection: WeakAttribute<StaticTextSelection>) {
        self.selection = selection
    }

    var remembersSomething: Bool {
        guard let state = selection.attribute?.value else { return false }
        return state.focused || !state.selection.isEmpty
    }
}

/// Draws the texts that change by themselves again when it is time.
enum TextClock {
    nonisolated(unsafe) private static var waiting: [WeakAttribute<StaticTextSelection>: Date] = [:]

    static func wait(until date: Date, for state: WeakAttribute<StaticTextSelection>) {
        guard state.attribute != nil else { return }
        // One wait at a time for a text: the earliest.
        if let other = waiting[state], other <= date, other > Date() { return }
        waiting[state] = date
        let held = Waiting(state: state)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(1.0 / 120, date.timeIntervalSinceNow)) {
            guard waiting[held.state] == date else { return }
            waiting[held.state] = nil
            held.state.attribute?.value.ticks += 1
        }
    }

    private struct Waiting: @unchecked Sendable { let state: WeakAttribute<StaticTextSelection> }
}

struct SelectableTextDrawing {
    let text: Text
    let measurer: any PlatformTextMeasurer
    let selectionColor: Color
    let state: StaticTextSelection
    let location: WeakAttribute<StaticTextSelection>
    let identity: UInt64

    func items(in frame: LayoutRect) -> [DisplayListItem] {
        let string = text.displayString
        let characters = Array(string)
        guard !characters.isEmpty, frame.width > 0, frame.height > 0 else { return [] }
        let style = text.textStyle
        func measure(_ range: ArraySlice<Character>) -> Double {
            guard !range.isEmpty else { return 0 }
            var sample = text
            sample.storage = .verbatim(String(range))
            return sample.sizeThatFits(proposal: .unspecified, measurer: measurer).width
        }
        var sample = text
        sample.storage = .verbatim("Ag")
        let lineHeight = sample.sizeThatFits(proposal: .unspecified, measurer: measurer).height
        let stride = max(1, lineHeight + style.lineSpacing)
        let lines = Array(_wrappedLines(characters, width: frame.width, measure: measure)
            .prefix(max(1, min(style.lineLimit ?? Int.max, Int(min(1e9, (frame.height + style.lineSpacing + 1) / stride))))))
        func start(of line: _TextLine) -> Double {
            let width = measure(characters[line.range])
            switch style.alignment {
            case .leading: return 0
            case .center: return (frame.width - width) / 2
            case .trailing: return frame.width - width
            }
        }
        func x(_ index: Int, in line: _TextLine) -> Double {
            start(of: line) + measure(characters[line.range.lowerBound..<index])
        }
        func update(_ change: (inout StaticTextSelection) -> Void) {
            guard let attribute = location.attribute else { return }
            var next = attribute.value
            change(&next)
            if next != attribute.value { attribute.value = next }
        }
        let focus = HitRegion(id: identity, kind: .textInput, focus: { focused in
            update {
                $0.focused = focused
                if !focused { $0.selection = _TextSelection(anchor: 0, head: 0) }
            }
        }, input: { event in
            switch event {
            case .selectAll, .move:
                update {
                    var immutableText = string
                    $0.selection.apply(event, to: &immutableText)
                }
            default: break
            }
        }, selection: {
            location.attribute?.value.selection.selected(in: string)
        }, isReadOnly: true)
        let caretID = identity ^ (1 << 63)
        let caret = HitRegion(id: caretID, kind: .caret, caret: { point, clicks in
            let row = Int(max(0, min(Double(lines.count - 1), (point.y / stride).rounded(.down))))
            let line = lines[row]
            let position = point.x
            var offset = line.range.lowerBound
            for index in line.range {
                if (x(index, in: line) + x(index + 1, in: line)) / 2 > position { break }
                offset = index + 1
            }
            update {
                switch clicks {
                case 0: $0.selection.head = offset
                case 1: $0.selection = _TextSelection(anchor: offset, head: offset)
                case 2: $0.selection = _TextSelection.word(at: min(offset, max(0, line.range.upperBound - 1)), in: string)
                default: $0.selection = _TextSelection(anchor: 0, head: characters.count)
                }
            }
        })
        let regionItems = [
            hitItem(focus, frame: frame, identity: displayIdentity(identity)),
            hitItem(caret, frame: frame, identity: displayIdentity(caretID)),
        ]
        guard state.focused else { return regionItems }
        let range = state.selection.clamped(to: characters.count).range
        let highlight = DisplayListContent.fillRect(colorRed: selectionColor.red, colorGreen: selectionColor.green,
                                                   colorBlue: selectionColor.blue, colorAlpha: selectionColor.opacity)
        return regionItems + lines.enumerated().compactMap { row, line -> DisplayListItem? in
            let first = max(range.lowerBound, line.range.lowerBound)
            let last = min(range.upperBound, line.range.upperBound)
            guard first < last else { return nil }
            let left = x(first, in: line)
            let right = min(x(last, in: line), frame.width)
            guard right > left else { return nil }
            return DisplayListItem(
                frame: LayoutPoint(x: frame.origin.x + left, y: frame.origin.y + Double(row) * stride),
                size: LayoutSize(width: right - left, height: lineHeight), version: .init(value: 1),
                identity: displayIdentity(identity), payload: 4, content: highlight)
        }
    }
}
