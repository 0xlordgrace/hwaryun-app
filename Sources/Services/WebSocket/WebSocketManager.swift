import Foundation

/// WebSocket connection status
enum WebSocketStatus: Sendable, Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting(attempt: Int)
}

/// WebSocket manager with automatic reconnection
/// Implements exponential backoff with jitter for reliability
actor WebSocketManager {
    private var webSocketTask: URLSessionWebSocketTask?
    private let session: URLSession
    private let url: URL

    private var isConnected = false
    private var reconnectAttempt = 0
    private var reconnectTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?

    // Reconnection configuration
    private let maxReconnectAttempts = 10
    private let baseDelay: TimeInterval = 1.0
    private let maxDelay: TimeInterval = 60.0
    private let pingInterval: TimeInterval = 30.0

    // Continuations for streaming
    private var messageContinuation: AsyncStream<WebSocketMessage>.Continuation?
    private var statusContinuation: AsyncStream<WebSocketStatus>.Continuation?

    init(url: URL, session: URLSession = .shared) {
        self.url = url
        self.session = session
    }

    deinit {
        reconnectTask?.cancel()
        receiveTask?.cancel()
        pingTask?.cancel()
        webSocketTask?.cancel(with: .goingAway, reason: nil)
    }

    /// Stream of incoming messages
    var messages: AsyncStream<WebSocketMessage> {
        AsyncStream { continuation in
            self.messageContinuation = continuation
        }
    }

    /// Stream of connection status updates
    var statusUpdates: AsyncStream<WebSocketStatus> {
        AsyncStream { continuation in
            self.statusContinuation = continuation
        }
    }

    /// Connect to the WebSocket server
    func connect() async {
        guard webSocketTask == nil else { return }

        statusContinuation?.yield(.connecting)
        reconnectAttempt = 0

        await performConnect()
    }

    /// Disconnect from the WebSocket server
    func disconnect() {
        reconnectTask?.cancel()
        receiveTask?.cancel()
        pingTask?.cancel()

        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isConnected = false

        statusContinuation?.yield(.disconnected)
    }

    /// Send a message
    func send(_ message: String) async throws {
        guard let task = webSocketTask else {
            throw WebSocketError.notConnected
        }

        try await task.send(.string(message))
    }

    /// Send data
    func send(_ data: Data) async throws {
        guard let task = webSocketTask else {
            throw WebSocketError.notConnected
        }

        try await task.send(.data(data))
    }

    // MARK: - Private Methods

    private func performConnect() async {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        webSocketTask = session.webSocketTask(with: request)
        webSocketTask?.resume()

        // Start receiving messages
        receiveTask = Task { [weak self] in
            await self?.receiveLoop()
        }

        // Start ping/pong heartbeat
        pingTask = Task { [weak self] in
            await self?.pingLoop()
        }

        isConnected = true
        statusContinuation?.yield(.connected)
    }

    private func receiveLoop() async {
        guard let task = webSocketTask else { return }

        while !Task.isCancelled {
            do {
                let message = try await task.receive()

                switch message {
                case .string(let text):
                    messageContinuation?.yield(.text(text))
                case .data(let data):
                    messageContinuation?.yield(.data(data))
                @unknown default:
                    break
                }
            } catch {
                // Connection closed or error
                if !Task.isCancelled {
                    await handleDisconnect()
                }
                break
            }
        }
    }

    private func pingLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(pingInterval))

            guard !Task.isCancelled, let task = webSocketTask else { break }

            do {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    task.sendPing { error in
                        if let error = error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume()
                        }
                    }
                }
            } catch {
                // Ping failed, connection may be dead
                if !Task.isCancelled {
                    await handleDisconnect()
                }
                break
            }
        }
    }

    private func handleDisconnect() async {
        guard isConnected else { return }

        isConnected = false
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil

        receiveTask?.cancel()
        pingTask?.cancel()

        // Attempt reconnection
        await scheduleReconnect()
    }

    private func scheduleReconnect() async {
        guard reconnectAttempt < maxReconnectAttempts else {
            statusContinuation?.yield(.disconnected)
            messageContinuation?.yield(.error("Max reconnection attempts reached"))
            return
        }

        reconnectAttempt += 1
        statusContinuation?.yield(.reconnecting(attempt: reconnectAttempt))

        // Calculate delay with exponential backoff and jitter
        let delay = calculateBackoffDelay(attempt: reconnectAttempt)

        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))

            guard !Task.isCancelled else { return }
            await self?.performConnect()
        }
    }

    /// Calculate backoff delay with exponential growth and jitter
    private func calculateBackoffDelay(attempt: Int) -> TimeInterval {
        // Exponential backoff: base * 2^attempt
        let exponentialDelay = baseDelay * pow(2.0, Double(attempt - 1))

        // Cap at max delay
        let cappedDelay = min(exponentialDelay, maxDelay)

        // Add jitter (±25%)
        let jitterRange = cappedDelay * 0.25
        let jitter = Double.random(in: -jitterRange...jitterRange)

        return cappedDelay + jitter
    }
}

// MARK: - Supporting Types

enum WebSocketMessage: Sendable {
    case text(String)
    case data(Data)
    case error(String)
}

enum WebSocketError: Error, LocalizedError {
    case notConnected
    case connectionFailed
    case sendFailed

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "WebSocket is not connected"
        case .connectionFailed:
            return "Failed to connect to WebSocket"
        case .sendFailed:
            return "Failed to send message"
        }
    }
}
