import SwiftUI

/// Chart display types
enum ChartType: String, CaseIterable, Identifiable {
    case line = "Line"
    case area = "Area"
    case candlestick = "Candlestick"
    case ohlc = "OHLC"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .line: return "chart.xyaxis.line"
        case .area: return "chart.line.uptrend.xyaxis.circle.fill"
        case .candlestick: return "chart.bar.xaxis"
        case .ohlc: return "chart.bar"
        }
    }

    var description: String {
        switch self {
        case .line: return "Simple line chart"
        case .area: return "Filled area chart"
        case .candlestick: return "Japanese candlestick"
        case .ohlc: return "Open-High-Low-Close bars"
        }
    }
}

/// Time range for charts
enum ChartTimeRange: String, CaseIterable, Identifiable {
    case intraday = "1D"
    case week = "1W"
    case month = "1M"
    case threeMonth = "3M"
    case sixMonth = "6M"
    case year = "1Y"
    case fiveYear = "5Y"
    case max = "MAX"

    var id: String { rawValue }

    /// Convert to TimeRange model
    var timeRange: TimeRange {
        switch self {
        case .intraday: return .day1
        case .week: return .week1
        case .month: return .month1
        case .threeMonth: return .month3
        case .sixMonth: return .month6
        case .year: return .year1
        case .fiveYear: return .year5
        case .max: return .max
        }
    }

    /// Appropriate data interval for this range
    var interval: DataInterval {
        switch self {
        case .intraday: return .minute5
        case .week: return .minute15
        case .month: return .hour1
        case .threeMonth, .sixMonth: return .day1
        case .year, .fiveYear, .max: return .day1
        }
    }
}

/// Chart configuration
struct ChartConfiguration: Equatable {
    var chartType: ChartType = .line
    var showVolume: Bool = false
    var showGrid: Bool = true
    var enabledIndicators: Set<IndicatorType> = []

    /// Default configuration
    static let `default` = ChartConfiguration()

    /// Trading view style with indicators
    static let tradingView = ChartConfiguration(
        chartType: .candlestick,
        showVolume: true,
        showGrid: true,
        enabledIndicators: [.sma20, .sma50]
    )
}

/// Chart color scheme
struct ChartColors {
    let positive: Color
    let negative: Color
    let volume: Color
    let grid: Color

    /// Default green/red color scheme
    static let `default` = ChartColors(
        positive: .green,
        negative: .red,
        volume: .blue.opacity(0.3),
        grid: .gray.opacity(0.2)
    )

    /// Alternative blue/orange scheme
    static let alternative = ChartColors(
        positive: .blue,
        negative: .orange,
        volume: .purple.opacity(0.3),
        grid: .gray.opacity(0.2)
    )
}

/// Candlestick data point for OHLC charts
struct CandlestickData: Identifiable {
    let id: UUID
    let date: Date
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Double?

    var isBullish: Bool { close >= open }

    var bodyTop: Double { max(open, close) }
    var bodyBottom: Double { min(open, close) }
    var bodyHeight: Double { abs(close - open) }

    init(date: Date, open: Double, high: Double, low: Double, close: Double, volume: Double? = nil) {
        self.id = UUID()
        self.date = date
        self.open = open
        self.high = high
        self.low = low
        self.close = close
        self.volume = volume
    }

    /// Create from Candle model
    init(from candle: Candle) {
        self.id = candle.id
        self.date = candle.date
        self.open = candle.open
        self.high = candle.high
        self.low = candle.low
        self.close = candle.close
        self.volume = Double(candle.volume)
    }
}

/// Volume data point
struct VolumeData: Identifiable {
    let id: UUID
    let date: Date
    let volume: Double
    let isPositive: Bool

    init(date: Date, volume: Double, isPositive: Bool) {
        self.id = UUID()
        self.date = date
        self.volume = volume
        self.isPositive = isPositive
    }
}

/// Indicator data point for chart overlay
struct IndicatorData: Identifiable {
    let id: UUID
    let date: Date
    let value: Double
    let indicator: IndicatorType

    init(date: Date, value: Double, indicator: IndicatorType) {
        self.id = UUID()
        self.date = date
        self.value = value
        self.indicator = indicator
    }
}
