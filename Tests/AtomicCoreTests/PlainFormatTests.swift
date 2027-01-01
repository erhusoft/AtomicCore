import Foundation
import Testing
@testable import AtomicCore

/// The formats filled in without `String(format:locale:)` give what it gives, on each system.
@Suite struct PlainFormatTests {
    static let locales = ["en_US", "de_DE", "de_CH", "fr_FR", "es_ES", "es_MX", "pt_BR", "ar_EG", "ar_SA", "he_IL", "hi_IN", "en_IN", "bn_BD",
                          "ja_JP", "zh_CN", "ru_RU", "fa_IR", "th_TH", "en_US_POSIX"]
    static let numbers: [Int] = [0, 7, -5, 12, 999, 1000, -1234, 12_345, 123_456, 1_234_567, -98_765_432, 100_000_000, Int.max, Int.min]

    @Test func wholeNumbersAsStringFormat() {
        for identifier in Self.locales {
            let locale = Locale(identifier: identifier)
            for number in Self.numbers {
                let expected = String(format: "%lld", locale: locale, arguments: [number])
                #expect(PlainFormat.string("%lld", locale: locale, values: [number]) == expected, "\(identifier) \(number)")
                let small = Int32(truncatingIfNeeded: number)
                #expect(PlainFormat.string("%d", locale: locale, values: [small])
                        == String(format: "%d", locale: locale, arguments: [small]), "\(identifier) \(small)")
            }
            let large = UInt64(Int64.max)
            #expect(PlainFormat.string("%llu", locale: locale, values: [large])
                    == String(format: "%llu", locale: locale, arguments: [large]), "\(identifier) \(large)")
        }
    }

    /// Past Int64.max the Foundation of Windows writes "-1"; this is what the Mac writes.
    @Test func theLargestUnsignedNumber() {
        #expect(PlainFormat.string("%llu", locale: Locale(identifier: "en_US"), values: [UInt64.max])
                == "18,446,744,073,709,551,615")
    }

    @Test func stringsAndLiteralsAsStringFormat() {
        let locale = Locale(identifier: "de_DE")
        let values: [any CVarArg] = [NSString(string: "Ada"), 1234, NSString(string: "50%")]
        let format = "Row %@: %lld items, 100%% of %@"
        #expect(PlainFormat.string(format, locale: locale, values: values)
                == String(format: format, locale: locale, arguments: values))
    }

    @Test func othersAreLeftToStringFormat() {
        let locale = Locale(identifier: "en_US")
        #expect(PlainFormat.string("%.2f", locale: locale, values: [1.5]) == nil)
        #expect(PlainFormat.string("%lf", locale: locale, values: [1.5]) == nil)
        #expect(PlainFormat.string("%02d", locale: locale, values: [Int32(3)]) == nil)
        #expect(PlainFormat.string("%1$@", locale: locale, values: [NSString(string: "a")]) == nil)
        #expect(PlainFormat.string("%u", locale: locale, values: [-1]) == nil)
        #expect(PlainFormat.string("%@ %@", locale: locale, values: [NSString(string: "a")]) == nil)
    }

    @Test func textOfAKeyWithNumbers() {
        let key: LocalizedStringKey = "Row \(1234) of \("many")"
        #expect(key.text(locale: Locale(identifier: "en_US")).rawString == "Row 1,234 of many")
    }
}
