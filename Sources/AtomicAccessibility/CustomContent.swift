#if !canImport(Accessibility)
import Foundation

/// A value under a label that assistive technologies offer apart from an element's label and value
/// (`Accessibility.AXCustomContent`).
public final class AXCustomContent: NSObject, NSCopying {
    /// Whether the content is read out with the element or only when someone asks for it.
    public enum Importance: UInt, Sendable {
        /// Read out when someone asks for it.
        case `default` = 0
        /// Read out with the element.
        case high = 1
    }

    public let attributedLabel: NSAttributedString
    public let attributedValue: NSAttributedString
    public var importance: Importance = .default

    public var label: String { attributedLabel.string }
    public var value: String { attributedValue.string }

    public init(attributedLabel label: NSAttributedString, attributedValue value: NSAttributedString) {
        attributedLabel = label.copy() as! NSAttributedString
        attributedValue = value.copy() as! NSAttributedString
    }

    public convenience init(label: String, value: String) {
        self.init(attributedLabel: NSAttributedString(string: label), attributedValue: NSAttributedString(string: value))
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXCustomContent(attributedLabel: attributedLabel, attributedValue: attributedValue)
        copy.importance = importance
        return copy
    }
}

/// What makes the custom content an element offers (`Accessibility.AXCustomContentReturnBlock`).
public typealias AXCustomContentReturnBlock = () -> [AXCustomContent]?

/// Something that offers assistive technologies custom content (`Accessibility.AXCustomContentProvider`).
public protocol AXCustomContentProvider: AnyObject {
    var accessibilityCustomContent: [AXCustomContent]! { get set }
    /// Makes the content when it is asked for, in place of `accessibilityCustomContent`.
    var accessibilityCustomContentBlock: AXCustomContentReturnBlock? { get set }
}

extension AXCustomContentProvider {
    public var accessibilityCustomContentBlock: AXCustomContentReturnBlock? {
        get { nil }
        set {}
    }
}
#endif
