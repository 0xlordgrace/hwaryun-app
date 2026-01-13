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

    /// In-flight request tracker to prevent duplicate requests
    private struct InFlightRequest {
        let task: Task<Any, Error>
        let key: String
    }

    // MARK: - Cache Storage

    private var quoteCache: [String: CacheEntry<Quote>] = [:]
    private var timeSeriesCache: [String: CacheEntry<TimeSeries>] = [:]
    private var ohlcCache: [String: CacheEntry<OHLCSeries>] = [:]
    private var searchCache: [String: CacheEntry<[SearchResult]>] = [:]

    // MARK: - In-Flight Tracking

    private var inFlightQuotes: [String: Task<Quote, Error>] = [:]
    private var inFlightTimeSeries: [String: Task<TimeSeries, Error>] = [:]
    private var inFlightOHLC: [String: Task<OHLCSeries, Error>] = [:]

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
        fetch: @escaping () async throws -> Quote
    ) async throws -> Quote {
        // Check cache first
        if let entry = quoteCache[symbol], !entry.isExpired {
            return entry.value
        }

        // Check for in-flight request
        if let existingTask = inFlightQuotes[symbol] {
            return try await existingTask.value
        }

        // Create new fetch task
        let task = Task<Quote, Error> {
            let quote = try await fetch()
            await self.cacheQuote(quote)
            return quote
        }

        inFlightQuotes[symbol] = task

        do {
            let result = try await task.value
            inFlightQuotes.removeValue(forKey: symbol)
            return result
        } catch {
            inFlightQuotes.removeValue(forKey: symbol)
            throw error
        }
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
        fetchBatch: @escaping ([String]) async throws -> [Quote]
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
                await cacheQuote(quote)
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
        fetch: @escaping () async throws -> TimeSeries
    ) async throws -> TimeSeries {
        let key = "\(symbol)_\(range.rawValue)"

        // Check cache first
        if let entry = timeSeriesCache[key], !entry.isExpired {
            return entry.value
        }

        // Check for in-flight request
        if let existingTask = inFlightTimeSeries[key] {
            return try await existingTask.value
        }

        // Create new fetch task
        let task = Task<TimeSeries, Error> {
            let series = try await fetch()
            await self.cacheTimeSeries(series, key: key)
            return series
        }

        inFlightTimeSeries[key] = task

        do {
            let result = try await task.value
            inFlightTimeSeries.removeValue(forKey: key)
            return result
        } catch {
            inFlightTimeSeries.removeValue(forKey: key)
            throw error
        }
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
        fetch: @escaping () async throws -> OHLCSeries
    ) async throws -> OHLCSeries {
        let key = "\(symbol)_\(range.rawValue)_ohlc"

        // Check cache first
        if let entry = ohlcCache[key], !entry.isExpired {
            return entry.value
        }

        // Check for in-flight request
        if let existingTask = inFlightOHLC[key] {
            return try await existingTask.value
        }

        // Create new fetch task
        let task = Task<OHLCSeries, Error> {
            let series = try await fetch()
            await self.cacheOHLC(series, key: key)
            return series
        }

        inFlightOHLC[key] = task

        do {
            let result = try await task.value
            inFlightOHLC.removeValue(forKey: key)
            return result
        } catch {
            inFlightOHLC.removeValue(forKey: key)
            throw error
        }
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
        fetch: @escaping () async throws -> [SearchResult]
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
            searchCount: searchCache.count,
            inFlightQuotes: inFlightQuotes.count,
            inFlightTimeSeries: inFlightTimeSeries.count,
            inFlightOHLC: inFlightOHLC.count
        )
    }
}

/// Cache statistics
struct CacheStatistics {
    let quoteCount: Int
    let timeSeriesCount: Int
    let ohlcCount: Int
    let searchCount: Int
    let inFlightQuotes: Int
    let inFlightTimeSeries: Int
    let inFlightOHLC: Int

    var totalCached: Int {
        quoteCount + timeSeriesCount + ohlcCount + searchCount
    }

    var totalInFlight: Int {
        inFlightQuotes + inFlightTimeSeries + inFlightOHLC
    }
}

// MARK: - Cache-Enabled API Extensions

extension YahooFinanceClient {
    /// Fetch quote with caching
    func fetchQuoteCached(symbol: String) async throws -> Quote {
        try await CacheManager.shared.getQuote(symbol: symbol) {
            try await self.fetchQuote(symbol: symbol)
        }
    }

    /// Fetch history with caching
    func fetchHistoryCached(symbol: String, range: TimeRange) async throws -> TimeSeries {
        try await CacheManager.shared.getTimeSeries(symbol: symbol, range: range) {
            try await self.fetchHistory(symbol: symbol, range: range)
        }
    }

    /// Fetch OHLC with caching
    func fetchOHLCCached(symbol: String, range: TimeRange) async throws -> OHLCSeries {
        try await CacheManager.shared.getOHLC(symbol: symbol, range: range) {
            try await self.fetchOHLC(symbol: symbol, range: range)
        }
    }

    /// Search with caching
    func searchSymbolsCached(query: String) async throws -> [SearchResult] {
        try await CacheManager.shared.getSearchResults(query: query) {
            try await self.searchSymbols(query: query)
        }
    }
}

extension CoinGeckoClient {
    /// Fetch price history with caching
    func fetchPriceHistoryCached(symbol: String, days: Int) async throws -> TimeSeries {
        let range = TimeRange.allCases.first { $0.coinGeckoDays == days } ?? .month1
        return try await CacheManager.shared.getTimeSeries(symbol: symbol, range: range) {
            try await self.fetchPriceHistory(symbol: symbol, days: days)
        }
    }
}
