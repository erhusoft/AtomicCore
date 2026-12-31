// Sorting objects by a truth value: the Foundation of Apple's systems has it for the classes of Objective-C, and that of
// Windows, whose `NSObject` is a class of Swift, does not.
#if !canImport(Darwin)
import Foundation

extension SortDescriptor where Compared: NSObject {
    /// Sorts by the truth value at `keyPath`, false before true going forward
    /// (`Foundation.SortDescriptor.init(_:order:)`).
    public init(_ keyPath: any KeyPath<Compared, Bool> & Sendable, order: SortOrder = .forward) {
        let ranked = (keyPath as KeyPath<Compared, Bool>).appending(path: \Bool._sortRank)
        self.init(unsafeBitCast(ranked, to: (any KeyPath<Compared, Int> & Sendable).self), order: order)
    }

    /// Sorts by the truth value at `keyPath`, nothing before false and false before true going forward
    /// (`Foundation.SortDescriptor.init(_:order:)`).
    public init(_ keyPath: any KeyPath<Compared, Bool?> & Sendable, order: SortOrder = .forward) {
        let ranked = (keyPath as KeyPath<Compared, Bool?>).appending(path: \Bool?._sortRank)
        self.init(unsafeBitCast(ranked, to: (any KeyPath<Compared, Int?> & Sendable).self), order: order)
    }
}

extension Bool {
    /// Where it goes when sorted: false before true.
    var _sortRank: Int { self ? 1 : 0 }
}

extension Optional where Wrapped == Bool {
    var _sortRank: Int? { map(\._sortRank) }
}
#endif
