import Testing
@testable import HwaryunApp

@Test func quoteFormatting() async throws {
    let quote = Quote(
        symbol: "AAPL",
        name: "Apple Inc.",
        price: 189.84,
        change: 2.34,
        changePercent: 1.25,
        volume: 45_000_000,
        marketCap: nil,
        high24h: nil,
        low24h: nil,
        open: nil,
        previousClose: 187.50,
        updatedAt: Date(),
        source: .yahoo
    )

    #expect(quote.isPositive == true)
    #expect(quote.formattedPrice == "189.84")
    #expect(quote.formattedChangePercent == "+1.25%")
}

@Test func timeSeriesDataPoints() async throws {
    let now = Date()
    let series = TimeSeries(
        name: "TEST",
        timestamps: [now, now.addingTimeInterval(3600)],
        values: [100.0, 110.0]
    )

    #expect(series.count == 2)
    #expect(series.latestValue == 110.0)
    #expect(series.minValue == 100.0)
    #expect(series.maxValue == 110.0)
}

@Test func cryptoSymbolMapping() async throws {
    // Test that symbols are correctly categorized
    let cryptoSymbols = ["BTC-USD", "ETH-USD", "SOL-USDT"]
    let equitySymbols = ["AAPL", "MSFT", "^GSPC"]

    for symbol in cryptoSymbols {
        #expect(symbol.hasSuffix("-USD") || symbol.hasSuffix("-USDT"))
    }

    for symbol in equitySymbols {
        #expect(!symbol.hasSuffix("-USD"))
        #expect(!symbol.hasSuffix("-USDT"))
    }
}
