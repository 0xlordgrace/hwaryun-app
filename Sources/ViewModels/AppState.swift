import Foundation
import SwiftUI

/// Main application state using @Observable (iOS 17+)
@Observable
@MainActor
final class AppState {
    // MARK: - Configuration
    var config: AppConfig

    // MARK: - UI State
    var selectedTab: String
    var selectedSymbol: String?
    var isLoading = false
    var errorMessage: String?

    // MARK: - Data State
    var quotes: [String: Quote] = [:]
    var timeSeries: [String: TimeSeries] = [:]
    var globalMarketData: GlobalMarketData?
    var webSocketStatus: WebSocketStatus = .disconnected

    // MARK: - Services
    internal let _yahooClient = YahooFinanceClient()
    internal let _coinGeckoClient: CoinGeckoClient
    private let coinbaseClient = CoinbaseWebSocketClient()
    let fredClient: FREDClient?

    // MARK: - Tasks
    private var refreshTask: Task<Void, Never>?
    private var webSocketTask: Task<Void, Never>?

    init(config: AppConfig = .default) {
        self.config = config
        self.selectedTab = config.tabs.first?.name ?? "Equities"
        self._coinGeckoClient = CoinGeckoClient(apiKey: config.apiKeys.coinGecko)
        self.fredClient = config.apiKeys.fred.map { FREDClient(apiKey: $0) }

        // Debug: Check if FRED API key is loaded
        if let fredKey = config.apiKeys.fred {
            print("[AppState] FRED API key loaded: \(fredKey.prefix(8))...")
        } else {
            print("[AppState] WARNING: FRED API key not found in environment")
            print("[AppState] Set FRED_API_KEY environment variable or run via ./run.sh")
        }
    }

    // MARK: - Data Fetching

    /// Start fetching data for all watchlists
    func startFetching() {
        stopFetching()

        refreshTask = Task {
            // Initial fetch
            await fetchAllQuotes()

            // Periodic refresh
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await fetchAllQuotes()
            }
        }

        // Start WebSocket for real-time crypto
        startWebSocket()
    }

    /// Stop all data fetching
    func stopFetching() {
        refreshTask?.cancel()
        refreshTask = nil
        webSocketTask?.cancel()
        webSocketTask = nil
    }

    /// Fetch quotes for all symbols in all watchlists
    func fetchAllQuotes() async {
        isLoading = true
        errorMessage = nil

        for watchlist in config.watchlists {
            await fetchQuotesForWatchlist(watchlist)
        }

        isLoading = false
    }

    /// Fetch quotes for a specific watchlist
    private func fetchQuotesForWatchlist(_ watchlist: Watchlist) async {
        let (yahooSymbols, cryptoSymbols) = categorizeSymbols(watchlist.symbols)

        // Fetch Yahoo quotes
        if !yahooSymbols.isEmpty {
            do {
                let fetchedQuotes = try await _yahooClient.fetchQuotes(symbols: yahooSymbols)
                for quote in fetchedQuotes {
                    quotes[quote.symbol] = quote
                }
            } catch {
                print("Yahoo fetch error: \(error)")
            }
        }

        // Fetch CoinGecko quotes (for non-WebSocket symbols)
        if !cryptoSymbols.isEmpty && !watchlist.useWebSocket {
            do {
                let fetchedQuotes = try await _coinGeckoClient.fetchQuotes(symbols: cryptoSymbols)
                for quote in fetchedQuotes {
                    quotes[quote.symbol] = quote
                }
            } catch {
                print("CoinGecko fetch error: \(error)")
            }
        }
    }

    /// Fetch historical data for a symbol
    func fetchHistory(symbol: String, range: TimeRange) async {
        do {
            let series: TimeSeries

            if isCryptoSymbol(symbol) {
                series = try await _coinGeckoClient.fetchPriceHistory(symbol: symbol, days: range.coinGeckoDays)
            } else {
                series = try await _yahooClient.fetchHistory(symbol: symbol, range: range)
            }

            timeSeries[symbol] = series
        } catch {
            print("History fetch error for \(symbol): \(error)")
            errorMessage = "Failed to load chart data"
        }
    }

    // MARK: - WebSocket

    /// Start WebSocket connection for real-time crypto updates
    private func startWebSocket() {
        // Get crypto symbols that should use WebSocket
        let wsSymbols = config.watchlists
            .filter { $0.useWebSocket }
            .flatMap { $0.symbols }
            .filter { isCryptoSymbol($0) }

        guard !wsSymbols.isEmpty else { return }

        print("[AppState] Starting WebSocket for symbols: \(wsSymbols)")

        webSocketTask = Task {
            // Listen for status updates
            Task {
                for await status in await coinbaseClient.statusUpdates {
                    await MainActor.run {
                        self.webSocketStatus = status
                    }
                }
            }

            // Listen for ticks
            Task {
                for await tick in await coinbaseClient.ticks {
                    await MainActor.run {
                        self.handleTick(tick)
                    }
                }
            }

            await coinbaseClient.connect(symbols: wsSymbols)
        }
    }

    /// Handle incoming crypto tick
    private func handleTick(_ tick: CryptoTick) {
        // Update or create quote from tick
        let existingQuote = quotes[tick.symbol]

        let quote = Quote(
            symbol: tick.symbol,
            name: existingQuote?.name,
            price: tick.price,
            change: tick.price * tick.change24h / 100,
            changePercent: tick.change24h,
            volume: Int64(tick.volume24h),
            marketCap: existingQuote?.marketCap,
            high24h: tick.high24h,
            low24h: tick.low24h,
            open: existingQuote?.open,
            previousClose: existingQuote?.previousClose,
            updatedAt: tick.timestamp,
            source: .coinbase
        )

        quotes[tick.symbol] = quote
    }

    // MARK: - Helpers

    /// Categorize symbols by provider
    private func categorizeSymbols(_ symbols: [String]) -> (yahoo: [String], crypto: [String]) {
        var yahoo: [String] = []
        var crypto: [String] = []

        for symbol in symbols {
            if isCryptoSymbol(symbol) {
                crypto.append(symbol)
            } else {
                yahoo.append(symbol)
            }
        }

        return (yahoo, crypto)
    }

    /// Check if symbol is a crypto symbol
    private func isCryptoSymbol(_ symbol: String) -> Bool {
        symbol.hasSuffix("-USD") || symbol.hasSuffix("-USDT")
    }

    // MARK: - Tab Helpers

    /// Get watchlists for the current tab
    var currentWatchlists: [Watchlist] {
        guard let tab = config.tabs.first(where: { $0.name == selectedTab }) else {
            return []
        }
        return config.watchlists.filter { tab.watchlistIds.contains($0.id) }
    }

    /// Get all quotes for the current tab
    var currentQuotes: [Quote] {
        let symbols = currentWatchlists.flatMap { $0.symbols }
        return symbols.compactMap { quotes[$0] }
    }
}
