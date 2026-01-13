import SwiftUI
import Charts

/// Adaptive layout - Split on Mac/iPad, Stack on iPhone
struct SplitLayoutView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        #if os(macOS)
        MacSplitLayout()
        #else
        if horizontalSizeClass == .regular {
            // iPad: Use split view
            iPadSplitLayout()
        } else {
            // iPhone: Full-width list with navigation
            iPhoneListLayout()
        }
        #endif
    }
}

// MARK: - Mac Layout

#if os(macOS)
struct MacSplitLayout: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HSplitView {
            // Left: Quote list
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(appState.currentWatchlists) { watchlist in
                        WatchlistSection(watchlist: watchlist)
                    }
                    Spacer(minLength: 20)
                }
                .padding(.vertical, Spacing.xs)
            }
            .frame(minWidth: 320, idealWidth: 380, maxWidth: 450)

            // Right: Chart view
            Group {
                if let symbol = appState.selectedSymbol,
                   let quote = appState.quotes[symbol] {
                    ChartView(quote: quote)
                } else {
                    PlaceholderView(message: "Select a symbol to view chart")
                }
            }
            .frame(minWidth: 400)
        }
    }
}
#endif

// MARK: - iPad Layout

struct iPadSplitLayout: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                // Left: Quote list (40% width, min 320)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(appState.currentWatchlists) { watchlist in
                            WatchlistSection(watchlist: watchlist)
                        }
                        Spacer(minLength: 20)
                    }
                    .padding(.vertical, Spacing.xs)
                }
                .frame(width: max(320, geometry.size.width * 0.38))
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
        }
    }
}

// MARK: - iPhone Layout (Full-width list with navigation to chart)

#if os(iOS)
struct iPhoneListLayout: View {
    @Environment(AppState.self) private var appState
    @State private var showingChart = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(appState.currentWatchlists) { watchlist in
                    iPhoneWatchlistSection(watchlist: watchlist, showingChart: $showingChart)
                }
                Spacer(minLength: 20)
            }
            .padding(.vertical, Spacing.xs)
        }
        .refreshable {
            await appState.fetchAllQuotes()
        }
        .sheet(isPresented: $showingChart) {
            if let symbol = appState.selectedSymbol {
                iPhoneChartSheet(initialSymbol: symbol)
            }
        }
    }
}

/// iPhone-specific watchlist section with tap-to-show-chart
struct iPhoneWatchlistSection: View {
    @Environment(AppState.self) private var appState
    let watchlist: Watchlist
    @Binding var showingChart: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header with icon and count
            HStack(spacing: Spacing.xs) {
                Image(systemName: iconForWatchlist)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(colorForWatchlist)

                Text(watchlist.name)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(watchlist.symbols.count)")
                    .font(Typography.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Spacing.xs)
                    .padding(.vertical, Spacing.xxxs)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)

            // Quotes - full width
            ForEach(watchlist.symbols, id: \.self) { symbol in
                if let quote = appState.quotes[symbol] {
                    iPhoneQuoteRow(quote: quote)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            appState.selectedSymbol = symbol
                            showingChart = true
                            HapticFeedback.selection()
                        }
                } else {
                    LoadingQuoteRow(symbol: symbol)
                }
            }

            Divider()
                .padding(.top, Spacing.sm)
                .padding(.horizontal, Spacing.md)
        }
    }

    private var iconForWatchlist: String {
        let name = watchlist.name.lowercased()
        if name.contains("crypto") {
            return "bitcoinsign.circle.fill"
        } else if name.contains("index") || name.contains("indices") {
            return "chart.line.uptrend.xyaxis"
        } else if name.contains("commodit") {
            return "cube.fill"
        } else if name.contains("tech") {
            return "cpu"
        } else {
            return "building.2.fill"
        }
    }

    private var colorForWatchlist: Color {
        let name = watchlist.name.lowercased()
        if name.contains("crypto") {
            return .orange
        } else if name.contains("index") || name.contains("indices") {
            return .purple
        } else if name.contains("commodit") {
            return .yellow
        } else if name.contains("tech") {
            return .cyan
        } else {
            return .blue
        }
    }
}

/// iPhone-optimized quote row (full width)
struct iPhoneQuoteRow: View {
    let quote: Quote

    var body: some View {
        HStack(spacing: Spacing.sm) {
            // Symbol badge
            SymbolBadge(symbol: quote.symbol, isPositive: quote.isPositive)

            // Symbol and name
            VStack(alignment: .leading, spacing: Spacing.xxxs) {
                Text(quote.symbol)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.primary)

                if let name = quote.name {
                    Text(name)
                        .font(Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Price and change
            VStack(alignment: .trailing, spacing: Spacing.xxs) {
                Text(quote.formattedPrice)
                    .font(Typography.priceDisplay)
                    .foregroundStyle(.primary)

                PriceChangeBadge(
                    change: quote.formattedChange,
                    changePercent: quote.formattedChangePercent,
                    isPositive: quote.isPositive,
                    isSelected: false
                )
            }

            // Chevron
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
    }
}

// MARK: - iPhone Chart Sheet

struct iPhoneChartSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let initialSymbol: String

    @State private var selectedSymbol: String

    init(initialSymbol: String) {
        self.initialSymbol = initialSymbol
        self._selectedSymbol = State(initialValue: initialSymbol)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Asset picker dropdown
                AssetPickerHeader(selectedSymbol: $selectedSymbol)

                // Chart content
                if let quote = appState.quotes[selectedSymbol] {
                    ScrollView {
                        VStack(spacing: 0) {
                            // Price display
                            iPhoneChartHeader(quote: quote)

                            // Chart
                            ChartContentView(quote: quote)
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .onChange(of: selectedSymbol) { _, newValue in
            appState.selectedSymbol = newValue
        }
    }
}

/// Asset picker header with dropdown
struct AssetPickerHeader: View {
    @Environment(AppState.self) private var appState
    @Binding var selectedSymbol: String

    var body: some View {
        Menu {
            ForEach(appState.currentWatchlists) { watchlist in
                Section(watchlist.name) {
                    ForEach(watchlist.symbols, id: \.self) { symbol in
                        Button {
                            selectedSymbol = symbol
                            HapticFeedback.selection()
                        } label: {
                            HStack {
                                Text(symbol)
                                if symbol == selectedSymbol {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                if let quote = appState.quotes[selectedSymbol] {
                    SymbolBadge(symbol: quote.symbol, isPositive: quote.isPositive)

                    Text(quote.symbol)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.primary)
                } else {
                    Text(selectedSymbol)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.primary)
                }

                Image(systemName: "chevron.down.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(.ultraThinMaterial)
        }
    }
}

/// iPhone chart header with large price
struct iPhoneChartHeader: View {
    let quote: Quote

    var body: some View {
        VStack(spacing: Spacing.sm) {
            // Large price
            Text(quote.formattedPrice)
                .font(Typography.displayLarge)
                .contentTransition(.numericText())

            // Change badge
            HStack(spacing: Spacing.xs) {
                Image(systemName: quote.isPositive ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 14, weight: .bold))

                Text(quote.formattedChange)
                    .font(Typography.priceDisplay)

                Text(quote.formattedChangePercent)
                    .font(Typography.priceDisplay)
            }
            .foregroundStyle(quote.isPositive ? FinancialColor.gain : FinancialColor.loss)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .background((quote.isPositive ? FinancialColor.gain : FinancialColor.loss).opacity(0.12))
            .clipShape(Capsule())
        }
        .padding(Spacing.lg)
    }
}
#endif

/// Chart content (shared)
struct ChartContentView: View {
    @Environment(AppState.self) private var appState
    let quote: Quote

    @State private var selectedRange: TimeRange = .month1
    @State private var chartType: ChartType = .line

    var body: some View {
        VStack(spacing: Spacing.md) {
            // Chart type picker
            Picker("Chart Type", selection: $chartType) {
                ForEach(ChartType.allCases) { type in
                    Image(systemName: type.icon)
                        .tag(type)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Spacing.md)

            // Range selector
            RangeSelector(selectedRange: $selectedRange)
                .padding(.horizontal, Spacing.md)

            // Chart
            if let series = appState.timeSeries[quote.symbol], !series.isEmpty {
                SimpleLineChart(series: series, isPositive: quote.isPositive)
                    .frame(height: 250)
                    .padding(.horizontal, Spacing.md)
            } else {
                ChartPlaceholder()
                    .frame(height: 250)
                    .task {
                        await appState.fetchHistory(symbol: quote.symbol, range: selectedRange)
                    }
            }
        }
        .onChange(of: selectedRange) { _, newRange in
            Task {
                await appState.fetchHistory(symbol: quote.symbol, range: newRange)
            }
        }
    }
}

/// Simple line chart for iPhone
struct SimpleLineChart: View {
    let series: TimeSeries
    let isPositive: Bool

    var body: some View {
        Chart {
            ForEach(series.dataPoints) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Baseline", yDomain.lowerBound),
                    yEnd: .value("Price", point.value)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [chartColor.opacity(0.3), chartColor.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Price", point.value)
                )
                .foregroundStyle(chartColor)
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(.catmullRom)
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month().day())
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisValueLabel {
                    if let price = value.as(Double.self) {
                        Text(formatPrice(price))
                            .font(.caption2)
                    }
                }
            }
        }
    }

    private var chartColor: Color {
        isPositive ? FinancialColor.gain : FinancialColor.loss
    }

    private var yDomain: ClosedRange<Double> {
        guard let min = series.minValue, let max = series.maxValue else {
            return 0...100
        }
        let padding = (max - min) * 0.1
        return (min - padding)...(max + padding)
    }

    private func formatPrice(_ value: Double) -> String {
        if value >= 1000 {
            return String(format: "%.0f", value)
        } else if value >= 1 {
            return String(format: "%.2f", value)
        } else {
            return String(format: "%.4f", value)
        }
    }
}

// MARK: - Shared Components

/// Section for a single watchlist (Mac/iPad)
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
            // Header with icon and count
            HStack(spacing: Spacing.xs) {
                Image(systemName: iconForWatchlist)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(colorForWatchlist)

                Text(watchlist.name)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(watchlist.symbols.count)")
                    .font(Typography.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Spacing.xs)
                    .padding(.vertical, Spacing.xxxs)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)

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
                                withAnimation(AnimationPreset.spring) {
                                    appState.selectedSymbol = symbol
                                }
                                HapticFeedback.selection()
                            }
                    }
                } else {
                    LoadingQuoteRow(symbol: symbol)
                }
            }

            Divider()
                .padding(.top, Spacing.sm)
                .padding(.horizontal, Spacing.md)
        }
    }

    private var iconForWatchlist: String {
        let name = watchlist.name.lowercased()
        if name.contains("crypto") {
            return "bitcoinsign.circle.fill"
        } else if name.contains("index") || name.contains("indices") {
            return "chart.line.uptrend.xyaxis"
        } else if name.contains("commodit") {
            return "cube.fill"
        } else if name.contains("tech") {
            return "cpu"
        } else {
            return "building.2.fill"
        }
    }

    private var colorForWatchlist: Color {
        let name = watchlist.name.lowercased()
        if name.contains("crypto") {
            return .orange
        } else if name.contains("index") || name.contains("indices") {
            return .purple
        } else if name.contains("commodit") {
            return .yellow
        } else if name.contains("tech") {
            return .cyan
        } else {
            return .blue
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
    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: Spacing.lg) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.1))
                    .frame(width: 100, height: 100)

                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(Color.accentColor.opacity(0.6))
                    .symbolEffect(.pulse, options: .repeating, value: isAnimating)
            }

            VStack(spacing: Spacing.xs) {
                Text("No Symbol Selected")
                    .font(Typography.cardTitle)
                    .foregroundStyle(.primary)

                Text(message)
                    .font(Typography.secondary)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FinancialColor.cardBackgroundSecondary.opacity(0.5))
        .onAppear {
            isAnimating = true
        }
    }
}

#Preview {
    SplitLayoutView()
        .environment(AppState())
}
