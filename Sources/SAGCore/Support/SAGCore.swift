import SwiftAttributeGraph
#if canImport(CoreGraphics)
@_exported import CoreGraphics
#elseif canImport(WinCoreGraphics)
@_exported import WinCoreGraphics

public typealias CGRect = WinCoreGraphics.CGRect
public typealias CGPoint = WinCoreGraphics.CGPoint
public typealias CGSize = WinCoreGraphics.CGSize
public typealias CGVector = WinCoreGraphics.CGVector
public typealias CGFloat = WinCoreGraphics.CGFloat
#endif
