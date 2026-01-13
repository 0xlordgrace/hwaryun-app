import Foundation

/// Time series data for charts
struct TimeSeries: Identifiable, Sendable {
    let id: String
    let name: String
    let timestamps: [Date]
    let values: [Double]

    init(name: String, timestamps: [Date], values: [Double]) {
        self.id = name
        self.name = name
        self.timestamps = timestamps
        self.values = values
    }

    /// Number of data points
    var count: Int { values.count }

    /// Whether the series has data
    var isEmpty: Bool { values.isEmpty }

    /// Get the latest value
    var latestValue: Double? { values.last }

    /// Get the latest timestamp
    var latestTimestamp: Date? { timestamps.last }

    /// Calculate overall change from first to last value
    var overallChange: Double? {
        guard let first = values.first, let last = values.last, first != 0 else {
            return nil
        }
        return ((last - first) / first) * 100
    }

    /// Get min value in the series
    var minValue: Double? { values.min() }

    /// Get max value in the series
    var maxValue: Double? { values.max() }

    /// Create data points for charting
    var dataPoints: [DataPoint] {
        zip(timestamps, values).map { DataPoint(date: $0, value: $1) }
    }
}

/// A single data point for charts
struct DataPoint: Identifiable, Sendable {
    let id = UUID()
    let date: Date
    let value: Double
}

/// OHLCV candlestick data
struct Candle: Identifiable, Sendable {
    let id = UUID()
    let date: Date
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Int64

    /// Whether the candle is bullish (close >= open)
    var isBullish: Bool { close >= open }

    /// Body top (max of open/close)
    var bodyTop: Double { max(open, close) }

    /// Body bottom (min of open/close)
    var bodyBottom: Double { min(open, close) }
}

/// OHLC time series data for candlestick/OHLC charts
struct OHLCSeries: Identifiable, Sendable {
    let id: String
    let name: String
    let candles: [Candle]

    init(name: String, candles: [Candle]) {
        self.id = name
        self.name = name
        self.candles = candles
    }

    var count: Int { candles.count }
    var isEmpty: Bool { candles.isEmpty }

    var latestCandle: Candle? { candles.last }

    /// Get close prices for indicator calculations
    var closePrices: [Double] { candles.map { $0.close } }

    /// Get high prices
    var highPrices: [Double] { candles.map { $0.high } }

    /// Get low prices
    var lowPrices: [Double] { candles.map { $0.low } }

    /// Get volumes
    var volumes: [Double] { candles.map { Double($0.volume) } }

    /// Convert to simple TimeSeries (close prices only)
    var asTimeSeries: TimeSeries {
        TimeSeries(
            name: name,
            timestamps: candles.map { $0.date },
            values: candles.map { $0.close }
        )
    }

    /// Overall change from first to last close
    var overallChange: Double? {
        guard let first = candles.first?.close, let last = candles.last?.close, first != 0 else {
            return nil
        }
        return ((last - first) / first) * 100
    }

    /// Min low in series
    var minLow: Double? { candles.map { $0.low }.min() }

    /// Max high in series
    var maxHigh: Double? { candles.map { $0.high }.max() }
}

/// Time range for historical data requests
enum TimeRange: String, CaseIterable, Sendable, Identifiable {
    var id: String { rawValue }
    case day1 = "1D"
    case week1 = "1W"
    case month1 = "1M"
    case month3 = "3M"
    case month6 = "6M"
    case year1 = "1Y"
    case year5 = "5Y"
    case max = "MAX"

    /// Convert to API parameter for Yahoo Finance
    var yahooRange: String {
        switch self {
        case .day1: return "1d"
        case .week1: return "5d"
        case .month1: return "1mo"
        case .month3: return "3mo"
        case .month6: return "6mo"
        case .year1: return "1y"
        case .year5: return "5y"
        case .max: return "max"
        }
    }

    /// Convert to days for CoinGecko
    var coinGeckoDays: Int {
        switch self {
        case .day1: return 1
        case .week1: return 7
        case .month1: return 30
        case .month3: return 90
        case .month6: return 180
        case .year1: return 365
        case .year5: return 1825
        case .max: return 3650
        }
    }
}

/// Data interval for historical data
enum DataInterval: String, Sendable {
    case minute1 = "1m"
    case minute5 = "5m"
    case minute15 = "15m"
    case hour1 = "1h"
    case day1 = "1d"
    case week1 = "1wk"
    case month1 = "1mo"
}
