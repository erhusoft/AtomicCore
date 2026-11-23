import SwiftAttributeGraph

/// A view output key that exports the display list attribute for a view hierarchy (`SwiftUI.DisplayListOutputKey` [O, FASE8 §1]).
@_spi(Host) public struct DisplayListOutputKey: ViewOutputKey {
    public typealias Value = DisplayList
}
