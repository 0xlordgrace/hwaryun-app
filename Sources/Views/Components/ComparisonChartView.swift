import SwiftUI
import Charts

/// View for comparing multiple symbols on a single chart
struct ComparisonChartView: View {
    @Environment(AppState.self) private var appState

    @State private var selectedSymbols: [String] = []
    @State private var symbolData: [String: TimeSeries] = [:]
    @State private var selectedRange: TimeRange = .month1
    @State private var isLoading = false
    @State private var showingSymbolPicker = false

    private let maxSymbols = 5
    private let symbolColors: [Color] = [.blue, .orange, .green, .purple, .red]

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            ComparisonToolbar(
                selectedRange: $selectedRange,
                symbolCount: selectedSymbols.count,
                maxSymbols: maxSymbols,
                onAddSymbol: { showingSymbolPicker = true },
                onClearAll: { clearAll() }
            )
            .padding()

            Divider()

            if selectedSymbols.isEmpty {
                emptyStateView
            } else {
                chartContent
            }
        }
        .navigationTitle("Compare")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(isPresented: $showingSymbolPicker) {
            NavigationStack {
                ComparisonSymbolPicker(
                    selectedSymbols: $selectedSymbols,
                    maxSymbols: maxSymbols
                ) {
                    showingSymbolPicker = false
                    Task { await loadData() }
                }
            }
        }
        .onChange(of: selectedRange) { _, _ in
            Task { await loadData() }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text("Compare Symbols")
                .font(.title2.bold())

            Text("Add up to \(maxSymbols) symbols to compare their performance")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Button {
                showingSymbolPicker = true
            } label: {
                Label("Add Symbols", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .padding(.top)

            Spacer()
        }
    }

    private var chartContent: some View {
        VStack(spacing: 0) {
            // Legend
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(Array(selectedSymbols.enumerated()), id: \.element) { index, symbol in
                        SymbolLegendItem(
                            symbol: symbol,
                            color: symbolColors[index % symbolColors.count],
                            latestChange: latestPercentChange(for: symbol)
                        ) {
                            removeSymbol(symbol)
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 8)

            Divider()

            // Chart
            if isLoading {
                ProgressView("Loading data...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if normalizedData.isEmpty {
                Text("No data available")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                comparisonChart
                    .padding()
            }
        }
    }

    private var comparisonChart: some View {
        Chart {
            ForEach(Array(selectedSymbols.enumerated()), id: \.element) { index, symbol in
                if let data = normalizedData[symbol] {
                    ForEach(data.indices, id: \.self) { i in
                        LineMark(
                            x: .value("Date", data[i].date),
                            y: .value("Change %", data[i].percentChange)
                        )
                        .foregroundStyle(symbolColors[index % symbolColors.count])
                        .interpolationMethod(.catmullRom)
                    }
                }
            }

            // Zero line
            RuleMark(y: .value("Zero", 0))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))
                .foregroundStyle(.secondary.opacity(0.5))
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let percent = value.as(Double.self) {
                        Text(String(format: "%.1f%%", percent))
                            .font(.caption)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month().day())
            }
        }
    }

    // MARK: - Data Processing

    private var normalizedData: [String: [NormalizedPoint]] {
        var result: [String: [NormalizedPoint]] = [:]

        for symbol in selectedSymbols {
            guard let series = symbolData[symbol], !series.values.isEmpty else { continue }

            let baseValue = series.values.first!
            guard baseValue > 0 else { continue }

            var points: [NormalizedPoint] = []
            for i in 0..<series.values.count {
                let percentChange = ((series.values[i] - baseValue) / baseValue) * 100
                points.append(NormalizedPoint(
                    date: series.timestamps[i],
                    percentChange: percentChange
                ))
            }
            result[symbol] = points
        }

        return result
    }

    private func latestPercentChange(for symbol: String) -> Double? {
        normalizedData[symbol]?.last?.percentChange
    }

    // MARK: - Actions

    private func loadData() async {
        guard !selectedSymbols.isEmpty else { return }

        isLoading = true

        for symbol in selectedSymbols {
            do {
                let series = try await appState.fetchTimeSeries(symbol: symbol, range: selectedRange)
                await MainActor.run {
                    symbolData[symbol] = series
                }
            } catch {
                print("Failed to load data for \(symbol): \(error)")
            }
        }

        isLoading = false
    }

    private func removeSymbol(_ symbol: String) {
        selectedSymbols.removeAll { $0 == symbol }
        symbolData.removeValue(forKey: symbol)
    }

    private func clearAll() {
        selectedSymbols.removeAll()
        symbolData.removeAll()
    }
}

/// Point with normalized percent change
struct NormalizedPoint: Identifiable {
    let id = UUID()
    let date: Date
    let percentChange: Double
}

/// Toolbar for comparison chart
struct ComparisonToolbar: View {
    @Binding var selectedRange: TimeRange
    let symbolCount: Int
    let maxSymbols: Int
    let onAddSymbol: () -> Void
    let onClearAll: () -> Void

    var body: some View {
        HStack {
            // Time range picker
            Picker("Range", selection: $selectedRange) {
                ForEach(TimeRange.allCases) { range in
                    Text(range.rawValue).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 350)

            Spacer()

            // Symbol count
            Text("\(symbolCount)/\(maxSymbols)")
                .font(.caption)
                .foregroundStyle(.secondary)

            // Add button
            Button {
                onAddSymbol()
            } label: {
                Image(systemName: "plus.circle")
            }
            .buttonStyle(.plain)
            .disabled(symbolCount >= maxSymbols)

            // Clear button
            if symbolCount > 0 {
                Button {
                    onClearAll()
                } label: {
                    Image(systemName: "xmark.circle")
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Legend item showing symbol and its performance
struct SymbolLegendItem: View {
    let symbol: String
    let color: Color
    let latestChange: Double?
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text(symbol)
                .font(.caption.bold())

            if let change = latestChange {
                Text(String(format: "%+.1f%%", change))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(change >= 0 ? .green : .red)
            }

            Button {
                onRemove()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        #if os(macOS)
        .background(Color(nsColor: .controlBackgroundColor))
        #else
        .background(Color(.secondarySystemBackground))
        #endif
        .clipShape(Capsule())
    }
}

/// Symbol picker for comparison view
struct ComparisonSymbolPicker: View {
    @Environment(AppState.self) private var appState
    @Binding var selectedSymbols: [String]
    let maxSymbols: Int
    let onDone: () -> Void

    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isSearching = false

    var body: some View {
        List {
            // Search section
            Section {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField("Search symbols...", text: $searchText)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            Task { await search() }
                        }
                        #if os(iOS)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        #endif

                    if isSearching {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                }
            }

            // Search results
            if !searchResults.isEmpty {
                Section("Search Results") {
                    ForEach(searchResults) { result in
                        Button {
                            toggleSymbol(result.symbol)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(result.symbol)
                                        .font(.body.monospaced())
                                    Text(result.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if selectedSymbols.contains(result.symbol) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.blue)
                                } else if selectedSymbols.count >= maxSymbols {
                                    Text("Max reached")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Image(systemName: "plus.circle")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Selected symbols
            if !selectedSymbols.isEmpty {
                Section("Selected (\(selectedSymbols.count)/\(maxSymbols))") {
                    ForEach(selectedSymbols, id: \.self) { symbol in
                        HStack {
                            Text(symbol)
                                .font(.body.monospaced())
                            Spacer()
                            Button {
                                toggleSymbol(symbol)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Quick picks
            Section("Popular") {
                ForEach(quickPicks, id: \.self) { symbol in
                    Button {
                        toggleSymbol(symbol)
                    } label: {
                        HStack {
                            Text(symbol)
                                .font(.body.monospaced())
                            Spacer()
                            if selectedSymbols.contains(symbol) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedSymbols.count >= maxSymbols && !selectedSymbols.contains(symbol))
                }
            }
        }
        .navigationTitle("Add Symbols")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    onDone()
                }
            }
        }
    }

    private var quickPicks: [String] {
        ["AAPL", "MSFT", "GOOGL", "AMZN", "NVDA", "TSLA", "SPY", "QQQ", "BTC-USD", "ETH-USD"]
    }

    private func search() async {
        guard !searchText.isEmpty else {
            searchResults = []
            return
        }

        isSearching = true

        do {
            searchResults = try await appState.searchSymbols(query: searchText)
        } catch {
            print("Search failed: \(error)")
            searchResults = []
        }

        isSearching = false
    }

    private func toggleSymbol(_ symbol: String) {
        if let index = selectedSymbols.firstIndex(of: symbol) {
            selectedSymbols.remove(at: index)
        } else if selectedSymbols.count < maxSymbols {
            selectedSymbols.append(symbol)
        }
    }
}

// MARK: - AppState Extension

extension AppState {
    /// Fetch time series for comparison
    func fetchTimeSeries(symbol: String, range: TimeRange) async throws -> TimeSeries {
        if isCryptoSymbol(symbol) {
            return try await _coinGeckoClient.fetchPriceHistory(symbol: symbol, days: range.coinGeckoDays)
        } else {
            return try await _yahooClient.fetchHistory(symbol: symbol, range: range)
        }
    }

    /// Check if symbol is crypto
    private func isCryptoSymbol(_ symbol: String) -> Bool {
        symbol.hasSuffix("-USD") || symbol.hasSuffix("-USDT")
    }
}


#Preview {
    NavigationStack {
        ComparisonChartView()
    }
    .environment(AppState())
}
