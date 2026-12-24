import AtomicGraph
import Foundation

#if canImport(AppKit)
/// What stands for each character of a password: the bullet that the fields of AppKit have for it in the system font.
private let secureBullet: Character = "\u{F79A}"
#else
private let secureBullet: Character = "•"
#endif

/// The selection of a line of text, in characters. It is empty when both ends are the cursor.
public struct _TextSelection: Equatable, Sendable {
    /// The end that stays while the selection is extended.
    public var anchor: Int
    /// The end that moves, where the cursor is.
    public var head: Int

    public init(anchor: Int, head: Int) {
        self.anchor = anchor
        self.head = head
    }

    public var range: Range<Int> { min(anchor, head)..<max(anchor, head) }
    public var isEmpty: Bool { anchor == head }

    /// The same selection within a text of `count` characters.
    public func clamped(to count: Int) -> _TextSelection {
        _TextSelection(anchor: max(0, min(anchor, count)), head: max(0, min(head, count)))
    }

    /// The selected characters of `text`, or `nil` when there are none.
    public func selected(in text: String) -> String? {
        let range = clamped(to: text.count).range
        return range.isEmpty ? nil : String(Array(text)[range])
    }

    /// Edits `text` and moves the selection as `event` asks.
    public mutating func apply(_ event: TextInputEvent, to text: inout String, multiline: Bool = false) {
        self = clamped(to: text.count)
        let characters = Array(text)
        func replace(_ range: Range<Int>, with inserted: String) {
            let before = String(characters[..<range.lowerBound]) + inserted
            text = before + String(characters[range.upperBound...])
            // A combining character can join the one before it, so count the result.
            let cursor = min(before.count, text.count)
            self = _TextSelection(anchor: cursor, head: cursor)
        }
        switch event {
        case .insert(let typed), .paste(let typed):
            // Control characters are dropped. Several lines keep their breaks, and take a tab as spaces.
            var typed = typed
            if multiline {
                typed = typed.replacingOccurrences(of: "\r\n", with: "\n")
                    .replacingOccurrences(of: "\r", with: "\n")
                    .replacingOccurrences(of: "\t", with: "    ")
            }
            let printable = String(typed.unicodeScalars.filter {
                $0.properties.generalCategory != .control || (multiline && $0 == "\n")
            })
            if !printable.isEmpty { replace(range, with: printable) }
        case .deleteBackward:
            apply(.delete(.left), to: &text)
        case .delete(let movement):
            let other = isEmpty ? Self.offset(movement, from: head, in: characters) : anchor
            replace(min(head, other)..<max(head, other), with: "")
        case .move(let movement, let extending):
            if extending {
                head = Self.offset(movement, from: head, in: characters)
            } else {
                // An arrow leaves a selection at the side it points to.
                let cursor: Int = switch movement {
                case .left where !isEmpty: range.lowerBound
                case .right where !isEmpty: range.upperBound
                default: Self.offset(movement, from: head, in: characters)
                }
                self = _TextSelection(anchor: cursor, head: cursor)
            }
        case .selectAll:
            self = _TextSelection(anchor: 0, head: characters.count)
        case .submit, .focusNext, .focusPrevious, .undo, .redo:
            // Undoing needs what came before, which `_TextHistory` keeps.
            break
        }
    }

    private static func isWord(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    private static func offset(_ movement: TextMovement, from start: Int, in characters: [Character]) -> Int {
        var offset = start
        switch movement {
        case .left: offset -= 1
        case .right: offset += 1
        case .start, .up, .documentStart: offset = 0
        case .end, .down, .documentEnd: offset = characters.count
        case .wordLeft:
            while offset > 0 && !isWord(characters[offset - 1]) { offset -= 1 }
            while offset > 0 && isWord(characters[offset - 1]) { offset -= 1 }
        case .wordRight:
            while offset < characters.count && !isWord(characters[offset]) { offset += 1 }
            while offset < characters.count && isWord(characters[offset]) { offset += 1 }
        }
        return max(0, min(offset, characters.count))
    }

    /// The word, or the run of other characters, at `offset`.
    static func word(at offset: Int, in text: String) -> _TextSelection {
        // A line break is not part of a word or of the spaces around one.
        let characters = Array(text)
        guard !characters.isEmpty else { return _TextSelection(anchor: 0, head: 0) }
        let index = max(0, min(offset, characters.count - 1))
        let word = isWord(characters[index])
        var start = index
        var end = index + 1
        while start > 0 && characters[start - 1] != "\n" && isWord(characters[start - 1]) == word { start -= 1 }
        while end < characters.count && characters[end] != "\n" && isWord(characters[end]) == word { end += 1 }
        return _TextSelection(anchor: start, head: end)
    }
}

/// How far a line has moved to the left to keep its cursor in sight.
public final class _LineScroll: _Replaceable {
    var offset = 0.0

    public init() {}

    public var _isReplaceable: Bool { offset == 0 }
}

/// The characters of a text input, on one line, with their cursor and selection.
public struct _EditableLine: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    var text: String
    var prompt: String
    var isSecure: Bool
    var selection: _TextSelection
    var isFocused: Bool
    var scroll: _LineScroll
    /// How much broader than its text it likes to be.
    var idealMargin: Double
    /// Takes a selection made with the pointer. While dragging, only its moving end counts.
    var onSelect: (_TextSelection, _ isDragging: Bool) -> Void

    public init(text: String, prompt: String = "", isSecure: Bool = false, selection: _TextSelection,
                isFocused: Bool, scroll: _LineScroll, idealMargin: Double = 0,
                onSelect: @escaping (_TextSelection, _ isDragging: Bool) -> Void) {
        self.text = text
        self.prompt = prompt
        self.isSecure = isSecure
        self.selection = selection
        self.isFocused = isFocused
        self.scroll = scroll
        self.idealMargin = idealMargin
        self.onSelect = onSelect
    }

    public var body: Never {
        fatalError("_EditableLine.body cannot be evaluated directly")
    }

    private static let cursorWidth = 1.5

    nonisolated public static func _makeView(view: _GraphValue<_EditableLine>, inputs: _ViewInputs) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let line = source.value
            let values = environment.value
            let palette = _ControlPalette(values.colorScheme)
            let measurer = values.textMeasurer
            let identity = displayIdentity(source.id)
            func styled(_ string: String) -> Text {
                Text(verbatim: string).inheriting(font: values._textFont, color: values.foregroundStyle.color)
            }
            func size(_ string: String) -> LayoutSize {
                styled(string).sizeThatFits(proposal: .unspecified, measurer: measurer)
            }
            let characters = line.isSecure
                ? Array(repeating: secureBullet, count: line.text.count) : Array(line.text)
            let shown = String(characters)
            let selection = line.selection.clamped(to: characters.count)
            func x(_ offset: Int) -> Double {
                offset == 0 ? 0 : size(String(characters[..<offset])).width
            }
            /// The boundary between characters nearest to `position`.
            func offset(at position: Double) -> Int {
                var low = 0
                var high = characters.count
                while low < high {
                    let middle = (low + high) / 2
                    if (x(middle) + x(middle + 1)) / 2 < position { low = middle + 1 } else { high = middle }
                }
                return low
            }
            let idealHeight = measurer.fieldLineHeight(of: values._textFont, isIdeal: true) ?? size("Ag").height
            let height = line.isSecure ? idealHeight : measurer.fieldLineHeight(of: values._textFont, isIdeal: false) ?? idealHeight
            let idealWidth = max(size(shown.isEmpty ? line.prompt : shown).width, cursorWidth) + line.idealMargin
            let node = LayoutEngineBox(
                measure: { proposal in
                    guard let width = proposal.width else { return LayoutSize(width: idealWidth, height: idealHeight) }
                    return LayoutSize(width: max(cursorWidth, width), height: height)
                },
                draw: { frame in
                    let cursor = x(selection.head)
                    let total = x(characters.count) + cursorWidth
                    if line.isFocused {
                        // It goes from where it was.
                        Graph.noteRead()
                        line.scroll.offset = min(line.scroll.offset, cursor)
                        line.scroll.offset = max(line.scroll.offset, cursor + cursorWidth - frame.width)
                        line.scroll.offset = max(0, min(line.scroll.offset, total - frame.width))
                    } else {
                        line.scroll.offset = 0
                    }
                    // A text narrower than the field goes where the alignment says.
                    let aligned: Double = switch values.multilineTextAlignment {
                    case .leading: 0
                    case .center: 0.5
                    case .trailing: 1
                    }
                    let extent = characters.isEmpty ? size(line.prompt).width : total - cursorWidth
                    let shift = line.scroll.offset - max(0, frame.width - max(extent, cursorWidth)) * aligned
                    let left = frame.origin.x - shift
                    let font = styled(shown).fullFont
                    let color = styled(shown).resolvedColor ?? Color(red: 0, green: 0, blue: 0)
                    func item(_ x: Double, _ width: Double, _ content: DisplayListContent) -> DisplayListItem {
                        DisplayListItem(
                            frame: LayoutPoint(x: x, y: frame.origin.y), size: LayoutSize(width: width, height: height),
                            version: DisplayVersion(value: 1), identity: identity, payload: 4, content: content)
                    }
                    func words(_ string: String, in color: Color) -> DisplayListItem {
                        var drawn = item(left, size(string).width, .text(
                            string: string, fontName: font.name, fontSize: font.size,
                            isBold: styled(string).fullFont.isBold, isItalic: styled(string).isItalic,
                            colorRed: color.red, colorGreen: color.green, colorBlue: color.blue,
                            colorAlpha: color.opacity))
                        drawn.textStyle = styled(string).textStyle
                        return drawn
                    }
                    let region = HitRegion(id: UInt64(source.id.rawValue), kind: .caret, caret: { point, clicks in
                        let position = point.x + shift
                        switch clicks {
                        case 0:
                            let head = offset(at: position)
                            line.onSelect(_TextSelection(anchor: head, head: head), true)
                        case 1:
                            let cursor = offset(at: position)
                            line.onSelect(_TextSelection(anchor: cursor, head: cursor), false)
                        case 2 where !line.isSecure:
                            var character = 0
                            while character < characters.count && x(character + 1) <= position { character += 1 }
                            line.onSelect(_TextSelection.word(at: character, in: shown), false)
                        default:
                            line.onSelect(_TextSelection(anchor: 0, head: characters.count), false)
                        }
                    })
                    var items = [hitItem(region, frame: frame, identity: identity),
                                 item(frame.origin.x, frame.width, .beginClip(cornerRadius: 0, isEllipse: false))]
                    if line.isFocused && !selection.isEmpty {
                        let start = x(selection.range.lowerBound)
                        // The tint takes the place of the accent behind the selected text: the color of the
                        // selection washed out over white.
                        let wash = values._tint.map { tint in Color(
                            red: 0.7 + 0.3 * tint.red, green: 0.7 + 0.3 * tint.green,
                            blue: 0.7 + 0.3 * tint.blue, opacity: 1) } ?? palette.selection
                        items.append(item(left + start, x(selection.range.upperBound) - start,
                                          .fillRect(colorRed: wash.red, colorGreen: wash.green, colorBlue: wash.blue, colorAlpha: wash.opacity)))
                    }
                    if characters.isEmpty {
                        // A prompt has its own ink, whatever the color of the text.
                        if !line.prompt.isEmpty {
                            items.append(words(line.prompt, in: Color(white: values.colorScheme == .dark ? 1 : 0, opacity: 0.25)))
                        }
                    } else {
                        items.append(words(shown, in: color))
                    }
                    if line.isFocused && selection.isEmpty {
                        items.append(item(left + cursor, cursorWidth,
                                          .fillRect(colorRed: 0, colorGreen: 0.48, colorBlue: 1, colorAlpha: 1)))
                    }
                    items.append(item(frame.origin.x, frame.width, .endEffect))
                    return items
                })
            node.setBaseline(top: 0, of: styled("Ag"), in: values)
            return node
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_EditableLine>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
