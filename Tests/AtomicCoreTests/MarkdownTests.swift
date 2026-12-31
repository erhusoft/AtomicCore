import Foundation
import Testing
import AtomicFoundationAdditions

/// The same runs as Foundation's `AttributedString(markdown:)` with inline syntax: on macOS this checks Apple's, on
/// Windows ours.
@Suite struct MarkdownTests {
    private func runs(_ markdown: String) throws -> [String] {
        let parsed = try AttributedString(
            markdown: markdown,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        return parsed.runs.map { run in
            var described = String(parsed[run.range].characters)
            if let intent = run.inlinePresentationIntent { described += " #\(intent.rawValue)" }
            if let link = run.link { described += " @\(link.absoluteString)" }
            return described
        }
    }

    @Test func emphasisAndStrongEmphasis() throws {
        #expect(try runs("Hola **mundo**") == ["Hola ", "mundo #2"])
        #expect(try runs("*a* y _b_") == ["a #1", " y ", "b #1"])
        #expect(try runs("***ambos***") == ["ambos #3"])
        #expect(try runs("**a *b* c**") == ["a  #2", "b #3", " c #2"])
        #expect(try runs("*a **b** c*") == ["a  #1", "b #3", " c #1"])
        #expect(try runs("**foo*") == ["*", "foo #1"])
        #expect(try runs("*foo**") == ["foo #1", "*"])
        #expect(try runs("__fuerte__ y *suave*") == ["fuerte #2", " y ", "suave #1"])
    }

    @Test func codeAndStrikethrough() throws {
        #expect(try runs("usa `x*y*` aquí") == ["usa ", "x*y* #4", " aquí"])
        #expect(try runs("``con ` dentro``") == ["con ` dentro #4"])
        #expect(try runs("~~no~~ sí") == ["no #32", " sí"])
        #expect(try runs("~uno~") == ["uno #32"])
    }

    @Test func whatIsNotEmphasisStaysAsItIs() throws {
        #expect(try runs("snake_case_name") == ["snake_case_name"])
        #expect(try runs("_a_b") == ["_a_b"])
        #expect(try runs("a*\"foo\"*") == ["a*\"foo\"*"])
        #expect(try runs("2 * 3 * 4") == ["2 * 3 * 4"])
        #expect(try runs("un\\*literal\\*") == ["un*literal*"])
        #expect(try runs("**sin cerrar") == ["**sin cerrar"])
        #expect(try runs("línea\nsegunda") == ["línea\nsegunda"])
    }

    @Test func links() throws {
        #expect(try runs("ve a [la página](https://example.com) ya") == ["ve a ", "la página @https://example.com", " ya"])
        // What is inside a link loses its intents; the emphasis around it keeps them.
        #expect(try runs("[**fuerte**](https://example.com)") == ["fuerte @https://example.com"])
        #expect(try runs("[`c`](https://u.com)") == ["c @https://u.com"])
        #expect(try runs("**[a](https://u.com)**") == ["a #2 @https://u.com"])
        #expect(try runs("[a *b*](https://u.com) *c*") == ["a b @https://u.com", " ", "c #1"])
        #expect(try runs("[sin enlace] aquí") == ["[sin enlace] aquí"])
    }
}
