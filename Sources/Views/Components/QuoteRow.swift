import SwiftUI

/// Row displaying a single quote
struct QuoteRow: View {
    let quote: Quote
    let isSelected: Bool

    var body: some View {
        HStack {
            // Symbol and name
            VStack(alignment: .leading, spacing: 2) {
                Text(quote.symbol)
                    .font(.headline)
                    .foregroundStyle(isSelected ? .white : .primary)

                if let name = quote.name {
                    Text(name)
                        .font(.caption)
                        .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Price and change
            VStack(alignment: .trailing, spacing: 2) {
                Text(quote.formattedPrice)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(isSelected ? .white : .primary)

                HStack(spacing: 4) {
                    Text(quote.formattedChange)
                    Text(quote.formattedChangePercent)
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(changeColor(isSelected: isSelected))
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(isSelected ? Color.accentColor : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func changeColor(isSelected: Bool) -> Color {
        if isSelected {
            return .white.opacity(0.9)
        }
        return quote.isPositive ? .green : .red
    }
}

/// Loading placeholder for a quote row
struct LoadingQuoteRow: View {
    let symbol: String

    var body: some View {
        HStack {
            Text(symbol)
                .font(.headline)

            Spacer()

            ProgressView()
                .scaleEffect(0.8)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

/// Compact card for grid layout
struct QuoteCard: View {
    let quote: Quote

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(quote.symbol)
                    .font(.headline)
                Spacer()
                Image(systemName: quote.isPositive ? "arrow.up.right" : "arrow.down.right")
                    .foregroundStyle(quote.isPositive ? .green : .red)
            }

            Text(quote.formattedPrice)
                .font(.title2.monospacedDigit())

            HStack {
                Text(quote.formattedChange)
                Text(quote.formattedChangePercent)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(quote.isPositive ? .green : .red)
        }
        .padding()
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    VStack {
        QuoteRow(
            quote: Quote(
                symbol: "AAPL",
                name: "Apple Inc.",
                price: 189.84,
                change: 2.34,
                changePercent: 1.25,
                volume: 45_000_000,
                marketCap: 2_950_000_000_000,
                high24h: 191.00,
                low24h: 187.50,
                open: 188.00,
                previousClose: 187.50,
                updatedAt: Date(),
                source: .yahoo
            ),
            isSelected: false
        )

        QuoteRow(
            quote: Quote(
                symbol: "BTC-USD",
                name: "Bitcoin",
                price: 104_250.00,
                change: -1250.00,
                changePercent: -1.19,
                volume: nil,
                marketCap: nil,
                high24h: 106_000.00,
                low24h: 103_500.00,
                open: nil,
                previousClose: nil,
                updatedAt: Date(),
                source: .kraken
            ),
            isSelected: true
        )

        LoadingQuoteRow(symbol: "MSFT")
    }
    .padding()
}
