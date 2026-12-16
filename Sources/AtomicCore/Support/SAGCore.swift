import AtomicGraph
#if canImport(CoreGraphics)
@_exported import CoreGraphics
#elseif canImport(AtomicGraphics)
@_exported import AtomicGraphics

public typealias CGRect = AtomicGraphics.CGRect
public typealias CGPoint = AtomicGraphics.CGPoint
public typealias CGSize = AtomicGraphics.CGSize
public typealias CGVector = AtomicGraphics.CGVector
public typealias CGFloat = AtomicGraphics.CGFloat
#endif
