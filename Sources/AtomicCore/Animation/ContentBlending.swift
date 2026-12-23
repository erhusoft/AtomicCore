extension DisplayListContent {
    typealias ColorParts = (Double, Double, Double, Double)

    /// The color `progress` of the way between two. They are mixed as the eye sees them, and count by how much they cover.
    static func mixed(_ from: ColorParts, _ to: ColorParts, _ progress: Double) -> ColorParts {
        guard (from.0, from.1, from.2) != (to.0, to.1, to.2) else {
            return (to.0, to.1, to.2, from.3 + (to.3 - from.3) * progress)
        }
        let color = Color(red: from.0, green: from.1, blue: from.2, opacity: from.3)
            .blended(with: Color(red: to.0, green: to.1, blue: to.2, opacity: to.3), by: progress, in: .perceptual)
        return (color.red, color.green, color.blue, color.opacity)
    }

    /// The content `progress` of the way to `other`: numbers and colors are mixed. Contents that differ in anything
    /// else, such as their kind or their text, cannot be mixed, and `other` is returned.
    func blended(with other: DisplayListContent, _ progress: Double) -> DisplayListContent {
        func mix(_ from: Double, _ to: Double) -> Double {
            from + (to - from) * progress
        }
        func mix(_ from: ColorParts, _ to: ColorParts) -> ColorParts { Self.mixed(from, to, progress) }
        func mix(_ from: [Gradient.Stop], _ to: [Gradient.Stop]) -> [Gradient.Stop] {
            zip(from, to).map { from, to in
                let (one, other) = (from.color.resolved(isDark: false), to.color.resolved(isDark: false))
                let color = mix((one.red, one.green, one.blue, one.opacity), (other.red, other.green, other.blue, other.opacity))
                return Gradient.Stop(color: Color(red: color.0, green: color.1, blue: color.2, opacity: color.3),
                                     location: mix(from.location, to.location))
            }
        }
        switch (self, other) {
        case let (.fillRect(r, g, b, a), .fillRect(r2, g2, b2, a2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .fillRect(colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3)
        case let (.ellipse(r, g, b, a), .ellipse(r2, g2, b2, a2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .ellipse(colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3)
        case let (.capsule(r, g, b, a), .capsule(r2, g2, b2, a2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .capsule(colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3)
        case let (.roundedRect(c, r, g, b, a), .roundedRect(c2, r2, g2, b2, a2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .roundedRect(
                cornerRadius: mix(c, c2),
                colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3)
        case let (.strokeRect(r, g, b, a, w), .strokeRect(r2, g2, b2, a2, w2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .strokeRect(
                colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
                lineWidth: mix(w, w2))
        case let (.strokeEllipse(r, g, b, a, w), .strokeEllipse(r2, g2, b2, a2, w2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .strokeEllipse(
                colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
                lineWidth: mix(w, w2))
        case let (.strokeRoundedRect(c, r, g, b, a, w), .strokeRoundedRect(c2, r2, g2, b2, a2, w2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .strokeRoundedRect(
                cornerRadius: mix(c, c2),
                colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3,
                lineWidth: mix(w, w2))
        case let (.text(s, f, size, bold, italic, r, g, b, a), .text(s2, f2, size2, bold2, italic2, r2, g2, b2, a2))
            where s == s2 && f == f2 && bold == bold2 && italic == italic2:
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .text(
                string: s2, fontName: f2, fontSize: mix(size, size2), isBold: bold2, isItalic: italic2,
                colorRed: color.0, colorGreen: color.1, colorBlue: color.2, colorAlpha: color.3)
        case let (.symbol(n, p, r, g, b, a, _), .symbol(n2, p2, r2, g2, b2, a2, mode)) where n == n2:
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .symbol(
                name: n2, pointSize: mix(p, p2),
                red: color.0, green: color.1, blue: color.2, alpha: color.3, mode: mode)
        case let (.path(_, r, g, b, a, isStroke, w, elements), .path(description, r2, g2, b2, a2, isStroke2, w2, elements2))
            where isStroke == isStroke2 && elements == elements2:
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .path(description: description, colorRed: color.0, colorGreen: color.1, colorBlue: color.2,
                         colorAlpha: color.3, isStroke: isStroke2, lineWidth: mix(w, w2), elements: elements2)
        case let (.linearGradient(x, y, x1, y1, _, stops), .linearGradient(x2, y2, x3, y3, count, stops2))
            where stops.count == stops2.count:
            return .linearGradient(startX: mix(x, x2), startY: mix(y, y2), endX: mix(x1, x3), endY: mix(y1, y3),
                                   stopCount: count, stops: mix(stops, stops2))
        case let (.radialGradient(x, y, start, end, scale, stops), .radialGradient(x2, y2, start2, end2, scale2, stops2))
            where stops.count == stops2.count:
            return .radialGradient(
                centerX: mix(x, x2), centerY: mix(y, y2), startRadius: mix(start, start2), endRadius: mix(end, end2),
                heightScale: mix(scale, scale2), stops: mix(stops, stops2))
        case let (.conicGradient(x, y, angle, stops), .conicGradient(x2, y2, angle2, stops2)) where stops.count == stops2.count:
            return .conicGradient(centerX: mix(x, x2), centerY: mix(y, y2), angle: mix(angle, angle2), stops: mix(stops, stops2))
        case let (.beginClip(c, e, p, rule, aa), .beginClip(c2, e2, p2, rule2, aa2))
            where e == e2 && p == p2 && rule == rule2 && aa == aa2:
            return .beginClip(cornerRadius: mix(c, c2), isEllipse: e2, elements: p2, isEOFilled: rule2, antialiased: aa2)
        case let (.beginShadow(radius, x, y, r, g, b, a), .beginShadow(radius2, x2, y2, r2, g2, b2, a2)):
            let color = mix((r, g, b, a), (r2, g2, b2, a2))
            return .beginShadow(
                radius: mix(radius, radius2), x: mix(x, x2), y: mix(y, y2),
                red: color.0, green: color.1, blue: color.2, alpha: color.3)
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
