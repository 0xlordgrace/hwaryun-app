import Foundation

/// Data provider source
enum DataProvider: String, Codable, Sendable {
    case yahoo = "Yahoo"
    case coinGecko = "CoinGecko"
    case coinbase = "Coinbase"
    case kraken = "Kraken"
    case fred = "FRED"
}

/// Asset class type
enum AssetClass: String, Codable, Sendable {
    case equity = "Equity"
    case index = "Index"
    case etf = "ETF"
    case crypto = "Crypto"
    case bond = "Bond"
    case commodity = "Commodity"
}

/// A price quote for an asset
struct Quote: Identifiable, Codable, Sendable {
    var id: String { symbol }

    let symbol: String
    let name: String?
    let price: Double
    let change: Double
    let changePercent: Double
    let volume: Int64?
    let marketCap: Double?
    let high24h: Double?
    let low24h: Double?
    let open: Double?
    let previousClose: Double?
    let updatedAt: Date
    let source: DataProvider

    /// Whether the price change is positive
    var isPositive: Bool { change >= 0 }

    /// Formatted price string
    var formattedPrice: String {
        formatPrice(price)
    }

    /// Formatted change string with sign
    var formattedChange: String {
        let sign = change >= 0 ? "+" : ""
        return "\(sign)\(formatPrice(change))"
    }

    /// Formatted change percent string
    var formattedChangePercent: String {
        let sign = changePercent >= 0 ? "+" : ""
        return String(format: "%@%.2f%%", sign, changePercent)
    }

    /// Format price based on magnitude
    private func formatPrice(_ value: Double) -> String {
        if abs(value) >= 1000 {
            return String(format: "%.2f", value)
        } else if abs(value) >= 1 {
            return String(format: "%.2f", value)
        } else if abs(value) >= 0.01 {
            return String(format: "%.4f", value)
        } else {
            return String(format: "%.6f", value)
        }
    }
}

/// Real-time tick from WebSocket
struct CryptoTick: Sendable {
    let symbol: String
    let price: Double
    let change24h: Double
    let high24h: Double
    let low24h: Double
    let volume24h: Double
    let timestamp: Date

    init(symbol: String, price: Double, change24h: Double = 0, high24h: Double = 0, low24h: Double = 0, volume24h: Double = 0, timestamp: Date = .now) {
        self.symbol = symbol
        self.price = price
        self.change24h = change24h
        self.high24h = high24h
        self.low24h = low24h
        self.volume24h = volume24h
        self.timestamp = timestamp
    }
}
