import AtomicGraph
import Foundation

// MARK: - _ColorMatrix

/// A 5x5 color transformation matrix.
public struct _ColorMatrix: Equatable, Hashable, Sendable {
    public var m11: Double = 1, m12: Double = 0, m13: Double = 0, m14: Double = 0, m15: Double = 0
    public var m21: Double = 0, m22: Double = 1, m23: Double = 0, m24: Double = 0, m25: Double = 0
    public var m31: Double = 0, m32: Double = 0, m33: Double = 1, m34: Double = 0, m35: Double = 0
    public var m41: Double = 0, m42: Double = 0, m43: Double = 0, m44: Double = 1, m45: Double = 0
    public var m51: Double = 0, m52: Double = 0, m53: Double = 0, m54: Double = 0, m55: Double = 1

    public init() {}

    public static let identity = _ColorMatrix()

    /// A matrix whose first four rows are `rows`, each with four coefficients and a bias; the fifth row stays
    /// `0 0 0 0 1`.
    init(rows: [[Double]]) {
        (m11, m12, m13, m14, m15) = (rows[0][0], rows[0][1], rows[0][2], rows[0][3], rows[0][4])
        (m21, m22, m23, m24, m25) = (rows[1][0], rows[1][1], rows[1][2], rows[1][3], rows[1][4])
        (m31, m32, m33, m34, m35) = (rows[2][0], rows[2][1], rows[2][2], rows[2][3], rows[2][4])
        (m41, m42, m43, m44, m45) = (rows[3][0], rows[3][1], rows[3][2], rows[3][3], rows[3][4])
    }

    /// The matrix `amount` of the way to `other`.
    func interpolated(to other: Self, amount: Double) -> Self {
        Self(rows: zip(rows, other.rows).map { zip($0, $1).map { $0 + ($1 - $0) * amount } })
    }

    /// The red, green, blue and alpha rows: the output component is the dot product of the row's first four numbers
    /// with the input (red, green, blue, alpha), plus the fifth.
    var rows: [[Double]] {
        [[m11, m12, m13, m14, m15], [m21, m22, m23, m24, m25], [m31, m32, m33, m34, m35], [m41, m42, m43, m44, m45]]
    }

    /// Luminance weights of sRGB (Rec. 709).
    static let luminance: [Double] = [0.2126, 0.7152, 0.0722]

    /// A matrix that blends each row of the identity with `rgbRow` for red, green and blue: `amount` 0 is the
    /// identity, 1 is `rgbRow` on all three.
    static func blend(towards rgbRow: [Double], amount: Double) -> _ColorMatrix {
        let identity = _ColorMatrix.identity.rows
        return _ColorMatrix(rows: (0..<3).map { i in
            (0..<5).map { j in identity[i][j] * (1 - amount) + rgbRow[j] * amount }
        } + [identity[3]])
    }

    static func grayscale(_ amount: Double) -> _ColorMatrix {
        blend(towards: luminance + [0, 0], amount: amount)
    }

    static func saturation(_ amount: Double) -> _ColorMatrix {
        blend(towards: luminance + [0, 0], amount: 1 - amount)
    }

    static func brightness(_ amount: Double) -> _ColorMatrix {
        _ColorMatrix(rows: [[1, 0, 0, 0, amount], [0, 1, 0, 0, amount], [0, 0, 1, 0, amount], [0, 0, 0, 1, 0]])
    }

    static func contrast(_ amount: Double) -> _ColorMatrix {
        let bias = (1 - amount) / 2
        return _ColorMatrix(rows: [[amount, 0, 0, 0, bias], [0, amount, 0, 0, bias], [0, 0, amount, 0, bias],
                                   [0, 0, 0, 1, 0]])
    }

    static let inverted = _ColorMatrix(rows: [[-1, 0, 0, 0, 1], [0, -1, 0, 0, 1], [0, 0, -1, 0, 1], [0, 0, 0, 1, 0]])

    static func multiply(_ color: Color) -> _ColorMatrix {
        _ColorMatrix(rows: [[color.red, 0, 0, 0, 0], [0, color.green, 0, 0, 0], [0, 0, color.blue, 0, 0],
                            [0, 0, 0, color.opacity, 0]])
    }

    static let luminanceToAlpha = _ColorMatrix(rows: [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0],
                                                      luminance + [0, 0]])

    /// Turns hues around the color wheel by `radians`, keeping luminance (the matrix of the CSS `hue-rotate` filter).
    static func hueRotation(_ radians: Double) -> _ColorMatrix {
        let c = cos(radians), s = sin(radians)
        return _ColorMatrix(rows: [
            [0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715, 0.072 - c * 0.072 + s * 0.928, 0, 0],
            [0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140, 0.072 - c * 0.072 - s * 0.283, 0, 0],
            [0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715, 0.072 + c * 0.928 + s * 0.072, 0, 0],
            [0, 0, 0, 1, 0],
        ])
    }
}

/// A modifier whose effect is a color matrix over the whole view.
protocol _ColorMatrixModifier: _RemoveGlobalActorIsolation, ViewModifier {
    /// The matrix, or `nil` when the modifier leaves the colors as they are.
    var colorMatrix: _ColorMatrix? { get }
}

extension _ColorMatrixModifier {
    /// Draws the view apart and recolors it with the modifier's matrix.
    nonisolated static func makeColorMatrixView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            guard let matrix = value.value.colorMatrix, matrix != .identity else { return child }
            return child.surrounded(identity: displayIdentity(value.id)) { area in (.beginColorMatrix(matrix), area) }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Makes this view gray by `amount`, from 0 (as is) to 1 (fully gray) (`SwiftUI.View.grayscale(_:)`).
    nonisolated public func grayscale(_ amount: Double) -> some View { modifier(_GrayscaleEffect(amount: amount)) }

    /// Brightens this view by adding `amount` to each color component (`SwiftUI.View.brightness(_:)`).
    nonisolated public func brightness(_ amount: Double) -> some View { modifier(_BrightnessEffect(amount: amount)) }

    /// Spreads this view's colors away from middle gray by `amount`; 1 leaves them as they are
    /// (`SwiftUI.View.contrast(_:)`).
    nonisolated public func contrast(_ amount: Double) -> some View { modifier(_ContrastEffect(amount: amount)) }

    /// Sets how colorful this view is: 0 is gray, 1 is as is (`SwiftUI.View.saturation(_:)`).
    nonisolated public func saturation(_ amount: Double) -> some View { modifier(_SaturationEffect(amount: amount)) }

    /// Inverts this view's colors (`SwiftUI.View.colorInvert()`).
    nonisolated public func colorInvert() -> some View { modifier(_ColorInvertEffect()) }

    /// Multiplies this view's colors by `color` (`SwiftUI.View.colorMultiply(_:)`).
    nonisolated public func colorMultiply(_ color: Color) -> some View { modifier(_ColorMultiplyEffect(color: color)) }

    /// Makes this view transparent where it is dark and opaque where it is bright, in black
    /// (`SwiftUI.View.luminanceToAlpha()`).
    nonisolated public func luminanceToAlpha() -> some View { modifier(_LuminanceToAlphaEffect()) }
}

// MARK: - _ColorMatrixEffect

/// An internal view modifier applying a 5x5 color matrix transformation.
public struct _ColorMatrixEffect: _ColorMatrixModifier, Equatable, Sendable {
    public var matrix: _ColorMatrix

    public init(matrix: _ColorMatrix) {
        self.matrix = matrix
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ColorMonochromeEffect

/// An internal view modifier applying monochrome tinting.
public struct _ColorMonochromeEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var amount: Double
    public var color: Color

    public init(amount: Double, color: Color) {
        self.amount = amount
        self.color = color
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ColorMultiplyEffect

/// An internal view modifier multiplying layer colors by a given color.
public struct _ColorMultiplyEffect: _ColorMatrixModifier, Equatable, Sendable {
    public var color: Color

    public init(color: Color) {
        self.color = color
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _CompositingGroupEffect

/// An internal view modifier rendering content into an offscreen buffer before compositing.
public struct _CompositingGroupEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - Color matrix effects

extension _ColorMatrixEffect {
    var colorMatrix: _ColorMatrix? { matrix }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _ColorMultiplyEffect {
    var colorMatrix: _ColorMatrix? { .multiply(color) }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _GrayscaleEffect {
    var colorMatrix: _ColorMatrix? { .grayscale(amount) }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _SaturationEffect {
    var colorMatrix: _ColorMatrix? { .saturation(amount) }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _BrightnessEffect {
    var colorMatrix: _ColorMatrix? { .brightness(amount) }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _ContrastEffect {
    var colorMatrix: _ColorMatrix? { .contrast(amount) }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _ColorInvertEffect {
    var colorMatrix: _ColorMatrix? { .inverted }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _LuminanceToAlphaEffect {
    var colorMatrix: _ColorMatrix? { .luminanceToAlpha }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}

extension _HueRotationEffect: _ColorMatrixModifier {
    var colorMatrix: _ColorMatrix? { .hueRotation(angle.radians) }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs { makeColorMatrixView(modifier: modifier, inputs: inputs, body: body) }
}
