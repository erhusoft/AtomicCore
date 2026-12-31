// Reading a value from what a formatter writes, and comparing texts as the Finder orders them: the Foundation of Windows
// keeps the first to itself and has the second only as it is in Apple's systems.
#if !canImport(Darwin)
import Foundation

extension Formatter {
    /// The value written in `string`, in `obj`, and whether there is one
    /// (`Foundation.Formatter.getObjectValue(_:for:errorDescription:)`). The Foundation of Windows has it but does not
    /// make it public; this one reads what number, date and ISO 8601 formatters write.
    public func getObjectValue(_ obj: UnsafeMutablePointer<AnyObject?>?, for string: String,
                               errorDescription error: UnsafeMutablePointer<NSString?>?) -> Bool {
        let value: AnyObject? = switch self {
        case let number as NumberFormatter: number.number(from: string)
        case let date as DateFormatter: date.date(from: string) as AnyObject?
        case let date as ISO8601DateFormatter: date.date(from: string) as AnyObject?
        default: nil
        }
        guard let value else {
            error?.pointee = NSString(string: "The value “\(string)” is invalid.")
            return false
        }
        obj?.pointee = value
        return true
    }
}

extension String.StandardComparator {
    /// Texts compared as the Finder orders them (`Foundation.String.StandardComparator.localizedStandard`). The
    /// Foundation of Windows only makes the comparators it knows, so here texts are compared by their characters.
    public static var localizedStandard: String.StandardComparator { .lexical }
}
#endif
