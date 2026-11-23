import SwiftAttributeGraph

/// A view output key that exports the layout computer attribute for a view (`SwiftUI.LayoutOutputKey` [O, FASE7 §2]).
@_spi(Host) public struct LayoutOutputKey: ViewOutputKey {
    public typealias Value = LayoutComputer
}
