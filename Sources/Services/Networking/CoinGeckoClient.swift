import Foundation

/// CoinGecko API client for cryptocurrency data
actor CoinGeckoClient {
    private let session: URLSession
    private let baseURL = "https://api.coingecko.com/api/v3"
    private let apiKey: String?

    /// Retry configuration
    private let maxRetries = 3
    private let baseDelay: TimeInterval = 1.0
    private let maxDelay: TimeInterval = 30.0

    /// Symbol to CoinGecko ID mapping
    private let symbolMapping: [String: String] = [
        "BTC": "bitcoin",
        "ETH": "ethereum",
        "SOL": "solana",
        "BNB": "binancecoin",
        "XRP": "ripple",
        "ADA": "cardano",
        "DOGE": "dogecoin",
        "AVAX": "avalanche-2",
        "DOT": "polkadot",
        "MATIC": "matic-network",
        "LINK": "chainlink",
        "UNI": "uniswap",
        "AAVE": "aave",
        "MKR": "maker",
        "CRV": "curve-dao-token",
        "ATOM": "cosmos",
        "LTC": "litecoin",
    ]

    init(apiKey: String? = nil, session: URLSession = .shared) {
        self.apiKey = apiKey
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
                    let delay = retryAfter ?? calculateDelay(attempt: attempt)
                    try await Task.sleep(for: .seconds(delay))
                case .httpError(let statusCode) where statusCode >= 400 && statusCode < 500 && statusCode != 429:
                    throw error
                default:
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
        let jitter = cappedDelay * Double.random(in: -0.25...0.25)
        return cappedDelay + jitter
    }

    /// Convert symbol (e.g., "BTC-USD") to CoinGecko ID
    private func symbolToCoinGeckoId(_ symbol: String) -> String {
        let base = symbol
            .replacingOccurrences(of: "-USD", with: "")
            .replacingOccurrences(of: "-USDT", with: "")
            .uppercased()

        return symbolMapping[base] ?? base.lowercased()
    }

    /// Fetch price and 24h change for a coin
    func fetchSimplePrice(symbol: String) async throws -> (price: Double, change24h: Double) {
        try await performWithRetry {
            let coinId = self.symbolToCoinGeckoId(symbol)
            let url = URL(string: "\(self.baseURL)/simple/price?ids=\(coinId)&vs_currencies=usd&include_24hr_change=true")!

            var request = URLRequest(url: url)
            if let key = self.apiKey {
                request.setValue(key, forHTTPHeaderField: "x-cg-pro-api-key")
            }

            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 429:
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
                throw NetworkError.rateLimited(retryAfter: retryAfter ?? 60)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let priceResponse = try JSONDecoder().decode([String: SimplePriceData].self, from: data)

            guard let priceData = priceResponse[coinId] else {
                throw NetworkError.symbolNotFound(symbol)
            }

            return (priceData.usd, priceData.usd24hChange ?? 0)
        }
    }

    /// Fetch quote for a crypto symbol
    func fetchQuote(symbol: String) async throws -> Quote {
        let (price, change24h) = try await fetchSimplePrice(symbol: symbol)

        let change = price * change24h / 100

        return Quote(
            symbol: symbol,
            name: nil,
            price: price,
            change: change,
            changePercent: change24h,
            volume: nil,
            marketCap: nil,
            high24h: nil,
            low24h: nil,
            open: nil,
            previousClose: nil,
            updatedAt: Date(),
            source: .coinGecko
        )
    }

    /// Fetch quotes for multiple crypto symbols
    func fetchQuotes(symbols: [String]) async throws -> [Quote] {
        var quotes: [Quote] = []

        for symbol in symbols {
            do {
                let quote = try await fetchQuote(symbol: symbol)
                quotes.append(quote)
            } catch {
                print("Failed to fetch \(symbol): \(error)")
            }
        }

        if quotes.isEmpty && !symbols.isEmpty {
            throw NetworkError.noData
        }

        return quotes
    }

    /// Fetch price history for a coin
    func fetchPriceHistory(symbol: String, days: Int) async throws -> TimeSeries {
        try await performWithRetry {
            let coinId = self.symbolToCoinGeckoId(symbol)
            let url = URL(string: "\(self.baseURL)/coins/\(coinId)/market_chart?vs_currency=usd&days=\(days)")!

            var request = URLRequest(url: url)
            if let key = self.apiKey {
                request.setValue(key, forHTTPHeaderField: "x-cg-pro-api-key")
            }

            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 429:
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
                throw NetworkError.rateLimited(retryAfter: retryAfter ?? 60)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let chartResponse = try JSONDecoder().decode(MarketChartResponse.self, from: data)

            var timestamps: [Date] = []
            var values: [Double] = []

            for pricePoint in chartResponse.prices {
                guard pricePoint.count >= 2 else { continue }
                let timestampMs = pricePoint[0]
                let price = pricePoint[1]

                let date = Date(timeIntervalSince1970: timestampMs / 1000)
                timestamps.append(date)
                values.append(price)
            }

            return TimeSeries(name: symbol, timestamps: timestamps, values: values)
        }
    }

    /// Fetch global market data
    func fetchGlobalData() async throws -> GlobalMarketData {
        try await performWithRetry {
            let url = URL(string: "\(self.baseURL)/global")!

            var request = URLRequest(url: url)
            if let key = self.apiKey {
                request.setValue(key, forHTTPHeaderField: "x-cg-pro-api-key")
            }

            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 429:
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
                throw NetworkError.rateLimited(retryAfter: retryAfter ?? 60)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let globalResponse = try JSONDecoder().decode(GlobalDataResponse.self, from: data)

            return GlobalMarketData(
                totalMarketCapUSD: globalResponse.data.totalMarketCap["usd"] ?? 0,
                btcDominance: globalResponse.data.marketCapPercentage["btc"] ?? 0,
                ethDominance: globalResponse.data.marketCapPercentage["eth"] ?? 0
            )
        }
    }
}

// MARK: - CoinGecko API Response Types

private struct SimplePriceData: Decodable {
    let usd: Double
    let usd24hChange: Double?

    enum CodingKeys: String, CodingKey {
        case usd
        case usd24hChange = "usd_24h_change"
    }
}

private struct MarketChartResponse: Decodable {
    let prices: [[Double]]
}

private struct GlobalDataResponse: Decodable {
    let data: GlobalData
}

private struct GlobalData: Decodable {
    let totalMarketCap: [String: Double]
    let marketCapPercentage: [String: Double]

    enum CodingKeys: String, CodingKey {
        case totalMarketCap = "total_market_cap"
        case marketCapPercentage = "market_cap_percentage"
    }
}

// MARK: - Public Types

struct GlobalMarketData: Sendable {
    let totalMarketCapUSD: Double
    let btcDominance: Double
    let ethDominance: Double

    var formattedMarketCap: String {
        let trillion = totalMarketCapUSD / 1_000_000_000_000
        return String(format: "$%.2fT", trillion)
    }
}
