import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
@testable import AtomicCore

@Suite("Core Extension Types Batch 66 Tests")
struct CoreExtensionTypesBatch66Tests {

    @Test("Test SystemFormatStyle and Text DateStyle")
    func testDateFormatting() {
        let now = Date()
        let offset = SystemFormatStyle.DateOffset(anchor: now)
        #expect(offset.anchor == now)

        let reference = SystemFormatStyle.DateReference(targetDate: now)
        #expect(reference.targetDate == now)

        let timeStyle = Text.DateStyle.time
        let dateStyle = Text.DateStyle.date
        #expect(timeStyle != dateStyle)
    }

    @Test("Test DebugReplaceableViewStorageBase and Builders")
    func testStorageAndBuilders() {
        let storage = DebugReplaceableViewStorageBase()
        #expect(storage.id != nil)

        let builder = DefinitionBuilder()
        #expect(type(of: builder) == DefinitionBuilder.self)

        let empty = EmptyDefinition()
        #expect(type(of: empty) == EmptyDefinition.self)
    }

    @Test("Test DepthTraitKey and EnableRuntimeConcurrencyCheck")
    func testTraitsAndConcurrency() {
        #expect(DepthTraitKey.defaultValue == 0.0)
        #expect(EnableRuntimeConcurrencyCheck.isEnabled == true)
    }

    @Test("Test FixedRoundedRect, FormatArgument, and IDView")
    func testGeometryFormatAndIDView() {
        let rect = FixedRoundedRect(rect: CGRect(x: 0, y: 0, width: 100, height: 50), cornerRadius: 8)
        #expect(rect.cornerRadius == 8)

        let arg = LocalizedStringKey.FormatArgument(value: "arg1")
        #expect(arg.value == "arg1")

        let idView = IDView(content: Text("Hello"), id: "item-1")
        #expect(idView.id == "item-1")
        #expect(type(of: idView.body) != nil)
    }

    @Test("Test FontAttribute and ForegroundColorAttribute")
    func testTextAttributes() {
        let fontAttr = FontAttribute.font(.body)
        #expect(fontAttr == .font(.body))

        let colorAttr = ForegroundColorAttribute.color(.blue)
        #expect(colorAttr == .color(.blue))
    }
}
