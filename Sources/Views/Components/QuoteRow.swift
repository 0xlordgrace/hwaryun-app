import SwiftUI

/// Row displaying a single quote with premium design
struct QuoteRow: View {
    let quote: Quote
    let isSelected: Bool

    @State private var isPressed = false

    var body: some View {
        HStack(spacing: Spacing.sm) {
            // Leading: Symbol badge and info
            HStack(spacing: Spacing.sm) {
                // Symbol badge with gradient background
                SymbolBadge(symbol: quote.symbol, isPositive: quote.isPositive)

                // Symbol and name stack
                VStack(alignment: .leading, spacing: Spacing.xxxs) {
                    Text(quote.symbol)
                        .font(Typography.cardTitle)
                        .foregroundStyle(isSelected ? .white : .primary)

                    if let name = quote.name {
                        Text(name)
                            .font(Typography.caption)
                            .foregroundStyle(isSelected ? .white.opacity(0.7) : .secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

            // Trailing: Price and change
            VStack(alignment: .trailing, spacing: Spacing.xxs) {
                // Price with monospaced digits
                Text(quote.formattedPrice)
                    .font(Typography.priceDisplay)
                    .foregroundStyle(isSelected ? .white : .primary)
                    .contentTransition(.numericText())

                // Change badge
                PriceChangeBadge(
                    change: quote.formattedChange,
                    changePercent: quote.formattedChangePercent,
                    isPositive: quote.isPositive,
                    isSelected: isSelected
                )
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .background(rowBackground)
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
        .scaleEffect(isPressed ? 0.98 : 1.0)
        .animation(AnimationPreset.quick, value: isPressed)
        .onLongPressGesture(minimumDuration: .infinity, pressing: { pressing in
            isPressed = pressing
            if pressing {
                HapticFeedback.selection()
            }
        }, perform: {})
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isSelected {
            LinearGradient(
                colors: [Color.accentColor, Color.accentColor.opacity(0.8)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            Color.clear
        }
    }
}

/// Symbol badge with icon
struct SymbolBadge: View {
    let symbol: String
    let isPositive: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(backgroundColor)
                .frame(width: 40, height: 40)

            Image(systemName: iconName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(iconColor)
        }
    }

    private var backgroundColor: Color {
        if symbol.contains("-USD") || symbol.contains("-USDT") {
            return Color.orange.opacity(0.15)
        } else if symbol.hasPrefix("^") {
            return Color.purple.opacity(0.15)
        } else if symbol.contains("=F") {
            return Color.yellow.opacity(0.15)
        } else {
            return Color.blue.opacity(0.15)
        }
    }

    private var iconColor: Color {
        if symbol.contains("-USD") || symbol.contains("-USDT") {
            return .orange
        } else if symbol.hasPrefix("^") {
            return .purple
        } else if symbol.contains("=F") {
            return .yellow
        } else {
            return .blue
        }
    }

    private var iconName: String {
        if symbol.contains("-USD") || symbol.contains("-USDT") {
            return "bitcoinsign.circle.fill"
        } else if symbol.hasPrefix("^") {
            return "chart.line.uptrend.xyaxis"
        } else if symbol.contains("=F") {
            return "cube.fill"
        } else {
            return "building.2.fill"
        }
    }
}

/// Price change badge with background
struct PriceChangeBadge: View {
    let change: String
    let changePercent: String
    let isPositive: Bool
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            Image(systemName: isPositive ? "arrow.up.right" : "arrow.down.right")
                .font(.system(size: 10, weight: .bold))

            Text(changePercent)
                .font(Typography.priceSmall)
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, Spacing.xxs)
        .background(badgeBackground)
        .clipShape(Capsule())
        .contentTransition(.numericText())
    }

    private var badgeBackground: Color {
        if isSelected {
            return .white.opacity(0.2)
        }
        return (isPositive ? FinancialColor.gain : FinancialColor.loss).opacity(0.12)
    }

    private var textColor: Color {
        if isSelected {
            return .white
        }
        return isPositive ? FinancialColor.gain : FinancialColor.loss
    }
}

/// Loading placeholder for a quote row with shimmer effect
struct LoadingQuoteRow: View {
    let symbol: String
    @State private var isAnimating = false

    var body: some View {
        HStack(spacing: Spacing.sm) {
            // Placeholder badge
            Circle()
                .fill(Color.secondary.opacity(0.1))
                .frame(width: 40, height: 40)
                .shimmer(isAnimating: isAnimating)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(symbol)
                    .font(Typography.cardTitle)

                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.secondary.opacity(0.1))
                    .frame(width: 80, height: 12)
                    .shimmer(isAnimating: isAnimating)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: Spacing.xxs) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.secondary.opacity(0.1))
                    .frame(width: 60, height: 16)
                    .shimmer(isAnimating: isAnimating)

                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.secondary.opacity(0.1))
                    .frame(width: 50, height: 20)
                    .shimmer(isAnimating: isAnimating)
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .onAppear {
            isAnimating = true
        }
    }
}

/// Shimmer effect modifier
struct ShimmerModifier: ViewModifier {
    let isAnimating: Bool

    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geometry in
                    LinearGradient(
                        colors: [
                            .clear,
                            .white.opacity(0.4),
                            .clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geometry.size.width * 2)
                    .offset(x: -geometry.size.width + (phase * geometry.size.width * 2))
                }
            )
            .mask(content)
            .onAppear {
                withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

extension View {
    func shimmer(isAnimating: Bool) -> some View {
        modifier(ShimmerModifier(isAnimating: isAnimating))
    }
}

/// Compact card for grid layout with glass effect
struct QuoteCard: View {
    let quote: Quote
    @State private var isPressed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            // Header with symbol and trend
            HStack {
                SymbolBadge(symbol: quote.symbol, isPositive: quote.isPositive)

                Spacer()

                // Trend indicator
                Image(systemName: quote.isPositive ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(quote.isPositive ? FinancialColor.gain : FinancialColor.loss)
                    .symbolEffect(.pulse, options: .repeating)
            }

            // Symbol name
            Text(quote.symbol)
                .font(Typography.cardTitle)

            if let name = quote.name {
                Text(name)
                    .font(Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            // Price
            Text(quote.formattedPrice)
                .font(Typography.priceLarge)
                .contentTransition(.numericText())

            // Change
            PriceChangeBadge(
                change: quote.formattedChange,
                changePercent: quote.formattedChangePercent,
                isPositive: quote.isPositive,
                isSelected: false
            )
        }
        .cardPadding()
        .frame(minHeight: 160)
        .glassCard(shadow: ShadowDepth.level2)
        .scaleEffect(isPressed ? 0.96 : 1.0)
        .animation(AnimationPreset.spring, value: isPressed)
        .onLongPressGesture(minimumDuration: .infinity, pressing: { pressing in
            isPressed = pressing
        }, perform: {})
    }
}

#Preview("Quote Rows") {
    VStack(spacing: 8) {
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
                source: .coinbase
            ),
            isSelected: true
        )

        QuoteRow(
            quote: Quote(
                symbol: "^GSPC",
                name: "S&P 500",
                price: 5_985.50,
                change: 45.30,
                changePercent: 0.76,
                volume: nil,
                marketCap: nil,
                high24h: nil,
                low24h: nil,
                open: nil,
                previousClose: nil,
                updatedAt: Date(),
                source: .yahoo
            ),
            isSelected: false
        )

        LoadingQuoteRow(symbol: "MSFT")
    }
    .padding()
}

#Preview("Quote Cards") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160))], spacing: 16) {
        QuoteCard(
            quote: Quote(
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
                previousClose: nil,
                updatedAt: Date(),
                source: .yahoo
            )
        )

        QuoteCard(
            quote: Quote(
                symbol: "BTC-USD",
                name: "Bitcoin",
                price: 104_250.00,
                change: -1250.00,
                changePercent: -1.19,
                volume: nil,
                marketCap: nil,
                high24h: nil,
                low24h: nil,
                open: nil,
                previousClose: nil,
                updatedAt: Date(),
                source: .coinbase
            )
        )
    }
    .padding()
}
