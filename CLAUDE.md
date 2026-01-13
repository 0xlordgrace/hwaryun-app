# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build and Development Commands

```bash
# Build the package
swift build

# Run tests (uses Swift Testing framework)
swift test

# Run a single test
swift test --filter <TestName>

# Run the app (loads .env for API keys)
./run.sh

# Open in Xcode
open .swiftpm/xcode/package.xcworkspace
```

## Architecture Overview

HwaryunApp is a SwiftUI financial dashboard for iOS 17+ and macOS 14+ that displays real-time quotes for equities, crypto, and macroeconomic data.

### Core Patterns

- **State Management**: Single `AppState` class using `@Observable` (iOS 17+), injected via SwiftUI environment
- **Concurrency**: All network clients are `actor`-isolated for thread safety. WebSocket connections use `AsyncStream` for real-time updates
- **Retry Logic**: Network clients implement exponential backoff with jitter (±25%) for resilience

### Data Flow

```
AppState (orchestrator)
├── YahooFinanceClient → Equities, indices, commodities (REST polling)
├── CoinGeckoClient → Crypto prices (REST polling)
├── CoinbaseWebSocketClient → Real-time crypto ticks (WebSocket)
└── FREDClient → Macro data: treasury yields, unemployment (REST)
```

### Key Components

- **ViewModels/AppState.swift**: Central state that manages all data fetching, WebSocket connections, and UI state. Categorizes symbols by provider (crypto vs equity) automatically
- **Services/WebSocket/WebSocketManager.swift**: Generic WebSocket actor with automatic reconnection and ping/pong heartbeat
- **Models/Watchlist.swift**: Contains `AppConfig` which defines watchlists, tabs, and API key loading (supports both config.json and environment variables)

### Configuration

API keys are loaded from:
1. `Sources/Resources/config.json` (bundled)
2. `~/.config/hwaryun/config.json` or `./config.json`
3. Environment variables: `FRED_API_KEY`, `COINGECKO_API_KEY`

Crypto symbols use `-USD` or `-USDT` suffix (e.g., `BTC-USD`). Symbols without this suffix are routed to Yahoo Finance.
