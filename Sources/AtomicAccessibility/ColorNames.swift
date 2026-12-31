#if !canImport(Accessibility)
import AtomicGraphics

/// The name of `color` that is read out to who cannot see it, as "dark red" or "light grayish blue"
/// (`Accessibility.AXNameFromColor`), in English.
///
/// It names the color as the Accessibility framework of macOS does: by the hue of the color, its lightness, which is
/// how much light it sends through its opacity, and how saturated it is; brown is an orange too dark for its name.
public func AXNameFromColor(_ color: CGColor) -> String {
    ColorName(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha).words
}

/// How the Accessibility framework names a color, read from it, with the bounds it keeps in single precision.
private struct ColorName {
    let red: Double, green: Double, blue: Double, alpha: Double

    /// Where each name of a hue ends, as a part of the circle of hues from red; past the last, red again.
    private static let hues: [(end: Double, name: String)] = [
        (0.02800000086426735, "red"), (0.0560000017285347, "red orange"), (0.11100000143051147, "orange"),
        (0.1289999932050705, "yellow orange"), (0.16699999570846558, "yellow"), (0.22200000286102295, "yellow green"),
        (0.3889999985694885, "green"), (0.4690000116825104, "blue green"), (0.5400000214576721, "cyan"),
        (0.6110000014305115, "cyan blue"), (0.6669999957084656, "blue"), (0.800000011920929, "purple"),
        (0.8889999985694885, "magenta"), (0.9169999957084656, "magenta pink"), (0.9580000042915344, "pink"),
        (0.9860000014305115, "pink red"),
    ]

    var words: String {
        if alpha == 0 { return "transparent" }
        let (hue, saturation) = hueAndSaturation
        let luminance = min(max(alpha * (0.7152000069618225 * green + 0.2125999927520752 * red + 0.0722000002861023 * blue), 0), 1)
        if luminance > 0.9900000095367432 { return "white" }
        if luminance < 0.009999999776482582 { return "black" }
        let lightness: String? = luminance < 0.3499999940395355 ? "dark" : luminance > 0.8500000238418579 ? "light" : nil
        if saturation < 0.05000000074505806 { return Self.joined(lightness, "gray") }
        let isBrown = hue > 0.0560000017285347 && hue < 0.11100000143051147 && luminance < 0.5400000214576721
        let modifier: String? = saturation < 0.20000000298023224 ? "grayish"
            : saturation > 0.8999999761581421 && luminance > 0.699999988079071 ? "vibrant" : nil
        let name = isBrown ? "brown" : Self.hues.first { hue < $0.end }?.name ?? "red"
        return Self.joined(lightness, modifier, name)
    }

    /// The hue, as a part of the circle from red, and the saturation of the color, as HSB has them.
    private var hueAndSaturation: (Double, Double) {
        let maximum = max(red, green, blue)
        guard maximum > 0 else { return (0, 0) }
        let minimum = min(red, green, blue), delta = maximum - minimum
        let saturation = delta / maximum
        guard saturation != 0 else { return (0, 0) }
        let (r, g, b) = ((maximum - red) / delta, (maximum - green) / delta, (maximum - blue) / delta)
        let sixths: Double
        if maximum == red { sixths = minimum != green ? 1 - g : b + 5 }
        else if maximum == green { sixths = minimum != blue ? 3 - b : r + 1 }
        else { sixths = minimum != red ? 5 - r : 3 + g }
        return ((sixths / 6).truncatingRemainder(dividingBy: 1), saturation)
    }

    private static func joined(_ words: String?...) -> String { words.compactMap { $0 }.joined(separator: " ") }
}
#endif
