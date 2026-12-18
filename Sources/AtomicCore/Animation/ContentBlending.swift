extension DisplayListContent {
    /// The content `progress` of the way to `other`: numbers and colors are mixed. Contents that differ in anything
    /// else, such as their kind or their text, cannot be mixed, and `other` is returned.
    func blended(with other: DisplayListContent, _ progress: Double) -> DisplayListContent {
        func mix(_ from: Double, _ to: Double) -> Double {
            from + (to - from) * progress
        }
        switch (self, other) {
        case let (.fillRect(r, g, b, a), .fillRect(r2, g2, b2, a2)):
            return .fillRect(colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2))
        case let (.ellipse(r, g, b, a), .ellipse(r2, g2, b2, a2)):
            return .ellipse(colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2))
        case let (.capsule(r, g, b, a), .capsule(r2, g2, b2, a2)):
            return .capsule(colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2))
        case let (.roundedRect(c, r, g, b, a), .roundedRect(c2, r2, g2, b2, a2)):
            return .roundedRect(
                cornerRadius: mix(c, c2),
                colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2))
        case let (.strokeRect(r, g, b, a, w), .strokeRect(r2, g2, b2, a2, w2)):
            return .strokeRect(
                colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2),
                lineWidth: mix(w, w2))
        case let (.strokeEllipse(r, g, b, a, w), .strokeEllipse(r2, g2, b2, a2, w2)):
            return .strokeEllipse(
                colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2),
                lineWidth: mix(w, w2))
        case let (.strokeRoundedRect(c, r, g, b, a, w), .strokeRoundedRect(c2, r2, g2, b2, a2, w2)):
            return .strokeRoundedRect(
                cornerRadius: mix(c, c2),
                colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2),
                lineWidth: mix(w, w2))
        case let (.text(s, f, size, bold, italic, r, g, b, a), .text(s2, f2, size2, bold2, italic2, r2, g2, b2, a2))
            where s == s2 && f == f2 && bold == bold2 && italic == italic2:
            return .text(
                string: s2, fontName: f2, fontSize: mix(size, size2), isBold: bold2, isItalic: italic2,
                colorRed: mix(r, r2), colorGreen: mix(g, g2), colorBlue: mix(b, b2), colorAlpha: mix(a, a2))
        case let (.symbol(n, p, r, g, b, a, _), .symbol(n2, p2, r2, g2, b2, a2, mode)) where n == n2:
            return .symbol(
                name: n2, pointSize: mix(p, p2),
                red: mix(r, r2), green: mix(g, g2), blue: mix(b, b2), alpha: mix(a, a2), mode: mode)
        case let (.beginClip(c, e, p, rule, aa), .beginClip(c2, e2, p2, rule2, aa2))
            where e == e2 && p == p2 && rule == rule2 && aa == aa2:
            return .beginClip(cornerRadius: mix(c, c2), isEllipse: e2, elements: p2, isEOFilled: rule2, antialiased: aa2)
        case let (.beginShadow(radius, x, y, r, g, b, a), .beginShadow(radius2, x2, y2, r2, g2, b2, a2)):
            return .beginShadow(
                radius: mix(radius, radius2), x: mix(x, x2), y: mix(y, y2),
                red: mix(r, r2), green: mix(g, g2), blue: mix(b, b2), alpha: mix(a, a2))
        case let (.beginOpacity(a), .beginOpacity(b)):
            return .beginOpacity(mix(a, b))
        case let (.beginBlur(a, _), .beginBlur(b, opaque)):
            return .beginBlur(radius: mix(a, b), isOpaque: opaque)
        case let (.beginColorMatrix(a), .beginColorMatrix(b)):
            return .beginColorMatrix(_ColorMatrix(rows: zip(a.rows, b.rows).map { zip($0, $1).map { mix($0, $1) } }))
        case let (.beginTransform(a), .beginTransform(b)):
            return .beginTransform(a.blended(with: b, progress))
        default:
            return other
        }
    }
}
