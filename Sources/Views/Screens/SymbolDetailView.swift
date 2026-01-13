import SwiftUI
import Charts

/// Full-screen symbol detail view
struct SymbolDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let symbol: String

    @State private var selectedRange: TimeRange = .month1
    @State private var selectedPoint: DataPoint?

    private var quote: Quote? {
        appState.quotes[symbol]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Price header
                if let quote = quote {
                    DetailPriceHeader(quote: quote, selectedPoint: selectedPoint)
                }

                // Time range selector
                RangeSelector(selectedRange: $selectedRange)
                    .padding(.horizontal)
                    .padding(.top, 12)

                // Chart
                DetailChart(
                    symbol: symbol,
                    selectedRange: selectedRange,
                    selectedPoint: $selectedPoint
                )
                .frame(height: 300)
                .padding()

                // Key statistics
                if let quote = quote {
                    StatsSection(quote: quote)
                        .padding()
                }

                Spacer()
            }
        }
        .navigationTitle(symbol)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let quote = quote {
                    Text(quote.source.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        #endif
        .task {
            await appState.fetchHistory(symbol: symbol, range: selectedRange)
        }
        .onChange(of: selectedRange) { _, newRange in
            Task {
                await appState.fetchHistory(symbol: symbol, range: newRange)
            }
        }
    }
}

/// Large price header for detail view
struct DetailPriceHeader: View {
    let quote: Quote
    let selectedPoint: DataPoint?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Symbol and name
            HStack(alignment: .firstTextBaseline) {
                if let name = quote.name {
                    Text(name)
                        .font(.title2)
                        .fontWeight(.medium)
                }
                Spacer()
            }

            // Price
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(displayPrice)
                    .font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())

                // Change
                VStack(alignment: .leading, spacing: 2) {
                    Text(quote.formattedChange)
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(quote.formattedChangePercent)
                        .font(.headline.monospacedDigit())
                }
                .foregroundStyle(quote.isPositive ? .green : .red)

                Spacer()
            }

            // Selected point info
            if let point = selectedPoint {
                HStack {
                    Text(point.date, style: .date)
                    Text(point.date, style: .time)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.bar)
    }

    private var displayPrice: String {
        if let point = selectedPoint {
            return formatPrice(point.value)
        }
        return quote.formattedPrice
    }

    private func formatPrice(_ value: Double) -> String {
        if value >= 1000 {
            return String(format: "$%.2f", value)
        } else if value >= 1 {
            return String(format: "$%.2f", value)
        } else if value >= 0.01 {
            return String(format: "$%.4f", value)
        } else {
            return String(format: "$%.6f", value)
        }
    }
}

/// Chart for detail view with larger display
struct DetailChart: View {
    @Environment(AppState.self) private var appState
    let symbol: String
    let selectedRange: TimeRange
    @Binding var selectedPoint: DataPoint?

    private var series: TimeSeries? {
        appState.timeSeries[symbol]
    }

    var body: some View {
        if let series = series, !series.isEmpty {
            Chart(series.dataPoints) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Price", point.value)
                )
                .foregroundStyle(chartColor)
                .interpolationMethod(.catmullRom)

                AreaMark(
                    x: .value("Date", point.date),
                    y: .value("Price", point.value)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [chartColor.opacity(0.3), chartColor.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                // Selection indicator
                if let selected = selectedPoint, selected.id == point.id {
                    PointMark(
                        x: .value("Date", point.date),
                        y: .value("Price", point.value)
                    )
                    .foregroundStyle(chartColor)
                    .symbolSize(100)

                    RuleMark(x: .value("Date", point.date))
                        .foregroundStyle(.gray.opacity(0.3))
                }
            }
            .chartYScale(domain: yDomain)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 6)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let price = value.as(Double.self) {
                            Text(formatAxisPrice(price))
                                .font(.caption)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    updateSelectedPoint(at: value.location, proxy: proxy, geometry: geometry)
                                }
                                .onEnded { _ in
                                    selectedPoint = nil
                                }
                        )
                }
            }
        } else {
            VStack {
                ProgressView()
                    .scaleEffect(1.5)
                Text("Loading chart data...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var chartColor: Color {
        guard let series = series,
              let first = series.values.first,
              let last = series.values.last else {
            return .blue
        }
        return last >= first ? .green : .red
    }

    private var yDomain: ClosedRange<Double> {
        guard let series = series,
              let min = series.minValue,
              let max = series.maxValue else {
            return 0...100
        }
        let padding = (max - min) * 0.1
        return (min - padding)...(max + padding)
    }

    private func formatAxisPrice(_ value: Double) -> String {
        if value >= 1000 {
            return String(format: "%.0f", value)
        } else if value >= 1 {
            return String(format: "%.2f", value)
        } else {
            return String(format: "%.4f", value)
        }
    }

    private func updateSelectedPoint(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let series = series else { return }
        let xPosition = location.x - geometry[proxy.plotFrame!].origin.x
        guard let date: Date = proxy.value(atX: xPosition) else { return }

        let closest = series.dataPoints.min {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        }
        selectedPoint = closest
    }
}

/// Key statistics section
struct StatsSection: View {
    let quote: Quote

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Key Statistics")
                .font(.headline)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 16) {
                StatItem(label: "Open", value: formatOptionalPrice(quote.open))
                StatItem(label: "Previous Close", value: formatOptionalPrice(quote.previousClose))
                StatItem(label: "24h High", value: formatOptionalPrice(quote.high24h))
                StatItem(label: "24h Low", value: formatOptionalPrice(quote.low24h))
                StatItem(label: "Volume", value: formatVolume(quote.volume))
                StatItem(label: "Market Cap", value: formatMarketCap(quote.marketCap))
            }
        }
        .padding()
        #if os(macOS)
        .background(Color(nsColor: .controlBackgroundColor))
        #else
        .background(Color(.secondarySystemBackground))
        #endif
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func formatOptionalPrice(_ value: Double?) -> String {
        guard let value = value else { return "--" }
        if value >= 1000 {
            return String(format: "$%.2f", value)
        } else if value >= 1 {
            return String(format: "$%.2f", value)
        } else if value >= 0.01 {
            return String(format: "$%.4f", value)
        } else {
            return String(format: "$%.6f", value)
        }
    }

    private func formatVolume(_ volume: Int64?) -> String {
        guard let volume = volume else { return "--" }
        if volume >= 1_000_000_000 {
            return String(format: "%.2fB", Double(volume) / 1_000_000_000)
        } else if volume >= 1_000_000 {
            return String(format: "%.2fM", Double(volume) / 1_000_000)
        } else if volume >= 1_000 {
            return String(format: "%.2fK", Double(volume) / 1_000)
        }
        return String(volume)
    }

    private func formatMarketCap(_ cap: Double?) -> String {
        guard let cap = cap else { return "--" }
        if cap >= 1_000_000_000_000 {
            return String(format: "$%.2fT", cap / 1_000_000_000_000)
        } else if cap >= 1_000_000_000 {
            return String(format: "$%.2fB", cap / 1_000_000_000)
        } else if cap >= 1_000_000 {
            return String(format: "$%.2fM", cap / 1_000_000)
        }
        return String(format: "$%.0f", cap)
    }
}

/// Individual stat item
struct StatItem: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.monospacedDigit())
                .fontWeight(.medium)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    NavigationStack {
        SymbolDetailView(symbol: "AAPL")
    }
    .environment(AppState())
}
