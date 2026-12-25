import Foundation
import AtomicRender

/// Structured visual representation for a display list item (`SwiftUICore.DisplayListContent`).
public enum DisplayListContent: Equatable, Sendable {
    /// Solid filled rectangle with RGBA color.
    case fillRect(colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double)
    
    /// Stroked rectangle outline with RGBA color and stroke line width.
    case strokeRect(colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double, lineWidth: Double)
    
    /// Rounded rectangle with corner radius and RGBA fill.
    case roundedRect(cornerRadius: Double, colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double)
    
    /// Ellipse or circle within the bounding rectangle with RGBA fill.
    case ellipse(colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double)
    
    /// Capsule (pill shape) with RGBA fill.
    case capsule(colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double)
    
    /// Outline of a rounded rectangle with RGBA color and stroke line width.
    case strokeRoundedRect(cornerRadius: Double, colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double, lineWidth: Double)
    
    /// Outline of the ellipse within the bounding rectangle with RGBA color and stroke line width.
    case strokeEllipse(colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double, lineWidth: Double)
    
    /// The description is diagnostic only; elements carry the actual geometry in local coordinates.
    case path(description: String, colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double, isStroke: Bool, lineWidth: Double, elements: [Path.Segment] = [])
    
    /// Formatted text string with font name, size, weight, alignment and RGBA color.
    case text(string: String, fontName: String, fontSize: Double, isBold: Bool, isItalic: Bool, colorRed: Double, colorGreen: Double, colorBlue: Double, colorAlpha: Double)
    
    /// Some of the letters of a text that is drawn apart, in the frame of all of it.
    case glyphs(RenderGlyphs)

    /// Image reference, destination mode and bundle identifier.
    case image(name: String, bundle: String?, isSystem: Bool)
    
    /// An image carried as bytes.
    case encodedImage(_ImageData)
    
    /// Endpoints are unit coordinates within the item. Stops retain colors and positions.
    case linearGradient(startX: Double, startY: Double, endX: Double, endY: Double, stopCount: Int, stops: [Gradient.Stop] = [])
    case radialGradient(centerX: Double, centerY: Double, startRadius: Double, endRadius: Double, heightScale: Double = 1, stops: [Gradient.Stop])
    /// Turns around a center in unit coordinates of the frame, clockwise on screen, from `angle` radians.
    case conicGradient(centerX: Double, centerY: Double, angle: Double, stops: [Gradient.Stop])

    /// The colors of a function of the app, over the frame of the item or, when it is placed already, from its corner.
    case shaderPaint(RenderShader, isPlaced: Bool)
    
    /// What a canvas drew, which is one drawing for all that is around it. Its item has the frame of the canvas.
    case picture(DrawnPicture)

    /// An area that answers to the pointer. It is not drawn.
    case hitRegion(HitRegion)
    
    /// A system symbol in a color, its layers colored as `mode` says; `nil` is the symbol's own choice, a single color.
    case symbol(name: String, pointSize: Double, red: Double, green: Double, blue: Double, alpha: Double,
                mode: SymbolRenderingMode? = nil)
    
    /// Keeps what follows, up to the matching `endEffect`, inside the shape that fills this item's frame.
    case beginClip(cornerRadius: Double, isEllipse: Bool, elements: [Path.Segment]? = nil, isEOFilled: Bool = false, antialiased: Bool = true)
    
    /// Masks what follows using a resolved visual list in the mask frame's local coordinates.
    case beginMask(RenderDisplayList)

    /// Composites each view that follows with its backdrop in the chosen mode, but for those inside that have their own.
    case beginBlend(RenderBlendMode)

    /// Gives what follows, up to the matching `endEffect`, a shadow.
    case beginShadow(radius: Double, x: Double, y: Double, red: Double, green: Double, blue: Double, alpha: Double)
    
    /// Draws what follows, up to the matching `endEffect`, with this opacity. As the other effects, it applies to each
    /// view inside by itself: what is behind another one shows through it, unless they are a group.
    case beginOpacity(Double)

    /// Draws what follows, up to the matching `endEffect`, together, so that the effects around it apply to the whole.
    case beginGroup
    
    /// Says how the changes of what follows, up to the matching `endEffect`, are animated.
    case beginAnimation(AnimationScope)
    
    /// Says how what follows, up to the matching `endEffect`, arrives and leaves.
    case beginTransition(TransitionScope)
    
    /// Draws what follows, up to the matching `endEffect`, scaled about the centre of this item's frame.
    case beginScale(Double)
    
    /// Turns, resizes or moves what follows until the matching `endEffect`. Its item has the frame of the view.
    case beginTransform(_ViewTransform)

    /// Blurs what follows, up to the matching `endEffect`. Its item has the frame of the view.
    case beginBlur(radius: Double, isOpaque: Bool)

    /// Recolors what follows, up to the matching `endEffect`, with a color matrix. Its item has the frame of the view.
    case beginColorMatrix(_ColorMatrix)

    /// Changes what follows, up to the matching `endEffect`, by a filter. Its item has the frame of the view, which the shader
    /// of a filter is over; one that is placed already is so from the corner of the frame.
    case beginFilter(RenderFilter, isPlaced: Bool)
    
    /// Ends the latest effect still open.
    case endEffect
    /// Something to draw over the window. The root replaces it with its items.
    case overlay(WindowOverlay)
    
    /// What a view wants to hear about its life. It is not drawn.
    case lifecycle(LifecycleMarker)

    /// Says something of what follows, up to the matching `accessibilityEnd`, to assistive technologies. Its item has the
    /// frame of the view. It is not drawn.
    case accessibility(_AccessibilityScope)
    case accessibilityEnd
    
    /// Visual modifier layer applied to items (clip, opacity, or transform).
    case layer(opacity: Double, clipCornerRadius: Double?)

    /// A view of the platform, which the host puts in the item's frame.
    case platformView(PlatformViewHandle)

    /// The bezel of a native control, which the platform draws in the item's frame.
    case control(RenderControl)
}
