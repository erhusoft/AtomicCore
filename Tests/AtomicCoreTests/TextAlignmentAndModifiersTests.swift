import Testing
@_spi(Host) import AtomicCore

@Suite("TextAlignmentAndModifiersTests")
@MainActor
struct TextAlignmentAndModifiersTests {
    @Test
    func testTextAlignmentValues() {
        #expect(TextAlignment.leading != TextAlignment.center)
        #expect(TextAlignment.trailing != TextAlignment.leading)
        #expect(Text.TruncationMode.head != Text.TruncationMode.tail)
        #expect(Text.TruncationMode.middle != Text.TruncationMode.head)
    }

    @Test
    @MainActor
    func testTextViewModifiers() {
        let view = Text("Headline Title")
            .lineLimit(3)
            .multilineTextAlignment(.center)
            .truncationMode(.middle)

        _ = view
    }
}
