/// An alignment position along the horizontal axis (`SwiftUI.HorizontalAlignment` [O, DISENO-FRONTERA §1.4]).
public struct HorizontalAlignment: Equatable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let leading = HorizontalAlignment(rawValue: 0)
    public static let center = HorizontalAlignment(rawValue: 1)
    public static let trailing = HorizontalAlignment(rawValue: 2)
}

/// An alignment position along the vertical axis (`SwiftUI.VerticalAlignment` [O, DISENO-FRONTERA §1.4]).
public struct VerticalAlignment: Equatable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let top = VerticalAlignment(rawValue: 0)
    public static let center = VerticalAlignment(rawValue: 1)
    public static let bottom = VerticalAlignment(rawValue: 2)
    public static let firstTextBaseline = VerticalAlignment(rawValue: 3)
    public static let lastTextBaseline = VerticalAlignment(rawValue: 4)
    /// The middle of the capital letters of the first line, where the icon of a label is centered.
    @_spi(Host) public static let _capitalCenter = VerticalAlignment(rawValue: 5)
}

/// An alignment in both axes (`SwiftUI.Alignment` [O, DISENO-FRONTERA §1.4]).
public struct Alignment: Equatable, Hashable, Sendable {
    public var horizontal: HorizontalAlignment
    public var vertical: VerticalAlignment

    public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {
        self.horizontal = horizontal
        self.vertical = vertical
    }

    public static let center = Alignment(horizontal: .center, vertical: .center)
    public static let leading = Alignment(horizontal: .leading, vertical: .center)
    public static let trailing = Alignment(horizontal: .trailing, vertical: .center)
    public static let top = Alignment(horizontal: .center, vertical: .top)
    public static let bottom = Alignment(horizontal: .center, vertical: .bottom)
    public static let topLeading = Alignment(horizontal: .leading, vertical: .top)
    public static let topTrailing = Alignment(horizontal: .trailing, vertical: .top)
    public static let bottomLeading = Alignment(horizontal: .leading, vertical: .bottom)
    public static let bottomTrailing = Alignment(horizontal: .trailing, vertical: .bottom)
}
