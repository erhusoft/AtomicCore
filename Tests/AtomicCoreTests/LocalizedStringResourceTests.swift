import Foundation
import Testing
import AtomicFoundationAdditions

/// The same answers as Foundation's `LocalizedStringResource` and `String(localized:)`: on macOS this checks Apple's,
/// on Windows ours.
@Suite struct LocalizedStringResourceTests {
    @Test func aTextWithoutATableIsItself() {
        #expect(String(localized: "Hola") == "Hola")
        #expect(String(localized: "100%") == "100%")
        #expect(String(localized: LocalizedStringResource("Hola")) == "Hola")
    }

    @Test func itsValuesGoWhereTheirSpecifiersAre() {
        let count = 3, name = "Ana"
        #expect(String(localized: "Tienes \(count) mensajes") == "Tienes 3 mensajes")
        #expect(String(localized: "\(name) al \(50)%") == "Ana al 50%")
        let resource: LocalizedStringResource = "Tienes \(count) mensajes de \(name)"
        #expect(resource.key == "Tienes %lld mensajes de %@")
        #expect(String(localized: resource) == "Tienes 3 mensajes de Ana")
    }

    @Test func aKeyOfItsOwnShowsItsDefaultValue() {
        let resource = LocalizedStringResource("saludo", defaultValue: "Hola \(2) veces")
        #expect(resource.key == "saludo")
        #expect(String(localized: resource) == "Hola 2 veces")
        #expect(String(localized: "saludo", defaultValue: "Hola") == "Hola")
    }

    @Test func aValueCanBeWrittenByAFormatStyle() {
        let style = IntegerFormatStyle<Int>(locale: Locale(identifier: "en_US"))
        #expect(String(localized: "Son \(1234, format: style)") == "Son 1,234")
    }

    @Test func resourcesAreEqualWhenTheyAreTheSame() {
        let a: LocalizedStringResource = "Hola \(1)"
        var b: LocalizedStringResource = "Hola \(1)"
        #expect(a == b)
        #expect(a != LocalizedStringResource("Hola \(1)", table: "Otra"))
        b.locale = Locale(identifier: "xx")
        #expect(a != b)
        #expect(LocalizedStringResource("Hola \(1)") != LocalizedStringResource("Hola \(2)"))
    }
}
