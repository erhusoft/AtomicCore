import AtomicGraph
@_exported import AtomicGraphicsCompatibility

#if !canImport(CoreGraphics)
import AtomicGraphics

public typealias CGRect = AtomicGraphics.CGRect
public typealias CGPoint = AtomicGraphics.CGPoint
public typealias CGSize = AtomicGraphics.CGSize
public typealias CGVector = AtomicGraphics.CGVector
public typealias CGFloat = AtomicGraphics.CGFloat
#endif
