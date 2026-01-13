import Foundation

/// In-memory cache manager with TTL support
actor CacheManager {
    /// Shared instance
    static let shared = CacheManager()

    /// Cache entry with expiration
    private struct CacheEntry<T> {
        let value: T
        let expiresAt: Date

        var isExpired: Bool {
            Date() > expiresAt
        }
    }

    // MARK: - Cache Storage

    private var quoteCache: [String: CacheEntry<Quote>] = [:]
    private var timeSeriesCache: [String: CacheEntry<TimeSeries>] = [:]
    private var ohlcCache: [String: CacheEntry<OHLCSeries>] = [:]
    private var searchCache: [String: CacheEntry<[SearchResult]>] = [:]

    // MARK: - TTL Configuration

    /// TTL for quote cache (15 seconds)
    private let quoteTTL: TimeInterval = 15

    /// TTL for historical data cache (5 minutes)
    private let historicalTTL: TimeInterval = 300

    /// TTL for search results (10 minutes)
    private let searchTTL: TimeInterval = 600

    // MARK: - Quote Cache

    /// Get cached quote or fetch with provided closure
    func getQuote(
        symbol: String,
        fetch: @Sendable @escaping () async throws -> Quote
    ) async throws -> Quote {
        // Check cache first
        if let entry = quoteCache[symbol], !entry.isExpired {
            return entry.value
        }

        // Fetch and cache
        let quote = try await fetch()
        cacheQuote(quote)
        return quote
    }

    /// Cache a quote
    private func cacheQuote(_ quote: Quote) {
        let entry = CacheEntry(
            value: quote,
            expiresAt: Date().addingTimeInterval(quoteTTL)
        )
        quoteCache[quote.symbol] = entry
    }

    /// Get multiple quotes with caching
    func getQuotes(
        symbols: [String],
        fetchBatch: @Sendable @escaping ([String]) async throws -> [Quote]
    ) async throws -> [Quote] {
        var results: [Quote] = []
        var symbolsToFetch: [String] = []

        // Check cache for each symbol
        for symbol in symbols {
            if let entry = quoteCache[symbol], !entry.isExpired {
                results.append(entry.value)
            } else {
                symbolsToFetch.append(symbol)
            }
        }

        // Fetch missing quotes
        if !symbolsToFetch.isEmpty {
            let fetched = try await fetchBatch(symbolsToFetch)
            for quote in fetched {
                cacheQuote(quote)
                results.append(quote)
            }
        }

        return results
    }

    // MARK: - TimeSeries Cache

    /// Get cached time series or fetch with provided closure
    func getTimeSeries(
        symbol: String,
        range: TimeRange,
        fetch: @Sendable @escaping () async throws -> TimeSeries
    ) async throws -> TimeSeries {
        let key = "\(symbol)_\(range.rawValue)"

        // Check cache first
        if let entry = timeSeriesCache[key], !entry.isExpired {
            return entry.value
        }

        // Fetch and cache
        let series = try await fetch()
        cacheTimeSeries(series, key: key)
        return series
    }

    /// Cache time series data
    private func cacheTimeSeries(_ series: TimeSeries, key: String) {
        let entry = CacheEntry(
            value: series,
            expiresAt: Date().addingTimeInterval(historicalTTL)
        )
        timeSeriesCache[key] = entry
    }

    // MARK: - OHLC Cache

    /// Get cached OHLC data or fetch with provided closure
    func getOHLC(
        symbol: String,
        range: TimeRange,
        fetch: @Sendable @escaping () async throws -> OHLCSeries
    ) async throws -> OHLCSeries {
        let key = "\(symbol)_\(range.rawValue)_ohlc"

        // Check cache first
        if let entry = ohlcCache[key], !entry.isExpired {
            return entry.value
        }

        // Fetch and cache
        let series = try await fetch()
        cacheOHLC(series, key: key)
        return series
    }

    /// Cache OHLC data
    private func cacheOHLC(_ series: OHLCSeries, key: String) {
        let entry = CacheEntry(
            value: series,
            expiresAt: Date().addingTimeInterval(historicalTTL)
        )
        ohlcCache[key] = entry
    }

    // MARK: - Search Cache

    /// Get cached search results or fetch with provided closure
    func getSearchResults(
        query: String,
        fetch: @Sendable @escaping () async throws -> [SearchResult]
    ) async throws -> [SearchResult] {
        let key = query.lowercased()

        // Check cache first
        if let entry = searchCache[key], !entry.isExpired {
            return entry.value
        }

        // Fetch and cache
        let results = try await fetch()
        let entry = CacheEntry(
            value: results,
            expiresAt: Date().addingTimeInterval(searchTTL)
        )
        searchCache[key] = entry

        return results
    }

    // MARK: - Cache Management

    /// Clear all caches
    func clearAll() {
        quoteCache.removeAll()
        timeSeriesCache.removeAll()
        ohlcCache.removeAll()
        searchCache.removeAll()
    }

    /// Clear expired entries
    func purgeExpired() {
        quoteCache = quoteCache.filter { !$0.value.isExpired }
        timeSeriesCache = timeSeriesCache.filter { !$0.value.isExpired }
        ohlcCache = ohlcCache.filter { !$0.value.isExpired }
        searchCache = searchCache.filter { !$0.value.isExpired }
    }

    /// Invalidate cache for a specific symbol
    func invalidate(symbol: String) {
        quoteCache.removeValue(forKey: symbol)

        // Remove all time series and OHLC entries for this symbol
        timeSeriesCache = timeSeriesCache.filter { !$0.key.hasPrefix(symbol + "_") }
        ohlcCache = ohlcCache.filter { !$0.key.hasPrefix(symbol + "_") }
    }

    /// Get cache statistics
    func statistics() -> CacheStatistics {
        CacheStatistics(
            quoteCount: quoteCache.count,
            timeSeriesCount: timeSeriesCache.count,
            ohlcCount: ohlcCache.count,
            searchCount: searchCache.count
        )
    }
}

/// Cache statistics
struct CacheStatistics: Sendable {
    let quoteCount: Int
    let timeSeriesCount: Int
    let ohlcCount: Int
    let searchCount: Int

    var totalCached: Int {
        quoteCount + timeSeriesCount + ohlcCount + searchCount
    }
}

// MARK: - Cache-Enabled API Extensions

extension YahooFinanceClient {
    /// Fetch quote with caching
    func fetchQuoteCached(symbol: String) async throws -> Quote {
        let symbolCopy = symbol
        return try await CacheManager.shared.getQuote(symbol: symbolCopy) { [self] in
            try await self.fetchQuote(symbol: symbolCopy)
        }
    }

    /// Fetch history with caching
    func fetchHistoryCached(symbol: String, range: TimeRange) async throws -> TimeSeries {
        let symbolCopy = symbol
        let rangeCopy = range
        return try await CacheManager.shared.getTimeSeries(symbol: symbolCopy, range: rangeCopy) { [self] in
            try await self.fetchHistory(symbol: symbolCopy, range: rangeCopy)
        }
    }

    /// Fetch OHLC with caching
    func fetchOHLCCached(symbol: String, range: TimeRange) async throws -> OHLCSeries {
        let symbolCopy = symbol
        let rangeCopy = range
        return try await CacheManager.shared.getOHLC(symbol: symbolCopy, range: rangeCopy) { [self] in
            try await self.fetchOHLC(symbol: symbolCopy, range: rangeCopy)
        }
    }

    /// Search with caching
    func searchSymbolsCached(query: String) async throws -> [SearchResult] {
        let queryCopy = query
        return try await CacheManager.shared.getSearchResults(query: queryCopy) { [self] in
            try await self.searchSymbols(query: queryCopy)
        }
    }
}

extension CoinGeckoClient {
    /// Fetch price history with caching
    func fetchPriceHistoryCached(symbol: String, days: Int) async throws -> TimeSeries {
        let symbolCopy = symbol
        let daysCopy = days
        let range = TimeRange.allCases.first { $0.coinGeckoDays == daysCopy } ?? .month1
        return try await CacheManager.shared.getTimeSeries(symbol: symbolCopy, range: range) { [self] in
            try await self.fetchPriceHistory(symbol: symbolCopy, days: daysCopy)
        }
    }
}
