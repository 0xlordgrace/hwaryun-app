import Foundation

/// Coinbase Advanced Trade WebSocket client for real-time crypto prices
actor CoinbaseWebSocketClient {
    private let wsManager: WebSocketManager
    private var symbols: [String] = []
    private var subscribed = false

    // Continuations for streaming
    private var tickContinuation: AsyncStream<CryptoTick>.Continuation?
    private var statusContinuation: AsyncStream<WebSocketStatus>.Continuation?

    init() {
        let url = URL(string: "wss://advanced-trade-ws.coinbase.com")!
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

        // Get streams BEFORE connecting to avoid race condition
        let statusStream = await wsManager.statusUpdates
        let messageStream = await wsManager.messages

        // Forward status updates
        Task {
            for await status in statusStream {
                self.statusContinuation?.yield(status)

                // Subscribe on connection
                if case .connected = status, !self.symbols.isEmpty {
                    await self.subscribe()
                }
            }
        }

        // Process incoming messages
        Task {
            for await message in messageStream {
                switch message {
                case .text(let text):
                    await self.handleMessage(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        await self.handleMessage(text)
                    }
                case .error(let error):
                    print("Coinbase WebSocket error: \(error)")
                }
            }
        }

        // Small delay to ensure listener Tasks have started
        try? await Task.sleep(for: .milliseconds(50))

        await wsManager.connect()
    }

    /// Disconnect from Coinbase
    func disconnect() async {
        subscribed = false
        await wsManager.disconnect()
    }

    /// Subscribe to ticker updates for symbols
    private func subscribe() async {
        guard !subscribed, !symbols.isEmpty else { return }

        // Coinbase uses product IDs like "BTC-USD" directly
        let subscribeMessage: [String: Any] = [
            "type": "subscribe",
            "product_ids": symbols,
            "channel": "ticker"
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: subscribeMessage)
            if let jsonString = String(data: data, encoding: .utf8) {
                try await wsManager.send(jsonString)
                subscribed = true
                print("[Coinbase WS] Subscribed to: \(symbols.joined(separator: ", "))")
            }
        } catch {
            print("[Coinbase WS] Failed to subscribe: \(error)")
        }
    }

    /// Handle incoming WebSocket message
    private func handleMessage(_ text: String) async {
        guard let data = text.data(using: .utf8) else { return }

        do {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                // Check for ticker channel messages
                if let channel = json["channel"] as? String,
                   channel == "ticker",
                   let events = json["events"] as? [[String: Any]] {
                    for event in events {
                        if let tickers = event["tickers"] as? [[String: Any]] {
                            for tickerData in tickers {
                                if let tick = parseTicker(tickerData) {
                                    tickContinuation?.yield(tick)
                                }
                            }
                        }
                    }
                }
            }
        } catch {
            // Ignore parsing errors for non-ticker messages
        }
    }

    /// Parse ticker data from Coinbase format
    private func parseTicker(_ data: [String: Any]) -> CryptoTick? {
        guard let productId = data["product_id"] as? String,
              let priceStr = data["price"] as? String,
              let price = Double(priceStr) else {
            return nil
        }

        // Parse optional fields
        let change24h = (data["price_percent_chg_24_h"] as? String).flatMap { Double($0) } ?? 0
        let high24h = (data["high_24_h"] as? String).flatMap { Double($0) } ?? 0
        let low24h = (data["low_24_h"] as? String).flatMap { Double($0) } ?? 0
        let volume24h = (data["volume_24_h"] as? String).flatMap { Double($0) } ?? 0

        return CryptoTick(
            symbol: productId,
            price: price,
            change24h: change24h,
            high24h: high24h,
            low24h: low24h,
            volume24h: volume24h
        )
    }
}
