# Hwaryun

A SwiftUI financial dashboard for tracking equities, crypto, and macroeconomic data in real-time.

## Features

- **Multi-asset support**: Equities, indices, ETFs, crypto, and commodities
- **Real-time crypto**: WebSocket connection to Coinbase for live price updates
- **Macro data**: Treasury yields, Fed funds rate, and unemployment from FRED
- **Configurable watchlists**: Organize symbols into tabs with different layouts

## Requirements

- iOS 17+ or macOS 14+
- Swift 5.9+
- Xcode 15+

## Setup

1. Clone the repository
2. Configure API keys (optional but recommended):

```bash
# Option 1: Environment variables
export FRED_API_KEY="your_key"
export COINGECKO_API_KEY="your_key"

# Option 2: Create config.json in project root
{
  "api_keys": {
    "fred": "your_key",
    "coingecko": "your_key"
  }
}
```

3. Build and run:

```bash
swift build
./run.sh
```

Or open in Xcode:

```bash
open .swiftpm/xcode/package.xcworkspace
```

## Data Sources

| Provider | Data | Method |
|----------|------|--------|
| Yahoo Finance | Equities, indices, ETFs, commodities | REST (polling) |
| CoinGecko | Crypto prices, market data | REST (polling) |
| Coinbase | Real-time crypto ticks | WebSocket |
| FRED | Treasury yields, macro indicators | REST |

## License

MIT
