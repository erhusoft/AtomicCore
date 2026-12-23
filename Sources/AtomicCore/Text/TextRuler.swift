/// Measures the text of a view, which is measured again each time the room it has changes.
final class TextRuler {
    private let text: Text
    private let measurer: any PlatformTextMeasurer
    private let scale: Double
    private lazy var prepared = measurer.prepared(text)

    init(_ text: Text, measurer: any PlatformTextMeasurer, scale: Double) {
        self.text = text
        self.measurer = measurer
        self.scale = scale
    }

    func size(_ proposal: ProposedLayoutSize) -> LayoutSize {
        if proposal.width == 0, proposal.height == 0 { return .zero }
        guard let prepared, text.paragraph.reservedLines == nil else {
            return text.sizeThatFits(proposal: proposal, measurer: measurer, scale: scale)
        }
        return Text.wholePixels(prepared.size(proposal: proposal), scale: scale)
    }

    func baselines(in size: LayoutSize) -> (first: Double, last: Double) {
        prepared?.baselines(in: size) ?? TextBaselines.of(text, size: size, measurer: measurer)
    }

    var spacing: TextSpacing? { prepared.map(\.spacing) ?? measurer.spacing(of: text) }

    /// Where the middle of the capital letters of the first line is.
    func capitalCenter(in size: LayoutSize) -> Double {
        guard let height = measurer.capHeight(of: text.resolvedFont) else { return size.height / 2 }
        return baselines(in: size).first - height / 2
    }
}
