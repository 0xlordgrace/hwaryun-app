import Foundation

/// Kraken WebSocket client for real-time crypto prices
actor KrakenWebSocketClient {
    private let wsManager: WebSocketManager
    private var symbols: [String] = []
    private var subscribed = false

    // Continuations for streaming
    private var tickContinuation: AsyncStream<CryptoTick>.Continuation?
    private var statusContinuation: AsyncStream<WebSocketStatus>.Continuation?

    /// Symbol mapping from our format to Kraken format
    private let symbolMapping: [String: String] = [
        "BTC-USD": "XBT/USD",
        "ETH-USD": "ETH/USD",
        "SOL-USD": "SOL/USD",
        "DOGE-USD": "DOGE/USD",
        "XRP-USD": "XRP/USD",
        "ADA-USD": "ADA/USD",
        "AVAX-USD": "AVAX/USD",
        "DOT-USD": "DOT/USD",
        "LINK-USD": "LINK/USD",
        "MATIC-USD": "MATIC/USD",
        "UNI-USD": "UNI/USD",
        "AAVE-USD": "AAVE/USD",
        "LTC-USD": "LTC/USD",
        "ATOM-USD": "ATOM/USD",
    ]

    /// Reverse mapping for converting Kraken symbols back to our format
    private var reverseMapping: [String: String] {
        Dictionary(uniqueKeysWithValues: symbolMapping.map { ($1, $0) })
    }

    init() {
        let url = URL(string: "wss://ws.kraken.com/v2")!
        self.wsManager = WebSocketManager(url: url)
    }

    /// Stream of crypto ticks
    var ticks: AsyncStream<CryptoTick> {
        AsyncStream { continuation in
            self.tickContinuation = continuation
        }
    }

    /// Stream of connection status updates
    var statusUpdates: AsyncStream<WebSocketStatus> {
        AsyncStream { continuation in
            self.statusContinuation = continuation
        }
    }

    /// Connect and subscribe to symbols
    func connect(symbols: [String]) async {
        self.symbols = symbols

        // Forward status updates
        Task {
            for await status in await wsManager.statusUpdates {
                self.statusContinuation?.yield(status)

                // Re-subscribe on reconnection
                if case .connected = status, !self.symbols.isEmpty {
                    await self.subscribe()
                }
            }
        }

        // Process incoming messages
        Task {
            for await message in await wsManager.messages {
                switch message {
                case .text(let text):
                    await self.handleMessage(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        await self.handleMessage(text)
                    }
                case .error(let error):
                    print("Kraken WebSocket error: \(error)")
                }
            }
        }

        await wsManager.connect()
    }

    /// Disconnect from Kraken
    func disconnect() async {
        subscribed = false
        await wsManager.disconnect()
    }

    /// Subscribe to ticker updates for symbols
    private func subscribe() async {
        guard !subscribed, !symbols.isEmpty else { return }

        let krakenSymbols = symbols.compactMap { symbolMapping[$0] }
        guard !krakenSymbols.isEmpty else { return }

        let subscribeMessage: [String: Any] = [
            "method": "subscribe",
            "params": [
                "channel": "ticker",
                "symbol": krakenSymbols,
            ],
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: subscribeMessage)
            if let jsonString = String(data: data, encoding: .utf8) {
                try await wsManager.send(jsonString)
                subscribed = true
            }
        } catch {
            print("Failed to subscribe: \(error)")
        }
    }

    /// Handle incoming WebSocket message
    private func handleMessage(_ text: String) async {
        guard let data = text.data(using: .utf8) else { return }

        do {
            // Try to parse as ticker update
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                // Check if it's a ticker data message
                if let channel = json["channel"] as? String,
                   channel == "ticker",
                   let dataArray = json["data"] as? [[String: Any]] {
                    for tickerData in dataArray {
                        if let tick = parseTicker(tickerData) {
                            tickContinuation?.yield(tick)
                        }
                    }
                }
            }
        } catch {
            // Ignore parsing errors for non-ticker messages
        }
    }

    /// Parse ticker data from Kraken format
    private func parseTicker(_ data: [String: Any]) -> CryptoTick? {
        guard let krakenSymbol = data["symbol"] as? String,
              let last = data["last"] as? Double else {
            return nil
        }

        // Convert Kraken symbol back to our format
        let symbol = reverseMapping[krakenSymbol] ?? krakenSymbol

        // Extract optional fields
        let change24h = data["change_pct"] as? Double ?? 0
        let high24h = data["high"] as? Double ?? 0
        let low24h = data["low"] as? Double ?? 0
        let volume24h = data["volume"] as? Double ?? 0

        return CryptoTick(
            symbol: symbol,
            price: last,
            change24h: change24h,
            high24h: high24h,
            low24h: low24h,
            volume24h: volume24h
        )
    }
}
