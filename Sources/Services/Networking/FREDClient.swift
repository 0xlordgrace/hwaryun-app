import Foundation

/// Federal Reserve Economic Data (FRED) API client
/// Provides access to key economic indicators like treasury yields, unemployment, inflation
actor FREDClient {
    private let session: URLSession
    private let baseURL = "https://api.stlouisfed.org/fred"
    private let apiKey: String?

    /// Retry configuration
    private let maxRetries = 3
    private let baseDelay: TimeInterval = 1.0
    private let maxDelay: TimeInterval = 30.0

    /// Well-known FRED series IDs
    enum SeriesID: String, CaseIterable {
        // Treasury Yields
        case dgs2 = "DGS2"       // 2-Year Treasury
        case dgs10 = "DGS10"     // 10-Year Treasury
        case dgs30 = "DGS30"     // 30-Year Treasury
        case t10y2y = "T10Y2Y"   // 10Y-2Y Spread (yield curve)

        // Key Rates
        case fedfunds = "FEDFUNDS"  // Fed Funds Rate

        // Economic Indicators
        case unrate = "UNRATE"      // Unemployment Rate
        case cpiaucsl = "CPIAUCSL"  // CPI (Consumer Price Index)
        case gdp = "GDP"            // Real GDP

        var displayName: String {
            switch self {
            case .dgs2: return "2Y Treasury"
            case .dgs10: return "10Y Treasury"
            case .dgs30: return "30Y Treasury"
            case .t10y2y: return "10Y-2Y Spread"
            case .fedfunds: return "Fed Funds Rate"
            case .unrate: return "Unemployment"
            case .cpiaucsl: return "CPI"
            case .gdp: return "Real GDP"
            }
        }

        var unit: String {
            switch self {
            case .dgs2, .dgs10, .dgs30, .t10y2y, .fedfunds, .unrate:
                return "%"
            case .cpiaucsl:
                return "Index"
            case .gdp:
                return "B$"
            }
        }
    }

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

    private func calculateDelay(attempt: Int) -> TimeInterval {
        let exponentialDelay = baseDelay * pow(2.0, Double(attempt))
        let cappedDelay = min(exponentialDelay, maxDelay)
        let jitter = cappedDelay * Double.random(in: -0.25...0.25)
        return cappedDelay + jitter
    }

    /// Fetch latest observation for a series
    func fetchLatestObservation(seriesId: String) async throws -> FREDObservation {
        guard let apiKey = apiKey else {
            throw NetworkError.invalidURL // API key required
        }

        return try await performWithRetry {
            let url = URL(string: "\(self.baseURL)/series/observations?series_id=\(seriesId)&api_key=\(apiKey)&file_type=json&sort_order=desc&limit=1")!

            let (data, response) = try await self.session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 429:
                throw NetworkError.rateLimited(retryAfter: 60)
            case 400:
                throw NetworkError.symbolNotFound(seriesId)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let fredResponse = try JSONDecoder().decode(FREDObservationsResponse.self, from: data)

            guard let observation = fredResponse.observations.first else {
                throw NetworkError.noData
            }

            return FREDObservation(
                seriesId: seriesId,
                date: observation.date,
                value: Double(observation.value) ?? 0
            )
        }
    }

    /// Fetch observations for a series over a time range
    func fetchObservations(seriesId: String, startDate: Date? = nil, limit: Int = 365) async throws -> [FREDObservation] {
        guard let apiKey = apiKey else {
            throw NetworkError.invalidURL
        }

        return try await performWithRetry {
            var urlString = "\(self.baseURL)/series/observations?series_id=\(seriesId)&api_key=\(apiKey)&file_type=json&sort_order=asc&limit=\(limit)"

            if let start = startDate {
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                urlString += "&observation_start=\(formatter.string(from: start))"
            }

            let url = URL(string: urlString)!

            let (data, response) = try await self.session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 429:
                throw NetworkError.rateLimited(retryAfter: 60)
            case 400:
                throw NetworkError.symbolNotFound(seriesId)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let fredResponse = try JSONDecoder().decode(FREDObservationsResponse.self, from: data)

            return fredResponse.observations.compactMap { obs -> FREDObservation? in
                guard let value = Double(obs.value), obs.value != "." else {
                    return nil
                }
                return FREDObservation(
                    seriesId: seriesId,
                    date: obs.date,
                    value: value
                )
            }
        }
    }

    /// Fetch as TimeSeries for charting
    func fetchTimeSeries(seriesId: String, startDate: Date? = nil, limit: Int = 365) async throws -> TimeSeries {
        let observations = try await fetchObservations(seriesId: seriesId, startDate: startDate, limit: limit)

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        var timestamps: [Date] = []
        var values: [Double] = []

        for obs in observations {
            if let date = dateFormatter.date(from: obs.date) {
                timestamps.append(date)
                values.append(obs.value)
            }
        }

        return TimeSeries(name: seriesId, timestamps: timestamps, values: values)
    }

    /// Fetch multiple series at once
    func fetchMultipleSeries(seriesIds: [String]) async throws -> [String: FREDObservation] {
        var results: [String: FREDObservation] = [:]

        for seriesId in seriesIds {
            do {
                let observation = try await fetchLatestObservation(seriesId: seriesId)
                results[seriesId] = observation
            } catch {
                print("Failed to fetch FRED series \(seriesId): \(error)")
            }
        }

        return results
    }

    /// Fetch quote-like data for a FRED series
    func fetchQuote(seriesId: String) async throws -> Quote {
        guard let apiKey = apiKey else {
            throw NetworkError.invalidURL
        }

        // Fetch last 2 observations to calculate change
        let urlString = "\(baseURL)/series/observations?series_id=\(seriesId)&api_key=\(apiKey)&file_type=json&sort_order=desc&limit=2"

        return try await performWithRetry {
            let url = URL(string: urlString)!

            let (data, response) = try await self.session.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                break
            case 429:
                throw NetworkError.rateLimited(retryAfter: 60)
            case 400:
                throw NetworkError.symbolNotFound(seriesId)
            default:
                throw NetworkError.httpError(statusCode: httpResponse.statusCode)
            }

            let fredResponse = try JSONDecoder().decode(FREDObservationsResponse.self, from: data)

            guard let latest = fredResponse.observations.first,
                  let latestValue = Double(latest.value) else {
                throw NetworkError.noData
            }

            let previousValue = fredResponse.observations.dropFirst().first.flatMap { Double($0.value) }
            let change = previousValue.map { latestValue - $0 } ?? 0
            let changePercent = previousValue.map { prev in
                prev > 0 ? ((latestValue - prev) / prev) * 100 : 0
            } ?? 0

            let seriesInfo = SeriesID(rawValue: seriesId)

            return Quote(
                symbol: seriesId,
                name: seriesInfo?.displayName,
                price: latestValue,
                change: change,
                changePercent: changePercent,
                volume: nil,
                marketCap: nil,
                high24h: nil,
                low24h: nil,
                open: nil,
                previousClose: previousValue,
                updatedAt: Date(),
                source: .fred
            )
        }
    }

    /// Fetch all key macro indicators
    func fetchMacroOverview() async throws -> MacroOverview {
        let seriesIds: [SeriesID] = [.dgs2, .dgs10, .dgs30, .fedfunds, .unrate]

        var treasuryYields: [SeriesID: Double] = [:]
        var latest: [String: FREDObservation] = [:]

        for seriesId in seriesIds {
            do {
                let observation = try await fetchLatestObservation(seriesId: seriesId.rawValue)
                latest[seriesId.rawValue] = observation

                if [.dgs2, .dgs10, .dgs30].contains(seriesId) {
                    treasuryYields[seriesId] = observation.value
                }
            } catch {
                print("Failed to fetch \(seriesId.rawValue): \(error)")
            }
        }

        return MacroOverview(
            treasuryYield2Y: treasuryYields[.dgs2],
            treasuryYield10Y: treasuryYields[.dgs10],
            treasuryYield30Y: treasuryYields[.dgs30],
            fedFundsRate: latest[SeriesID.fedfunds.rawValue]?.value,
            unemploymentRate: latest[SeriesID.unrate.rawValue]?.value,
            lastUpdated: Date()
        )
    }
}

// MARK: - FRED API Response Types

private struct FREDObservationsResponse: Decodable {
    let observations: [FREDObservationData]
}

private struct FREDObservationData: Decodable {
    let date: String
    let value: String
}

// MARK: - Public Types

struct FREDObservation: Sendable {
    let seriesId: String
    let date: String
    let value: Double
}

struct MacroOverview: Sendable {
    let treasuryYield2Y: Double?
    let treasuryYield10Y: Double?
    let treasuryYield30Y: Double?
    let fedFundsRate: Double?
    let unemploymentRate: Double?
    let lastUpdated: Date

    /// Calculate yield curve spread (10Y - 2Y)
    var yieldCurveSpread: Double? {
        guard let y10 = treasuryYield10Y, let y2 = treasuryYield2Y else {
            return nil
        }
        return y10 - y2
    }

    /// Check if yield curve is inverted
    var isYieldCurveInverted: Bool {
        guard let spread = yieldCurveSpread else { return false }
        return spread < 0
    }
}
