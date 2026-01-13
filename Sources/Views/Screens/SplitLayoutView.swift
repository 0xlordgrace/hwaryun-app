import SwiftUI

/// Split layout with watchlist on left and chart on right
struct SplitLayoutView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

#if os(macOS)
        HSplitView {
            // Left: Quote list with pull-to-refresh
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(appState.currentWatchlists) { watchlist in
                        WatchlistSection(watchlist: watchlist)
                    }
                    Spacer()
                }
            }
            .frame(minWidth: 280, maxWidth: 400)
            .refreshable {
                await appState.fetchAllQuotes()
            }

            // Right: Chart view
            if let symbol = appState.selectedSymbol,
               let quote = appState.quotes[symbol] {
                ChartView(quote: quote)
            } else {
                PlaceholderView(message: "Select a symbol to view chart")
            }
        }
#else
        // iOS and other platforms: mimic split using HStack + Divider
        HStack(spacing: 0) {
            // Left: Quote list with pull-to-refresh
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(appState.currentWatchlists) { watchlist in
                        WatchlistSection(watchlist: watchlist)
                    }
                    Spacer()
                }
            }
            .frame(width: 320) // fixed width to mimic sidebar
            .refreshable {
                await appState.fetchAllQuotes()
            }

            Divider()

            // Right: Chart view
            Group {
                if let symbol = appState.selectedSymbol,
                   let quote = appState.quotes[symbol] {
                    ChartView(quote: quote)
                } else {
                    PlaceholderView(message: "Select a symbol to view chart")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
#endif
    }
}

/// Section for a single watchlist
struct WatchlistSection: View {
    @Environment(AppState.self) private var appState
    let watchlist: Watchlist
    let enableNavigation: Bool

    init(watchlist: Watchlist, enableNavigation: Bool = false) {
        self.watchlist = watchlist
        self.enableNavigation = enableNavigation
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            Text(watchlist.name)
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.vertical, 8)

            // Quotes
            ForEach(watchlist.symbols, id: \.self) { symbol in
                if let quote = appState.quotes[symbol] {
                    if enableNavigation {
                        NavigationLink(value: symbol) {
                            QuoteRow(quote: quote, isSelected: appState.selectedSymbol == symbol)
                        }
                        .buttonStyle(.plain)
                    } else {
                        QuoteRow(quote: quote, isSelected: appState.selectedSymbol == symbol)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                appState.selectedSymbol = symbol
                            }
                    }
                } else {
                    LoadingQuoteRow(symbol: symbol)
                }
            }

            Divider()
                .padding(.top, 8)
        }
    }
}

/// List-only layout
struct ListLayoutView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        List {
            ForEach(appState.currentWatchlists) { watchlist in
                Section(watchlist.name) {
                    ForEach(watchlist.symbols, id: \.self) { symbol in
                        if let quote = appState.quotes[symbol] {
                            NavigationLink(value: symbol) {
                                QuoteRow(quote: quote, isSelected: false)
                            }
                        } else {
                            LoadingQuoteRow(symbol: symbol)
                        }
                    }
                }
            }
        }
        .listStyle(.inset)
        .refreshable {
            await appState.fetchAllQuotes()
        }
    }
}

/// Grid layout for compact display
struct GridLayoutView: View {
    @Environment(AppState.self) private var appState

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(appState.currentQuotes) { quote in
                    NavigationLink(value: quote.symbol) {
                        QuoteCard(quote: quote)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .refreshable {
            await appState.fetchAllQuotes()
        }
    }
}

/// Placeholder view when nothing is selected
struct PlaceholderView: View {
    let message: String

    var body: some View {
        VStack {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)

            Text(message)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    SplitLayoutView()
        .environment(AppState())
}
