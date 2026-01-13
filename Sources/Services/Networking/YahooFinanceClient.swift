import Foundation

/// Yahoo Finance API client
/// Uses v8 chart endpoint (v7 quote endpoint requires authentication as of Sept 2024)
actor YahooFinanceClient {
    private let session: URLSession
    private let baseURL = "https://query2.finance.yahoo.com"

    /// Retry configuration
    private let maxRetries = 3
    private let baseDelay: TimeInterval = 1.0
    private let maxDelay: TimeInterval = 30.0

    /// Symbol mappings for common aliases
    private let symbolMappings: [String: String] = [
        "^SPX": "^GSPC",
        "SPX": "^GSPC",
        "VIX": "^VIX",
        "DXY": "DX-Y.NYB",
        "TNX": "^TNX",
        "TYX": "^TYX",
    ]

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Perform a request with exponential backoff retry
    private func performWithRetry<T>(_ operation: () async throws -> T) async throws -> T {
        var lastError: Error?

        for attempt in 0..<maxRetries {
            do {
                return try await operation()
            } catch let error as NetworkError {
                lastError = error

                // Don't retry for non-retryable errors
                switch error {
                case .symbolNotFound, .invalidURL, .decodingFailed:
                    throw error
                case .rateLimited(let retryAfter):
                    // Use provided retry-after or calculate backoff
                    let delay = retryAfter ?? calculateDelay(attempt: attempt)
                    try await Task.sleep(for: .seconds(delay))
                case .httpError(let statusCode) where statusCode >= 400 && statusCode < 500 && statusCode != 429:
                    // Don't retry 4xx errors (except 429)
                    throw error
                default:
                    // Calculate exponential backoff with jitter for retryable errors
                    let delay = calculateDelay(attempt: attempt)
                    try await Task.sleep(for: .seconds(delay))
                }
            } catch {
                lastError = error
                let delay = calculateDelay(attempt: attempt)
                try await Task.sleep(for: .seconds(delay))
            }
        }

        throw lastError ?? NetworkError.requestFailed(NSError(domain: "RetryExhausted", code: -1))
    }

    /// Calculate delay with exponential backoff and jitter
    private func calculateDelay(attempt: Int) -> TimeInterval {
        let exponentialDelay = baseDelay * pow(2.0, Double(attempt))
        let cappedDelay = min(exponentialDelay, maxDelay)
        // Add jitter: ±25%
        let jitter = cappedDelay * Double.random(in: -0.25...0.25)
        return cappedDelay + jitter
    }

    /// Resolve symbol to Yahoo Finance format
    private func resolveSymbol(_ symbol: String) -> String {
        symbolMappings[symbol] ?? symbol
    }

    /// Fetch quote for a single symbol using v8 chart endpoint
    func fetchQuote(symbol: String) async throws -> Quote {
        let quotes = try await fetchQuotes(symbols: [symbol])
        guard let quote = quotes.first else {
            throw NetworkError.symbolNotFound(symbol)
        }
        return quote
    }

    /// Fetch quotes for multiple symbols
    func fetchQuotes(symbols: [String]) async throws -> [Quote] {
        guard !symbols.isEmpty else { return [] }

        var quotes: [Quote] = []

        // v8 chart endpoint requires one request per symbol
        for symbol in symbols {
            do {
                let quote = try await fetchSingleQuote(symbol: symbol)
                quotes.append(quote)
            } catch {
                // Log but continue with other symbols
                print("Failed to fetch \(symbol): \(error)")
            }
        }

        if quotes.isEmpty && !symbols.isEmpty {
            throw NetworkError.noData
        }

        return quotes
    }

    /// Fetch a single quote from v8 chart endpoint
    private func fetchSingleQuote(symbol: String) async throws -> Quote {
        try await performWithRetry {
            let resolved = self.resolveSymbol(symbol)
            let encodedSymbol = resolved.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? resolved
            let url = URL(string: "\(self.baseURL)/v8/finance/chart/\(encodedSymbol)?interval=1d&range=1d")!

            let (data, response) = try await self.session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 404:
                throw NetworkError.symbolNotFound(symbol)
            case 429:
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
                throw NetworkError.rateLimited(retryAfter: retryAfter ?? 60)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let chartResponse = try JSONDecoder().decode(YahooChartResponse.self, from: data)

            guard let result = chartResponse.chart.result.first else {
                throw NetworkError.symbolNotFound(symbol)
            }

            return self.convertToQuote(symbol: symbol, meta: result.meta)
        }
    }

    /// Fetch historical data for a symbol
    func fetchHistory(symbol: String, range: TimeRange, interval: DataInterval = .day1) async throws -> TimeSeries {
        try await performWithRetry {
            let resolved = self.resolveSymbol(symbol)
            let encodedSymbol = resolved.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? resolved
            let url = URL(string: "\(self.baseURL)/v8/finance/chart/\(encodedSymbol)?interval=\(interval.rawValue)&range=\(range.yahooRange)")!

            let (data, response) = try await self.session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 404:
                throw NetworkError.symbolNotFound(symbol)
            case 429:
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
                throw NetworkError.rateLimited(retryAfter: retryAfter ?? 60)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let chartResponse = try JSONDecoder().decode(YahooChartResponse.self, from: data)

            guard let result = chartResponse.chart.result.first else {
                throw NetworkError.symbolNotFound(symbol)
            }

            return self.convertToTimeSeries(symbol: symbol, result: result)
        }
    }

    /// Convert chart meta to Quote
    private func convertToQuote(symbol: String, meta: ChartMeta) -> Quote {
        let price = meta.regularMarketPrice ?? 0
        let prevClose = meta.chartPreviousClose ?? meta.previousClose ?? price

        let change: Double
        let changePercent: Double

        if prevClose > 0 {
            change = price - prevClose
            changePercent = (change / prevClose) * 100
        } else {
            change = 0
            changePercent = 0
        }

        return Quote(
            symbol: symbol,
            name: meta.longName ?? meta.shortName,
            price: price,
            change: change,
            changePercent: changePercent,
            volume: meta.regularMarketVolume.map { Int64($0) },
            marketCap: nil,
            high24h: meta.regularMarketDayHigh,
            low24h: meta.regularMarketDayLow,
            open: nil,
            previousClose: prevClose,
            updatedAt: Date(),
            source: .yahoo
        )
    }

    /// Convert chart data to TimeSeries
    private func convertToTimeSeries(symbol: String, result: ChartResult) -> TimeSeries {
        let timestamps = (result.timestamp ?? []).compactMap { timestamp -> Date? in
            Date(timeIntervalSince1970: TimeInterval(timestamp))
        }

        let closes = result.indicators.quote.first?.close.compactMap { $0 } ?? []

        let count = min(timestamps.count, closes.count)

        return TimeSeries(
            name: symbol,
            timestamps: Array(timestamps.prefix(count)),
            values: Array(closes.prefix(count))
        )
    }

    /// Search for symbols by query
    func searchSymbols(query: String) async throws -> [SearchResult] {
        guard !query.isEmpty else { return [] }

        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let url = URL(string: "https://query2.finance.yahoo.com/v1/finance/search?q=\(encodedQuery)&quotesCount=15&newsCount=0&enableFuzzyQuery=false&quotesQueryId=tss_match_phrase_query")!

        let (data, response) = try await session.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw NetworkError.httpError(statusCode: httpResponse.statusCode)
        }

        let searchResponse = try JSONDecoder().decode(YahooSearchResponse.self, from: data)
        return searchResponse.quotes.map { quote in
            SearchResult(
                symbol: quote.symbol,
                name: quote.longname ?? quote.shortname ?? quote.symbol,
                type: quote.quoteType ?? "Unknown",
                exchange: quote.exchange ?? ""
            )
        }
    }

    /// Fetch OHLC data for candlestick charts
    func fetchOHLC(symbol: String, range: TimeRange, interval: DataInterval = .day1) async throws -> OHLCSeries {
        try await performWithRetry {
            let resolved = self.resolveSymbol(symbol)
            let encodedSymbol = resolved.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? resolved
            let url = URL(string: "\(self.baseURL)/v8/finance/chart/\(encodedSymbol)?interval=\(interval.rawValue)&range=\(range.yahooRange)")!

            let (data, response) = try await self.session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 404:
                throw NetworkError.symbolNotFound(symbol)
            case 429:
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
                throw NetworkError.rateLimited(retryAfter: retryAfter ?? 60)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let chartResponse = try JSONDecoder().decode(YahooChartResponse.self, from: data)

            guard let result = chartResponse.chart.result.first else {
                throw NetworkError.symbolNotFound(symbol)
            }

            return self.convertToOHLCSeries(symbol: symbol, result: result)
        }
    }

    /// Convert chart data to OHLCSeries
    private func convertToOHLCSeries(symbol: String, result: ChartResult) -> OHLCSeries {
        let timestamps = (result.timestamp ?? []).compactMap { timestamp -> Date? in
            Date(timeIntervalSince1970: TimeInterval(timestamp))
        }

        guard let quote = result.indicators.quote.first else {
            return OHLCSeries(name: symbol, candles: [])
        }

        let opens = quote.open ?? []
        let highs = quote.high ?? []
        let lows = quote.low ?? []
        let closes = quote.close
        let volumes = quote.volume ?? []

        var candles: [Candle] = []

        let count = min(timestamps.count, closes.count)

        for i in 0..<count {
            guard let close = closes[i] else { continue }

            let open = opens.indices.contains(i) ? opens[i] ?? close : close
            let high = highs.indices.contains(i) ? highs[i] ?? close : close
            let low = lows.indices.contains(i) ? lows[i] ?? close : close
            let volume = volumes.indices.contains(i) ? volumes[i] ?? 0 : 0

            let candle = Candle(
                date: timestamps[i],
                open: open,
                high: high,
                low: low,
                close: close,
                volume: volume
            )
            candles.append(candle)
        }

        return OHLCSeries(name: symbol, candles: candles)
    }
}

// MARK: - Yahoo API Response Types

private struct YahooChartResponse: Decodable {
    let chart: ChartContainer
}

private struct ChartContainer: Decodable {
    let result: [ChartResult]
    let error: ChartError?
}

private struct ChartResult: Decodable {
    let meta: ChartMeta
    let timestamp: [Int]?
    let indicators: ChartIndicators
}

private struct ChartMeta: Decodable {
    let symbol: String
    let shortName: String?
    let longName: String?
    let regularMarketPrice: Double?
    let regularMarketDayHigh: Double?
    let regularMarketDayLow: Double?
    let regularMarketVolume: Double?
    let chartPreviousClose: Double?
    let previousClose: Double?
}

private struct ChartIndicators: Decodable {
    let quote: [ChartQuote]
}

private struct ChartQuote: Decodable {
    let close: [Double?]
    let open: [Double?]?
    let high: [Double?]?
    let low: [Double?]?
    let volume: [Int64?]?
}

private struct ChartError: Decodable {
    let code: String?
    let description: String?
}

// MARK: - Search Response Types

private struct YahooSearchResponse: Decodable {
    let quotes: [YahooSearchQuote]
}

private struct YahooSearchQuote: Decodable {
    let symbol: String
    let shortname: String?
    let longname: String?
    let quoteType: String?
    let exchange: String?
}

/// Search result from Yahoo Finance
struct SearchResult: Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    let name: String
    let type: String
    let exchange: String

    var typeIcon: String {
        switch type.uppercased() {
        case "EQUITY": return "building.2"
        case "ETF": return "chart.pie"
        case "INDEX": return "chart.line.uptrend.xyaxis"
        case "CRYPTOCURRENCY": return "bitcoinsign.circle"
        case "CURRENCY": return "dollarsign.circle"
        case "FUTURE": return "clock.arrow.circlepath"
        case "OPTION": return "option"
        default: return "questionmark.circle"
        }
    }
}
