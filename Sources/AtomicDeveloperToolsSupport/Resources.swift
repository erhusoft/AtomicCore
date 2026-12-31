#if !canImport(DeveloperToolsSupport)
import Foundation
// Foundation on Windows has a CGFloat of its own; the layout's is that of AtomicGraphics, as the rest of the frame.
import typealias AtomicGraphics.CGFloat

/// A resource of an asset catalog, by its name in a bundle.
struct NamedResource: Hashable, Sendable {
    var name: String
    var bundle: Bundle
}

/// Where a resource is. Its fields are those of Apple's, so that who reads them by reflection finds the same.
enum ResourceReference: Hashable, Sendable {
    case named(NamedResource)
}

/// An image of an asset catalog, as Xcode names it in code (`DeveloperToolsSupport.ImageResource`).
public struct ImageResource: Hashable, Sendable {
    var reference: ResourceReference

    public init(name: String, bundle: Bundle) {
        reference = .named(NamedResource(name: name, bundle: bundle))
    }
}

/// A color of an asset catalog, as Xcode names it in code (`DeveloperToolsSupport.ColorResource`).
public struct ColorResource: Hashable, Sendable {
    var reference: ResourceReference

    public init(name: String, bundle: Bundle) {
        reference = .named(NamedResource(name: name, bundle: bundle))
    }
}

/// The size a preview takes in Xcode (`DeveloperToolsSupport.PreviewLayout`); `fixed3D` is for visionOS only.
public enum PreviewLayout: Sendable {
    case device
    case sizeThatFits
    case fixed(width: CGFloat, height: CGFloat)
}
#endif
