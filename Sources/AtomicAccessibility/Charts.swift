#if !canImport(Accessibility)
// Foundation on Windows has a CGRect of its own; the chart's is that of AtomicGraphics, as the rest of the frame.
import struct AtomicGraphics.CGRect
import Foundation

// A chart told to assistive technologies as data, which they can read point by point (`Accessibility.AXChartDescriptor`
// and its parts). Copies are shallow, as Apple's are: a copied chart keeps the same series and axes.

/// An axis of a chart (`Accessibility.AXDataAxisDescriptor`).
public protocol AXDataAxisDescriptor: NSCopying, AnyObject {
    var title: String { get set }
    var attributedTitle: NSAttributedString { get set }
}

/// An axis of numbers (`Accessibility.AXNumericDataAxisDescriptor`).
public final class AXNumericDataAxisDescriptor: NSObject, AXDataAxisDescriptor {
    /// How the numbers are spaced along the axis.
    public enum ScaleType: Int, Sendable {
        case linear = 0, log10, ln
    }

    public var attributedTitle: NSAttributedString
    public var scaleType: ScaleType = .linear
    public var __lowerBound: Double
    public var __upperBound: Double
    /// Says a value of the axis in words, as "20 meters".
    public var valueDescriptionProvider: (Double) -> String
    public var gridlinePositions: [Double]

    public var title: String {
        get { attributedTitle.string }
        set { attributedTitle = NSAttributedString(string: newValue) }
    }

    public var range: ClosedRange<Double> {
        get { __lowerBound...__upperBound }
        set(newRange) { (__lowerBound, __upperBound) = (newRange.lowerBound, newRange.upperBound) }
    }

    public init(attributedTitle: NSAttributedString, range: ClosedRange<Double>, gridlinePositions: [Double],
                valueDescriptionProvider: @escaping (Double) -> String) {
        self.attributedTitle = attributedTitle
        __lowerBound = range.lowerBound
        __upperBound = range.upperBound
        self.gridlinePositions = gridlinePositions
        self.valueDescriptionProvider = valueDescriptionProvider
    }

    public convenience init(title: String, range: ClosedRange<Double>, gridlinePositions: [Double],
                            valueDescriptionProvider: @escaping (Double) -> String) {
        self.init(attributedTitle: NSAttributedString(string: title), range: range, gridlinePositions: gridlinePositions,
                  valueDescriptionProvider: valueDescriptionProvider)
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXNumericDataAxisDescriptor(attributedTitle: attributedTitle, range: range,
                                               gridlinePositions: gridlinePositions,
                                               valueDescriptionProvider: valueDescriptionProvider)
        copy.scaleType = scaleType
        return copy
    }
}

/// An axis of categories, in the order they are shown (`Accessibility.AXCategoricalDataAxisDescriptor`).
public final class AXCategoricalDataAxisDescriptor: NSObject, AXDataAxisDescriptor {
    public var attributedTitle: NSAttributedString
    public var categoryOrder: [String]

    public var title: String {
        get { attributedTitle.string }
        set { attributedTitle = NSAttributedString(string: newValue) }
    }

    public init(attributedTitle: NSAttributedString, categoryOrder: [String]) {
        self.attributedTitle = attributedTitle
        self.categoryOrder = categoryOrder
    }

    public convenience init(title: String, categoryOrder: [String]) {
        self.init(attributedTitle: NSAttributedString(string: title), categoryOrder: categoryOrder)
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        AXCategoricalDataAxisDescriptor(attributedTitle: attributedTitle, categoryOrder: categoryOrder)
    }
}

/// A value of a point along one axis: a number or a category (`Accessibility.AXDataPointValue`).
public final class AXDataPointValue: NSObject, NSCopying {
    /// The number; 0 for a category.
    public var __number: Double
    /// The category; empty for a number.
    public var __category: String

    public init(__number number: Double) {
        __number = number
        __category = ""
    }

    public init(__category category: String) {
        __number = 0
        __category = category
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXDataPointValue(__number: __number)
        copy.__category = __category
        return copy
    }
}

/// A point of a chart (`Accessibility.AXDataPoint`).
public final class AXDataPoint: NSObject, NSCopying {
    /// A value of a point along an axis.
    public enum Value {
        case number(Double)
        case category(String)

        var pointValue: AXDataPointValue {
            switch self {
            case .number(let number): AXDataPointValue(__number: number)
            case .category(let category): AXDataPointValue(__category: category)
            }
        }
    }

    public var xValue: AXDataPointValue
    public var yValue: AXDataPointValue?
    public var __additionalValues: [AXDataPointValue]
    public var attributedLabel: NSAttributedString?

    public var label: String? {
        get { attributedLabel?.string }
        set { attributedLabel = newValue.map { NSAttributedString(string: $0) } }
    }

    public init(__x xValue: AXDataPointValue, y yValue: AXDataPointValue?, additionalValues: [AXDataPointValue]?,
                label: String?) {
        self.xValue = xValue
        self.yValue = yValue
        __additionalValues = additionalValues ?? []
        attributedLabel = label.map { NSAttributedString(string: $0) }
    }

    public convenience init(x: Double, y: Double? = nil, additionalValues: [Value] = [], label: String? = nil) {
        self.init(__x: AXDataPointValue(__number: x), y: y.map { AXDataPointValue(__number: $0) },
                  additionalValues: additionalValues.map(\.pointValue), label: label)
    }

    public convenience init(x: String, y: Double? = nil, additionalValues: [Value] = [], label: String? = nil) {
        self.init(__x: AXDataPointValue(__category: x), y: y.map { AXDataPointValue(__number: $0) },
                  additionalValues: additionalValues.map(\.pointValue), label: label)
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXDataPoint(__x: xValue, y: yValue, additionalValues: __additionalValues, label: nil)
        copy.attributedLabel = attributedLabel
        return copy
    }
}

/// A series of points of a chart (`Accessibility.AXDataSeriesDescriptor`).
public final class AXDataSeriesDescriptor: NSObject, NSCopying {
    public var attributedName: NSAttributedString
    /// Whether the points are samples of a line, rather than apart.
    public var isContinuous: Bool
    public var dataPoints: [AXDataPoint]

    public var name: String? {
        get { attributedName.string }
        set { attributedName = NSAttributedString(string: newValue ?? "") }
    }

    public init(attributedName: NSAttributedString, isContinuous: Bool, dataPoints: [AXDataPoint]) {
        self.attributedName = attributedName
        self.isContinuous = isContinuous
        self.dataPoints = dataPoints
    }

    public convenience init(name: String, isContinuous: Bool, dataPoints: [AXDataPoint]) {
        self.init(attributedName: NSAttributedString(string: name), isContinuous: isContinuous, dataPoints: dataPoints)
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        AXDataSeriesDescriptor(attributedName: attributedName, isContinuous: isContinuous, dataPoints: dataPoints)
    }
}

/// A chart, told as its axes and its series of points (`Accessibility.AXChartDescriptor`).
public final class AXChartDescriptor: NSObject, NSCopying {
    /// Which way the chart is read.
    public enum ContentDirection: Int, Sendable {
        case leftToRight = 0, rightToLeft, topToBottom, bottomToTop, radialClockwise, radialCounterClockwise
    }

    public var attributedTitle: NSAttributedString?
    public var summary: String?
    public var contentDirection: ContentDirection = .leftToRight
    /// Where the points are drawn, in the chart's view.
    public var contentFrame: CGRect = .zero
    public var series: [AXDataSeriesDescriptor]
    public var xAxis: any AXDataAxisDescriptor
    public var yAxis: AXNumericDataAxisDescriptor?
    public var additionalAxes: [any AXDataAxisDescriptor]

    public var title: String? {
        get { attributedTitle?.string }
        set { attributedTitle = newValue.map { NSAttributedString(string: $0) } }
    }

    public init(attributedTitle: NSAttributedString? = nil, summary: String? = nil, xAxis: any AXDataAxisDescriptor,
                yAxis: AXNumericDataAxisDescriptor? = nil, additionalAxes: [any AXDataAxisDescriptor] = [],
                series: [AXDataSeriesDescriptor]) {
        self.attributedTitle = attributedTitle
        self.summary = summary
        self.xAxis = xAxis
        self.yAxis = yAxis
        self.additionalAxes = additionalAxes
        self.series = series
    }

    public convenience init(title: String? = nil, summary: String? = nil, xAxis: any AXDataAxisDescriptor,
                            yAxis: AXNumericDataAxisDescriptor? = nil, additionalAxes: [any AXDataAxisDescriptor] = [],
                            series: [AXDataSeriesDescriptor]) {
        self.init(attributedTitle: title.map { NSAttributedString(string: $0) }, summary: summary, xAxis: xAxis,
                  yAxis: yAxis, additionalAxes: additionalAxes, series: series)
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXChartDescriptor(attributedTitle: attributedTitle, summary: summary, xAxis: xAxis, yAxis: yAxis,
                                     additionalAxes: additionalAxes, series: series)
        copy.contentDirection = contentDirection
        copy.contentFrame = contentFrame
        return copy
    }
}
#endif
