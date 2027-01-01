import Foundation

/// Fills in the formats of most texts without `String(format:locale:)`, which makes a number formatter each time it
/// is called: some Foundations make it from nothing, and a screen of texts with numbers in them spends most of its
/// time doing it.
///
/// Only strings (`%@`) and whole numbers (`%d`, `%i`, `%u`, with `l`, `ll`, `h`, `hh`, `q`) are filled in here, and
/// each number with the formatter of the locale, made once; anything else, such as a width, a precision, a position
/// or a number with a fraction, goes to `String(format:locale:)`, as a nil answer says.
enum PlainFormat {
    static func string(_ format: String, locale: Locale, values: [any CVarArg]) -> String? {
        var result = ""
        var next = 0
        var characters = format.unicodeScalars.makeIterator()
        while let character = characters.next() {
            guard character == "%" else {
                result.unicodeScalars.append(character)
                continue
            }
            var length = ""
            var conversion = characters.next()
            while let letter = conversion, "lhq".unicodeScalars.contains(letter) {
                length.unicodeScalars.append(letter)
                conversion = characters.next()
            }
            guard let conversion else { return nil }
            guard ["", "l", "ll", "h", "hh", "q"].contains(length) else { return nil }
            switch conversion {
            case "%" where length.isEmpty:
                result += "%"
            case "@" where length.isEmpty:
                guard next < values.count, let string = values[next] as? NSString else { return nil }
                result += String(string)
                next += 1
            case "d", "i", "u":
                guard next < values.count, let number = wholeNumber(values[next], unsigned: conversion == "u"),
                      let text = formatted(number, locale: locale) else { return nil }
                result += text
                next += 1
            default:
                return nil
            }
        }
        return next == values.count ? result : nil
    }

    private static func wholeNumber(_ value: any CVarArg, unsigned: Bool) -> (negative: Bool, magnitude: UInt64)? {
        func signed<T: BinaryInteger>(_ value: T) -> (Bool, UInt64)? {
            unsigned && value < 0 ? nil : (value < 0, UInt64(value.magnitude))
        }
        switch value {
        case let value as Int: return signed(value)
        case let value as Int64: return signed(value)
        case let value as Int32: return signed(value)
        case let value as Int16: return signed(value)
        case let value as Int8: return signed(value)
        case let value as UInt: return (false, UInt64(value))
        case let value as UInt64: return (false, value)
        case let value as UInt32: return (false, UInt64(value))
        case let value as UInt16: return (false, UInt64(value))
        case let value as UInt8: return (false, UInt64(value))
        default: return nil
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var styles: [String: WholeNumberStyle?] = [:]

    /// A whole number as `String(format:locale:)` writes it, in the style it was seen to write numbers in `locale`.
    private static func formatted(_ number: (negative: Bool, magnitude: UInt64), locale: Locale) -> String? {
        lock.lock()
        let style: WholeNumberStyle?
        if let known = styles[locale.identifier] {
            style = known
        } else {
            style = WholeNumberStyle(locale: locale)
            styles[locale.identifier] = style
        }
        lock.unlock()
        return style?.text(number.negative, number.magnitude)
    }
}

/// How `String(format:locale:)` writes whole numbers in a locale: its digits, the mark between groups, how long the
/// groups are and from how many digits on they are made, and where the minus goes. It is read from three numbers the
/// system writes, and is not used unless it writes them again just as the system did.
struct WholeNumberStyle {
    var digits: [String]
    var separator: String
    /// The length of the last group, and of the others (3 and 2 in India).
    var primary: Int
    var secondary: Int
    /// 2 where 1234 is written without a mark and 12345 with one.
    var minimumGrouping: Int
    var negativePrefix: String
    var negativeSuffix: String

    init?(locale: Locale) {
        let large = String(format: "%lld", locale: locale, arguments: [Int64(1_234_567_890)])
        let small = String(format: "%lld", locale: locale, arguments: [Int64(1234)])
        let minusOne = String(format: "%lld", locale: locale, arguments: [Int64(-1)])
        // Runs of digits and of what is between them.
        var runs: [(isDigit: Bool, text: String)] = []
        for character in large {
            let isDigit = character.isNumber
            if let last = runs.last, last.isDigit == isDigit {
                runs[runs.count - 1].text.append(character)
            } else {
                runs.append((isDigit, String(character)))
            }
        }
        guard let first = runs.first, first.isDigit, let last = runs.last, last.isDigit else { return nil }
        let numberRuns = runs.filter(\.isDigit).map(\.text)
        let marks = Set(runs.filter { !$0.isDigit }.map(\.text))
        let allDigits = numberRuns.joined().map(String.init)
        guard allDigits.count == 10, marks.count <= 1 else { return nil }
        // 1234567890: the digits of 1 to 9, then 0.
        digits = [allDigits[9]] + allDigits[0..<9]
        separator = marks.first ?? ""
        let lengths = numberRuns.map(\.count)
        primary = lengths.count > 1 ? lengths[lengths.count - 1] : 0
        secondary = lengths.count > 2 ? lengths[lengths.count - 2] : primary
        minimumGrouping = 1
        negativePrefix = ""
        negativeSuffix = ""
        guard let one = minusOne.range(of: digits[1]) else { return nil }
        negativePrefix = String(minusOne[..<one.lowerBound])
        negativeSuffix = String(minusOne[one.upperBound...])
        if text(false, 1234) != small {
            minimumGrouping = 2
        }
        guard text(false, 1_234_567_890) == large, text(false, 1234) == small, text(true, 1) == minusOne else { return nil }
    }

    func text(_ negative: Bool, _ magnitude: UInt64) -> String {
        let plain = String(magnitude).map { digits[Int(String($0))!] }
        var result = ""
        let count = plain.count
        let grouped = primary > 0 && count >= primary + minimumGrouping
        for (index, digit) in plain.enumerated() {
            let left = count - index
            if grouped, index > 0, left >= primary,
               left == primary || (left > primary && secondary > 0 && (left - primary) % secondary == 0) {
                result += separator
            }
            result += digit
        }
        return negative ? negativePrefix + result + negativeSuffix : result
    }
}
