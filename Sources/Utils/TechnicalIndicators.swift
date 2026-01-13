import Foundation

/// Technical indicator calculations for financial charts
/// All functions are pure and thread-safe
enum TechnicalIndicators {

    // MARK: - Moving Averages

    /// Calculate Simple Moving Average (SMA)
    /// - Parameters:
    ///   - values: Array of price values
    ///   - period: Number of periods for the average
    /// - Returns: Array of SMA values (nil for periods before enough data)
    static func sma(_ values: [Double], period: Int) -> [Double?] {
        guard period > 0, !values.isEmpty else { return [] }

        var result: [Double?] = []

        for i in 0..<values.count {
            if i < period - 1 {
                result.append(nil)
            } else {
                let slice = values[(i - period + 1)...i]
                let sum = slice.reduce(0, +)
                result.append(sum / Double(period))
            }
        }

        return result
    }

    /// Calculate Exponential Moving Average (EMA)
    /// - Parameters:
    ///   - values: Array of price values
    ///   - period: Number of periods for the average
    /// - Returns: Array of EMA values (nil for periods before enough data)
    static func ema(_ values: [Double], period: Int) -> [Double?] {
        guard period > 0, values.count >= period else { return Array(repeating: nil, count: values.count) }

        var result: [Double?] = Array(repeating: nil, count: values.count)
        let multiplier = 2.0 / Double(period + 1)

        // First EMA is the SMA of the first 'period' values
        let firstSMA = values.prefix(period).reduce(0, +) / Double(period)
        result[period - 1] = firstSMA

        var previousEMA = firstSMA

        for i in period..<values.count {
            let currentEMA = (values[i] - previousEMA) * multiplier + previousEMA
            result[i] = currentEMA
            previousEMA = currentEMA
        }

        return result
    }

    // MARK: - Momentum Indicators

    /// Calculate Relative Strength Index (RSI)
    /// - Parameters:
    ///   - values: Array of price values
    ///   - period: Number of periods (typically 14)
    /// - Returns: Array of RSI values (0-100, nil for periods before enough data)
    static func rsi(_ values: [Double], period: Int = 14) -> [Double?] {
        guard period > 0, values.count > period else { return Array(repeating: nil, count: values.count) }

        var result: [Double?] = Array(repeating: nil, count: values.count)

        // Calculate price changes
        var gains: [Double] = []
        var losses: [Double] = []

        for i in 1..<values.count {
            let change = values[i] - values[i - 1]
            gains.append(max(change, 0))
            losses.append(max(-change, 0))
        }

        guard gains.count >= period else { return result }

        // Calculate initial average gain and loss
        var avgGain = gains.prefix(period).reduce(0, +) / Double(period)
        var avgLoss = losses.prefix(period).reduce(0, +) / Double(period)

        // Calculate RSI for each subsequent period
        for i in period..<values.count {
            let rs = avgLoss == 0 ? 100 : avgGain / avgLoss
            let rsi = 100 - (100 / (1 + rs))
            result[i] = rsi

            if i < gains.count {
                // Smooth the averages
                avgGain = (avgGain * Double(period - 1) + gains[i]) / Double(period)
                avgLoss = (avgLoss * Double(period - 1) + losses[i]) / Double(period)
            }
        }

        return result
    }

    // MARK: - Volatility Indicators

    /// Bollinger Bands result
    struct BollingerBands {
        let upper: [Double?]
        let middle: [Double?]
        let lower: [Double?]
    }

    /// Calculate Bollinger Bands
    /// - Parameters:
    ///   - values: Array of price values
    ///   - period: Number of periods (typically 20)
    ///   - stdDev: Number of standard deviations (typically 2)
    /// - Returns: BollingerBands with upper, middle, and lower bands
    static func bollingerBands(_ values: [Double], period: Int = 20, stdDev: Double = 2.0) -> BollingerBands {
        guard period > 0, !values.isEmpty else {
            return BollingerBands(upper: [], middle: [], lower: [])
        }

        let middle = sma(values, period: period)

        var upper: [Double?] = []
        var lower: [Double?] = []

        for i in 0..<values.count {
            if i < period - 1 {
                upper.append(nil)
                lower.append(nil)
            } else {
                let slice = Array(values[(i - period + 1)...i])
                let mean = middle[i]!
                let variance = slice.reduce(0) { $0 + pow($1 - mean, 2) } / Double(period)
                let std = sqrt(variance)

                upper.append(mean + stdDev * std)
                lower.append(mean - stdDev * std)
            }
        }

        return BollingerBands(upper: upper, middle: middle, lower: lower)
    }

    // MARK: - MACD

    /// MACD result
    struct MACDResult {
        let macdLine: [Double?]       // MACD line (fast EMA - slow EMA)
        let signalLine: [Double?]     // Signal line (EMA of MACD line)
        let histogram: [Double?]       // MACD - Signal
    }

    /// Calculate MACD (Moving Average Convergence Divergence)
    /// - Parameters:
    ///   - values: Array of price values
    ///   - fastPeriod: Fast EMA period (typically 12)
    ///   - slowPeriod: Slow EMA period (typically 26)
    ///   - signalPeriod: Signal line period (typically 9)
    /// - Returns: MACDResult with MACD line, signal line, and histogram
    static func macd(_ values: [Double], fastPeriod: Int = 12, slowPeriod: Int = 26, signalPeriod: Int = 9) -> MACDResult {
        guard !values.isEmpty else {
            return MACDResult(macdLine: [], signalLine: [], histogram: [])
        }

        let fastEMA = ema(values, period: fastPeriod)
        let slowEMA = ema(values, period: slowPeriod)

        // Calculate MACD line
        var macdLine: [Double?] = []
        for i in 0..<values.count {
            if let fast = fastEMA[i], let slow = slowEMA[i] {
                macdLine.append(fast - slow)
            } else {
                macdLine.append(nil)
            }
        }

        // Calculate signal line (EMA of MACD line)
        let nonNilMACD = macdLine.compactMap { $0 }
        let signalEMA = ema(nonNilMACD, period: signalPeriod)

        // Map signal back to original indices
        var signalLine: [Double?] = []
        var signalIndex = 0
        for macd in macdLine {
            if macd != nil {
                if signalIndex < signalEMA.count {
                    signalLine.append(signalEMA[signalIndex])
                    signalIndex += 1
                } else {
                    signalLine.append(nil)
                }
            } else {
                signalLine.append(nil)
            }
        }

        // Calculate histogram
        var histogram: [Double?] = []
        for i in 0..<values.count {
            if let macd = macdLine[i], let signal = signalLine[i] {
                histogram.append(macd - signal)
            } else {
                histogram.append(nil)
            }
        }

        return MACDResult(macdLine: macdLine, signalLine: signalLine, histogram: histogram)
    }

    // MARK: - Volume Indicators

    /// Calculate Volume Weighted Average Price (VWAP)
    /// - Parameters:
    ///   - highs: Array of high prices
    ///   - lows: Array of low prices
    ///   - closes: Array of close prices
    ///   - volumes: Array of volumes
    /// - Returns: Array of VWAP values
    static func vwap(highs: [Double], lows: [Double], closes: [Double], volumes: [Double]) -> [Double] {
        guard !closes.isEmpty, closes.count == volumes.count else { return [] }

        var result: [Double] = []
        var cumulativeTPV: Double = 0  // Typical Price * Volume
        var cumulativeVolume: Double = 0

        for i in 0..<closes.count {
            let typicalPrice = (highs[i] + lows[i] + closes[i]) / 3
            cumulativeTPV += typicalPrice * volumes[i]
            cumulativeVolume += volumes[i]

            if cumulativeVolume > 0 {
                result.append(cumulativeTPV / cumulativeVolume)
            } else {
                result.append(typicalPrice)
            }
        }

        return result
    }

    // MARK: - Trend Indicators

    /// Calculate Average True Range (ATR)
    /// - Parameters:
    ///   - highs: Array of high prices
    ///   - lows: Array of low prices
    ///   - closes: Array of close prices
    ///   - period: Number of periods (typically 14)
    /// - Returns: Array of ATR values
    static func atr(highs: [Double], lows: [Double], closes: [Double], period: Int = 14) -> [Double?] {
        guard !closes.isEmpty, closes.count == highs.count, closes.count == lows.count else {
            return []
        }

        var trueRanges: [Double] = []

        for i in 0..<closes.count {
            let highLow = highs[i] - lows[i]
            if i == 0 {
                trueRanges.append(highLow)
            } else {
                let highClose = abs(highs[i] - closes[i - 1])
                let lowClose = abs(lows[i] - closes[i - 1])
                trueRanges.append(max(highLow, highClose, lowClose))
            }
        }

        return sma(trueRanges, period: period)
    }

    // MARK: - Helper Functions

    /// Calculate percentage change between two values
    static func percentChange(from: Double, to: Double) -> Double {
        guard from != 0 else { return 0 }
        return ((to - from) / from) * 100
    }

    /// Calculate returns from a price series
    static func returns(_ values: [Double]) -> [Double] {
        guard values.count > 1 else { return [] }

        var result: [Double] = []
        for i in 1..<values.count {
            let change = (values[i] - values[i - 1]) / values[i - 1]
            result.append(change)
        }
        return result
    }

    /// Calculate standard deviation
    static func standardDeviation(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }

        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count)
        return sqrt(variance)
    }
}

// MARK: - Indicator Display Names

enum IndicatorType: String, CaseIterable, Identifiable {
    case sma20 = "SMA 20"
    case sma50 = "SMA 50"
    case sma200 = "SMA 200"
    case ema12 = "EMA 12"
    case ema26 = "EMA 26"
    case bollingerBands = "Bollinger Bands"
    case rsi = "RSI"
    case macd = "MACD"

    var id: String { rawValue }

    var isOverlay: Bool {
        switch self {
        case .sma20, .sma50, .sma200, .ema12, .ema26, .bollingerBands:
            return true
        case .rsi, .macd:
            return false
        }
    }

    var color: String {
        switch self {
        case .sma20: return "orange"
        case .sma50: return "blue"
        case .sma200: return "purple"
        case .ema12: return "cyan"
        case .ema26: return "yellow"
        case .bollingerBands: return "gray"
        case .rsi: return "purple"
        case .macd: return "blue"
        }
    }
}
