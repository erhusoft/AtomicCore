import AtomicGraph
import Foundation

/// A line of a text as it is shown: the characters in it, and whether it goes on in the next one.
public struct _TextLine: Equatable, Sendable {
    public var range: Range<Int>
    /// Broken to fit, not by a line break.
    public var isWrapped: Bool
}

/// Breaks a text into lines no wider than `width`: at its line breaks, between words, or inside a word that does not
/// fit on a line of its own. Spaces stay at the end of the line they follow.
public func _wrappedLines(_ characters: [Character], width: Double,
                          measure: (ArraySlice<Character>) -> Double) -> [_TextLine] {
    var lines: [_TextLine] = []
    var start = 0
    var index = 0
    while index < characters.count {
        if characters[index] == "\n" {
            lines.append(_TextLine(range: start..<index, isWrapped: false))
            index += 1
            start = index
            continue
        }
        // The next word and the spaces after it.
        var wordEnd = index
        while wordEnd < characters.count && characters[wordEnd] != " " && characters[wordEnd] != "\n" { wordEnd += 1 }
        var next = wordEnd
        while next < characters.count && characters[next] == " " { next += 1 }
        if wordEnd == index || measure(characters[start..<wordEnd]) <= width {
            index = next
        } else if index > start {
            lines.append(_TextLine(range: start..<index, isWrapped: true))
            start = index
        } else {
            var end = index + 1
            while end < wordEnd && measure(characters[start..<(end + 1)]) <= width { end += 1 }
            if end == wordEnd {
                index = next
            } else {
                lines.append(_TextLine(range: start..<end, isWrapped: true))
                start = end
                index = end
            }
        }
    }
    lines.append(_TextLine(range: start..<characters.count, isWrapped: false))
    return lines
}

/// What a text of several lines keeps between draws: its lines as last shown and how far it is scrolled.
public final class _TextBox: _Replaceable {
    var characters: [Character] = []
    var lines: [_TextLine] = []
    /// The character each line begins with.
    public var lineStarts: [Int] { lines.isEmpty ? [0] : lines.map(\.range.lowerBound) }
    var width = -1.0
    var font = ""
    var x: (_ offset: Int, _ line: Int) -> Double = { _, _ in 0 }
    var offset: (_ position: Double, _ line: Int) -> Int = { _, _ in 0 }
    var scroll = 0.0
    /// The cursor and length when last drawn: the view follows the cursor only when they change.
    var followed: (head: Int, count: Int)?
    /// Where up and down try to stay.
    var goal: Double?

    public init() {}

    public var _isReplaceable: Bool { scroll == 0 && goal == nil }

    /// The line that shows the cursor at `head`.
    func line(of head: Int) -> Int {
        lines.lastIndex { $0.range.lowerBound <= head } ?? 0
    }

    /// Takes the movements that depend on how the text is shown. `false` for the rest.
    public func move(_ selection: inout _TextSelection, for event: TextInputEvent) -> Bool {
        guard case .move(let movement, let extending) = event, !lines.isEmpty else {
            goal = nil
            return false
        }
        let head = selection.head
        let current = line(of: head)
        let target: Int
        switch movement {
        case .up, .down:
            let position = goal ?? x(head, current)
            goal = position
            let next = current + (movement == .up ? -1 : 1)
            target = next < 0 ? 0 : next >= lines.count ? characters.count : offset(position, next)
        case .start:
            goal = nil
            target = lines[current].range.lowerBound
        case .end:
            goal = nil
            let line = lines[current]
            // Before the space a wrapped line breaks at, or the cursor would show on the next line.
            target = line.isWrapped && !line.range.isEmpty && characters[line.range.upperBound - 1] == " "
                ? line.range.upperBound - 1 : line.range.upperBound
        default:
            goal = nil
            return false
        }
        selection.head = target
        if !extending { selection.anchor = target }
        return true
    }
}

/// The characters of a text input of several lines, wrapped to its width, with their cursor and selection.
public struct _EditableText: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    var text: String
    var selection: _TextSelection
    var isFocused: Bool
    var box: _TextBox
    /// Changes when the wheel has moved the text, so that it is drawn again.
    var revision: Int
    var onSelect: (_TextSelection, _ isDragging: Bool) -> Void
    var onScroll: () -> Void
    /// Takes the height of its lines, within the limits of the environment, instead of the one it is offered.
    var growsWithText = false
    /// What it likes to be as broad as, and how much broader. Without it, a common breadth.
    var ideal: (text: String, margin: Double)?
    /// Whether it is in the bezel of a field, where its first line is as high as one that fits its letters.
    var isInBezel = false
    /// The same text with the look of its characters, when they have one.
    var attributed: AttributedString?
    /// Whether the wheel leaves it where it is.
    var isScrollDisabled = false
    /// Whether the fingers take it past its ends, however short it is.
    var bounces = false

    public init(text: String, selection: _TextSelection, isFocused: Bool, box: _TextBox, revision: Int,
                onSelect: @escaping (_TextSelection, _ isDragging: Bool) -> Void, onScroll: @escaping () -> Void, growsWithText: Bool = false,
                ideal: (text: String, margin: Double)? = nil, isInBezel: Bool = false, attributed: AttributedString? = nil,
                isScrollDisabled: Bool = false, bounces: Bool = false) {
        self.text = text
        self.selection = selection
        self.isFocused = isFocused
        self.box = box
        self.revision = revision
        self.onSelect = onSelect
        self.onScroll = onScroll
        self.growsWithText = growsWithText
        self.ideal = ideal
        self.isInBezel = isInBezel
        self.attributed = attributed
        self.isScrollDisabled = isScrollDisabled
        self.bounces = bounces
    }

    public var body: Never {
        fatalError("_EditableText.body cannot be evaluated directly")
    }

    private static let cursorWidth = 1.5

    nonisolated public static func _makeView(view: _GraphValue<_EditableText>, inputs: _ViewInputs) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        let frameTick = inputs.owner.apply { Attribute(value: 0 as UInt64) }
        let lazyScroll = LazyScroll(host: inputs.base.host, frameTick: frameTick)
        return makeNodeOutputs(in: inputs.owner) {
            _ = frameTick.value
            let input = source.value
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
            let characters = Array(input.text)
            let selection = input.selection.clamped(to: characters.count)
            // The pieces of the text that share a look, with where each starts.
            let pieces: [(range: Range<Int>, style: (String) -> Text)] = {
                guard let attributed = input.attributed else { return [] }
                var start = 0
                return attributed.runs.map { run in
                    let count = attributed.characters[run.range].count
                    defer { start += count }
                    let attributes = run.attributes
                    return (start..<(start + count), {
                        Text.part($0, attributes)
                            .inheriting(font: values._textFont, color: values.foregroundStyle.color)
                    })
                }
            }()
            /// What `range` is made of, piece by piece.
            func parts(_ range: Range<Int>) -> [(text: String, styled: Text)] {
                guard !pieces.isEmpty else {
                    let string = String(characters[range])
                    return [(string, styled(string))]
                }
                return pieces.compactMap { piece in
                    let part = piece.range.clamped(to: range)
                    guard !part.isEmpty else { return nil }
                    let string = String(characters[part])
                    return (string, piece.style(string))
                }
            }
            func room(_ range: Range<Int>) -> Double {
                parts(range).reduce(0) { $0 + $1.styled.sizeThatFits(proposal: .unspecified, measurer: measurer).width }
            }
            let letters = input.isInBezel ? measurer.fieldLineHeight(of: values._textFont, isIdeal: true) : nil
            let height = pieces.reduce(letters ?? size("Ag").height) {
                max($0, $1.style("Ag").sizeThatFits(proposal: .unspecified, measurer: measurer).height)
            }
            // From a line to the next one. The text styles have a space between them.
            let pitch = max(height, input.growsWithText ? measurer.fieldLineHeight(of: values._textFont, isIdeal: false) ?? 0 : 0)
            let font = styled("Ag").fullFont
            // Without a color of its own it is plain black or white, not the softer color of the labels.
            let plain = values.colorScheme == .dark ? 1.0 : 0.001
            let color = styled("Ag").resolvedColor ?? Color(red: plain, green: plain, blue: plain)
            let gutter = values._scrollerGutter
            let box = input.box

            func layOut(width: Double) {
                let key = "\(font.name) \(font.size) \(font.isBold) \(input.attributed.map { $0.hashValue } ?? 0)"
                if box.width != width || box.font != key || box.characters != characters {
                    box.characters = characters
                    box.width = width
                    box.font = key
                    box.lines = _wrappedLines(characters, width: width - cursorWidth) { room($0.startIndex..<$0.endIndex) }
                }
                let lines = box.lines
                func x(_ offset: Int, _ line: Int) -> Double {
                    let start = lines[line].range.lowerBound
                    return offset <= start ? 0 : room(start..<min(offset, characters.count))
                }
                box.x = x
                box.offset = { position, line in
                    let range = lines[line].range
                    var low = range.lowerBound
                    // A wrapped line ends where the next one starts, so the cursor stops before its last character.
                    var high = max(low, range.upperBound - (lines[line].isWrapped ? 1 : 0))
                    while low < high {
                        let middle = (low + high) / 2
                        if (x(middle, line) + x(middle + 1, line)) / 2 < position { low = middle + 1 } else { high = middle }
                    }
                    return low
                }
            }

            return LayoutEngineBox(
                measure: { proposal in
                    let width = proposal.width.flatMap { $0.isFinite ? Double($0) : nil }
                        ?? input.ideal.map { Double(styled($0.text).sizeThatFits(proposal: .unspecified, measurer: measurer).width) + $0.margin } ?? 200
                    if !input.growsWithText, let height = proposal.height, height.isFinite {
                        return LayoutSize(width: width, height: height)
                    }
                    layOut(width: width)
                    var lines = box.lines.count
                    if input.growsWithText {
                        lines = min(max(lines, values._reservedLines ?? 1), max(1, values.lineLimit ?? Int.max))
                    }
                    return LayoutSize(width: width, height: height + pitch * Double(lines - 1))
                },
                draw: { frame in
                    // What it shows is scrolled apart.
                    Graph.noteRead()
                    layOut(width: frame.width)
                    let lines = box.lines
                    let total = height + pitch * Double(lines.count - 1)
                    let limit = max(0, total - frame.height)
                    let head = selection.head
                    if input.isFocused, box.followed?.head != head || box.followed?.count != characters.count {
                        let top = pitch * Double(box.line(of: head))
                        box.scroll = max(min(box.scroll, top), top + height - frame.height)
                        box.followed = (head, characters.count)
                    }
                    box.scroll = max(0, min(box.scroll, limit))
                    // Past an end, for as long as the fingers hold it or it goes back.
                    let stretch = lazyScroll.stretch(displayScale: values.displayScale).y
                    let scroll = box.scroll + stretch
                    func line(at y: Double) -> Int {
                        max(0, min(lines.count - 1, Int(((y + scroll) / max(pitch, 1)).rounded(.down))))
                    }
                    func item(_ x: Double, _ y: Double, _ width: Double, _ height: Double,
                              _ content: DisplayListContent) -> DisplayListItem {
                        DisplayListItem(
                            frame: LayoutPoint(x: x, y: y), size: LayoutSize(width: width, height: height),
                            version: DisplayVersion(value: 1), identity: identity, payload: 4, content: content)
                    }
                    let characterRegion = HitRegion(
                        id: UInt64(source.id.rawValue), kind: .caret,
                        caret: { point, clicks in
                            let row = line(at: point.y)
                            box.goal = nil
                            let cursor = box.offset(point.x, row)
                            switch clicks {
                            case 0:
                                input.onSelect(_TextSelection(anchor: cursor, head: cursor), true)
                            case 1:
                                input.onSelect(_TextSelection(anchor: cursor, head: cursor), false)
                            case 2 where !lines[row].range.isEmpty:
                                var character = lines[row].range.lowerBound
                                while character < lines[row].range.upperBound - 1 && box.x(character + 1, row) <= point.x {
                                    character += 1
                                }
                                input.onSelect(_TextSelection.word(at: character, in: input.text), false)
                            default:
                                input.onSelect(_TextSelection(anchor: lines[row].range.lowerBound,
                                                              head: lines[row].range.upperBound), false)
                            }
                        })
                    func move(_ deltaY: Double) -> Bool {
                        let next = max(0, min(box.scroll - deltaY, limit))
                        guard !input.isScrollDisabled, next != box.scroll else { return false }
                        box.scroll = next
                        input.onScroll()
                        return true
                    }
                    let wheel = HitRegion(id: UInt64(source.id.rawValue), kind: .scroll, scroll: { move($1) })
                    if input.bounces, !input.isScrollDisabled {
                        wheel.followWheel = { [weak lazyScroll] _, deltaY, phase, time in
                            if phase.isMoving { lazyScroll?.bounce.follow(LayoutPoint(x: 0, y: -deltaY), at: time) }
                        }
                        wheel.holdsWheel = { [weak lazyScroll] in lazyScroll?.bounce.holdsWheel == true }
                        wheel.overscroll = { [weak lazyScroll] _, deltaY, phase, time in
                            lazyScroll?.overscroll(
                                LayoutPoint(x: 0, y: -deltaY), phase, at: time, bounceAxes: .vertical,
                                position: LayoutPoint(x: 0, y: box.scroll), limit: LayoutPoint(x: 0, y: limit),
                                scroll: { move(deltaY) }, enter: { _ in })
                        }
                    }
                    var items = [
                        hitItem(wheel, frame: frame, identity: identity),
                        hitItem(characterRegion, frame: frame, identity: identity),
                        item(frame.origin.x, frame.origin.y, frame.width, frame.height,
                             .beginClip(cornerRadius: 0, isEllipse: false)),
                    ]
                    // Only what can be seen is drawn.
                    for row in line(at: 0)...line(at: frame.height) {
                        let range = lines[row].range
                        let top = frame.origin.y + pitch * Double(row) - scroll
                        if input.isFocused && !selection.isEmpty {
                            let from = max(range.lowerBound, selection.range.lowerBound)
                            let to = min(range.upperBound, selection.range.upperBound)
                            // A selected line break shows as a little room after the line.
                            let breaks = !lines[row].isWrapped && selection.range.contains(range.upperBound)
                            if from < to || breaks && from == to {
                                let start = box.x(from, row)
                                let width = min(box.x(to, row) - start + (breaks ? 4 : 0), frame.width - start)
                                items.append(item(frame.origin.x + start, top, width, height,
                                                  .fillRect(colorRed: palette.selection.red, colorGreen: palette.selection.green, colorBlue: palette.selection.blue, colorAlpha: palette.selection.opacity)))
                            }
                        }
                        if !range.isEmpty {
                            var left = frame.origin.x
                            for part in parts(range) {
                                let taken = part.styled.sizeThatFits(proposal: .unspecified, measurer: measurer)
                                let font = pieces.isEmpty ? font : part.styled.fullFont
                                let color = pieces.isEmpty ? color : part.styled.resolvedColor ?? color
                                // Larger letters share the bottom of the line with the smaller ones.
                                var drawn = item(left, top + height - taken.height, taken.width, taken.height, .text(
                                    string: part.text, fontName: font.name, fontSize: font.size,
                                    isBold: part.styled.fullFont.isBold, isItalic: part.styled.isItalic,
                                    colorRed: color.red, colorGreen: color.green, colorBlue: color.blue,
                                    colorAlpha: color.opacity))
                                drawn.textStyle = part.styled.textStyle
                                items.append(drawn)
                                left += taken.width
                            }
                        }
                    }
                    if input.isFocused && selection.isEmpty {
                        let row = box.line(of: head)
                        items.append(item(frame.origin.x + min(box.x(head, row), frame.width - cursorWidth),
                                          frame.origin.y + pitch * Double(row) - scroll, cursorWidth, height,
                                          .fillRect(colorRed: 0, colorGreen: 0.48, colorBlue: 1, colorAlpha: 1)))
                    }
                    items.append(item(frame.origin.x, frame.origin.y, frame.width, frame.height, .endEffect))
                    // A field that grows scrolls without saying so.
                    if limit > 0, !input.growsWithText {
                        let bar = max(20, frame.height * (frame.height - abs(stretch)) / total)
                        // In its own strip beside the text, or over its edge where scroll bars float.
                        let thickness = gutter > 0 ? 7.0 : 4.0
                        let left = gutter > 0 ? frame.width + 5 + (gutter - thickness) / 2 : frame.width - thickness
                        items.append(item(frame.origin.x + left,
                                          frame.origin.y + (frame.height - bar) * box.scroll / limit, thickness, bar,
                                          .capsule(colorRed: palette.indicator.red, colorGreen: palette.indicator.green, colorBlue: palette.indicator.blue, colorAlpha: palette.indicator.opacity)))
                    }
                    return items
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_EditableText>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
