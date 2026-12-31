import Foundation
import Testing
import AtomicAccessibility
@testable import AtomicCore

/// Accessibility through AtomicAccessibility: on macOS Apple's framework, on Windows ours with Apple's names.
@Suite struct AccessibilityAcrossSystemsTests {
    /// Colors and the names the Accessibility framework of macOS gives them, read from it.
    static let colorNames: [(Double, Double, Double, Double, String)] = [
        (1.0, 0.0, 0.0, 1.0, "dark red"),
        (0.0, 0.0, 1.0, 1.0, "dark blue"),
        (0.0, 1.0, 0.0, 1.0, "vibrant green"),
        (1.0, 1.0, 1.0, 1.0, "white"),
        (0.0, 0.0, 0.0, 1.0, "black"),
        (0.5, 0.5, 0.5, 1.0, "gray"),
        (1.0, 0.0, 0.0, 0.0, "transparent"),
        (1.0, 0.0, 0.0, 0.5, "dark red"),
        (1.0, 0.5, 0.0, 1.0, "orange"),
        (0.6, 0.3, 0.1, 1.0, "dark brown"),
        (0.2, 0.4, 0.6, 1.0, "cyan blue"),
        (1.0, 1.0, 0.0, 1.0, "light vibrant yellow"),
        (0.9, 0.9, 0.95, 1.0, "light grayish blue"),
        (0.1, 0.1, 0.1, 1.0, "dark gray"),
        (1.0, 0.8, 0.85, 1.0, "grayish pink red"),
        (0.5, 0.0, 0.5, 1.0, "dark magenta"),
        (0.0, 0.5, 0.5, 1.0, "cyan"),
        (0.3, 0.25, 0.2, 1.0, "dark brown"),
        (0.95, 0.95, 0.4, 1.0, "light yellow"),
        (1.0, 0.1, 0.6, 1.0, "dark magenta pink"),
        (0.4, 0.9, 0.2, 1.0, "green"),
        (0.7, 0.65, 0.6, 1.0, "grayish orange"),
        (0.2, 0.8, 0.9, 1.0, "cyan"),
        (0.5, 0.3, 0.9, 1.0, "purple"),
        (0.99, 0.99, 0.99, 1.0, "light gray"),
        (0.02, 0.02, 0.02, 1.0, "dark gray"),
        (0.9, 0.1, 0.1, 0.3, "dark red"),
        (1.0, 0.2, 0.4, 1.0, "pink red"),
        (0.8, 0.5, 0.6, 1.0, "pink"),
        (0.3, 0.6, 0.3, 1.0, "green"),
        (0.5, 0.95, 0.9, 1.0, "light cyan"),
        (0.25, 0.25, 0.15, 1.0, "dark yellow"),
        (0.4, 0.3, 1.0, 1.0, "purple"),
        (0.7, 0.4, 0.55, 1.0, "magenta pink"),
        (0.2, 0.65, 0.25, 1.0, "green"),
        (0.05, 0.9, 0.15, 1.0, "green"),
        (0.1, 0.95, 0.95, 1.0, "cyan"),
        (0.35, 0.65, 0.2, 1.0, "green"),
        (0.8, 0.8, 0.05, 1.0, "vibrant yellow"),
        (0.8, 0.3, 0.6, 1.0, "magenta pink"),
        (0.25, 0.15, 0.3, 1.0, "dark purple"),
        (0.75, 0.75, 0.4, 1.0, "yellow"),
        (0.45, 0.0, 0.1, 1.0, "dark pink red"),
        (0.4, 0.1, 0.2, 1.0, "dark pink"),
        (0.65, 0.75, 1.0, 1.0, "blue"),
        (0.65, 0.55, 0.9, 1.0, "purple"),
        (0.75, 0.15, 0.4, 1.0, "dark pink"),
        (0.05, 0.65, 0.2, 1.0, "green"),
        (0.45, 0.05, 0.05, 1.0, "dark red"),
        (0.6, 0.6, 0.75, 1.0, "grayish blue"),
        (0.9, 0.5, 0.6, 1.0, "pink red"),
        (0.45, 0.45, 0.35, 1.0, "yellow"),
        (0.4, 0.0, 0.1, 1.0, "dark pink red"),
        (0.5, 0.25, 0.3, 1.0, "dark pink red"),
        (0.3, 0.6, 0.2, 1.0, "green"),
        (0.3, 0.9, 0.55, 1.0, "blue green"),
        (0.05, 0.1, 0.05, 1.0, "dark green"),
        (0.05, 0.6, 0.9, 1.0, "cyan blue"),
        (0.95, 0.7, 0.7, 1.0, "red"),
        (0.75, 0.85, 0.35, 1.0, "yellow green"),
    ]

    @Test func aColorIsNamedAsTheSystemNamesIt() {
        for (red, green, blue, alpha, name) in Self.colorNames {
            #expect(AXNameFromColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)) == name,
                    "\(red) \(green) \(blue) \(alpha)")
        }
    }

    @Test func aTextSaysTheNameOfAColor() {
        let text = Text("\(accessibilityName: Color(red: 0.2, green: 0.4, blue: 0.6))")
        #expect(text.rawString == "cyan blue")
    }

    @Test func aChartIsToldAsItsAxesAndSeries() {
        let point = AXDataPoint(x: "a", y: 2, additionalValues: [.number(3)], label: "first")
        #expect(point.xValue.__category == "a" && point.xValue.__number == 0)
        #expect(point.yValue?.__number == 2 && point.__additionalValues.count == 1 && point.label == "first")
        let numeric = AXDataPoint(x: 1.5)
        #expect(numeric.xValue.__number == 1.5 && numeric.xValue.__category.isEmpty && numeric.yValue == nil)

        let yAxis = AXNumericDataAxisDescriptor(title: "Height", range: 0...10, gridlinePositions: [5],
                                                valueDescriptionProvider: { "\($0) m" })
        #expect(yAxis.range == 0...10 && yAxis.gridlinePositions == [5] && yAxis.scaleType == .linear)
        #expect(yAxis.valueDescriptionProvider(2) == "2.0 m" && yAxis.attributedTitle.string == "Height")
        let xAxis = AXCategoricalDataAxisDescriptor(title: "Kind", categoryOrder: ["a", "b"])
        let series = AXDataSeriesDescriptor(name: "Series", isContinuous: false, dataPoints: [point])
        #expect(series.name == "Series" && series.attributedName.string == "Series")

        let chart = AXChartDescriptor(title: "Chart", summary: "A summary", xAxis: xAxis, yAxis: yAxis, series: [series])
        #expect(chart.title == "Chart" && chart.attributedTitle?.string == "Chart" && chart.summary == "A summary")
        #expect(chart.contentDirection == .leftToRight && chart.contentFrame == .zero && chart.additionalAxes.isEmpty)
        #expect(chart.xAxis.title == "Kind" && chart.yAxis === yAxis && chart.series.count == 1)
        chart.title = "Renamed"
        #expect(chart.attributedTitle?.string == "Renamed")

        let copy = chart.copy() as! AXChartDescriptor
        #expect(copy !== chart && copy.series.first === series && copy.title == "Renamed")
    }

    @Test func customContentIsReadOnDemandUnlessItMatters() {
        let content = AXCustomContent(label: "Price", value: "3 €")
        #expect(content.label == "Price" && content.value == "3 €" && content.attributedLabel.string == "Price")
        #expect(content.importance == .default && AXCustomContent.Importance.high.rawValue == 1)
        content.importance = .high
        #expect((content.copy() as! AXCustomContent).importance == .high)
    }
}
