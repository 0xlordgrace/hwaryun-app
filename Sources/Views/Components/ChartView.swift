import SwiftUI
import Charts

/// Enhanced chart view with multiple chart types, indicators, and volume
struct ChartView: View {
    @Environment(AppState.self) private var appState
    let quote: Quote

    @State private var selectedRange: TimeRange = .month1
    @State private var selectedPoint: DataPoint?
    @State private var chartType: ChartType = .line
    @State private var showVolume: Bool = false
    @State private var enabledIndicators: Set<IndicatorType> = []
    @State private var showChartSettings: Bool = false
    @State private var ohlcSeries: OHLCSeries?

    var body: some View {
        VStack(spacing: 0) {
            // Header with quote info
            ChartHeader(quote: quote, selectedPoint: selectedPoint)

            // Toolbar with chart type and settings
            ChartToolbar(
                chartType: $chartType,
                showVolume: $showVolume,
                showSettings: $showChartSettings
            )
            .padding(.horizontal)
            .padding(.top, 8)

            // Range selector
            RangeSelector(selectedRange: $selectedRange)
                .padding(.horizontal)
                .padding(.top, 8)

            // Main chart area
            if let series = appState.timeSeries[quote.symbol], !series.isEmpty {
                VStack(spacing: 0) {
                    // Price chart
                    switch chartType {
                    case .line, .area:
                        LineAreaChart(
                            series: series,
                            chartType: chartType,
                            selectedPoint: $selectedPoint,
                            enabledIndicators: enabledIndicators
                        )
                        .frame(height: showVolume ? 200 : 280)

                    case .candlestick, .ohlc:
                        if let ohlc = ohlcSeries, !ohlc.isEmpty {
                            CandlestickChart(
                                series: ohlc,
                                chartType: chartType,
                                enabledIndicators: enabledIndicators
                            )
                            .frame(height: showVolume ? 200 : 280)
                        } else {
                            LineAreaChart(
                                series: series,
                                chartType: .line,
                                selectedPoint: $selectedPoint,
                                enabledIndicators: enabledIndicators
                            )
                            .frame(height: showVolume ? 200 : 280)
                            .task {
                                await fetchOHLCData()
                            }
                        }
                    }

                    // Volume chart
                    if showVolume, let ohlc = ohlcSeries {
                        VolumeChart(series: ohlc)
                            .frame(height: 60)
                    }

                    // RSI/MACD panels
                    if enabledIndicators.contains(.rsi) {
                        RSIPanel(series: series)
                            .frame(height: 80)
                    }

                    if enabledIndicators.contains(.macd) {
                        MACDPanel(series: series)
                            .frame(height: 80)
                    }
                }
                .padding()
            } else {
                ChartPlaceholder()
                    .task {
                        await appState.fetchHistory(symbol: quote.symbol, range: selectedRange)
                    }
            }

            Spacer()
        }
        .onChange(of: selectedRange) { _, newRange in
            Task {
                await appState.fetchHistory(symbol: quote.symbol, range: newRange)
                if chartType == .candlestick || chartType == .ohlc {
                    await fetchOHLCData()
                }
            }
        }
        .onChange(of: chartType) { _, newType in
            if (newType == .candlestick || newType == .ohlc) && ohlcSeries == nil {
                Task { await fetchOHLCData() }
            }
        }
        .sheet(isPresented: $showChartSettings) {
            ChartSettingsSheet(
                enabledIndicators: $enabledIndicators,
                showVolume: $showVolume,
                chartType: $chartType
            )
        }
    }

    private func fetchOHLCData() async {
        do {
            ohlcSeries = try await appState.fetchOHLC(symbol: quote.symbol, range: selectedRange)
        } catch {
            print("Failed to fetch OHLC: \(error)")
        }
    }
}

// MARK: - Chart Toolbar

struct ChartToolbar: View {
    @Binding var chartType: ChartType
    @Binding var showVolume: Bool
    @Binding var showSettings: Bool

    var body: some View {
        HStack {
            // Chart type picker
            Picker("Chart Type", selection: $chartType) {
                ForEach(ChartType.allCases) { type in
                    Image(systemName: type.icon)
                        .tag(type)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 180)

            Spacer()

            // Volume toggle
            Button {
                showVolume.toggle()
            } label: {
                Image(systemName: showVolume ? "chart.bar.fill" : "chart.bar")
                    .foregroundStyle(showVolume ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)

            // Settings button
            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Line/Area Chart

struct LineAreaChart: View {
    let series: TimeSeries
    let chartType: ChartType
    @Binding var selectedPoint: DataPoint?
    let enabledIndicators: Set<IndicatorType>

    private var indicatorData: [IndicatorType: [Double?]] {
        var data: [IndicatorType: [Double?]] = [:]
        let values = series.values

        if enabledIndicators.contains(.sma20) {
            data[.sma20] = TechnicalIndicators.sma(values, period: 20)
        }
        if enabledIndicators.contains(.sma50) {
            data[.sma50] = TechnicalIndicators.sma(values, period: 50)
        }
        if enabledIndicators.contains(.sma200) {
            data[.sma200] = TechnicalIndicators.sma(values, period: 200)
        }
        if enabledIndicators.contains(.ema12) {
            data[.ema12] = TechnicalIndicators.ema(values, period: 12)
        }
        if enabledIndicators.contains(.ema26) {
            data[.ema26] = TechnicalIndicators.ema(values, period: 26)
        }
        if enabledIndicators.contains(.bollingerBands) {
            let bb = TechnicalIndicators.bollingerBands(values)
            data[.bollingerBands] = bb.middle
        }

        return data
    }

    var body: some View {
        Chart {
            // Main price line/area
            ForEach(series.dataPoints) { point in
                if chartType == .area {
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
                }

                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Price", point.value)
                )
                .foregroundStyle(chartColor)
                .interpolationMethod(.catmullRom)
            }

            // Indicator overlays - use series modifier to connect points properly
            ForEach(Array(indicatorData.keys), id: \.self) { indicator in
                if let values = indicatorData[indicator] {
                    ForEach(Array(zip(series.timestamps.indices, series.timestamps)), id: \.0) { index, date in
                        if let value = values[index] {
                            LineMark(
                                x: .value("Date", date),
                                y: .value("Value", value),
                                series: .value("Indicator", indicator.rawValue)
                            )
                            .foregroundStyle(colorForIndicator(indicator))
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                            .interpolationMethod(.catmullRom)
                        }
                    }
                }
            }

            // Selection indicator
            if let selected = selectedPoint {
                RuleMark(x: .value("Date", selected.date))
                    .foregroundStyle(.gray.opacity(0.3))

                PointMark(
                    x: .value("Date", selected.date),
                    y: .value("Price", selected.value)
                )
                .foregroundStyle(chartColor)
                .symbolSize(80)
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month().day())
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) { value in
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
    }

    private var chartColor: Color {
        guard let first = series.values.first, let last = series.values.last else {
            return .blue
        }
        return last >= first ? .green : .red
    }

    private var yDomain: ClosedRange<Double> {
        guard let min = series.minValue, let max = series.maxValue else {
            return 0...100
        }
        let padding = (max - min) * 0.1
        return (min - padding)...(max + padding)
    }

    private func colorForIndicator(_ indicator: IndicatorType) -> Color {
        switch indicator {
        case .sma20: return .orange
        case .sma50: return .blue
        case .sma200: return .purple
        case .ema12: return .cyan
        case .ema26: return .yellow
        case .bollingerBands: return .gray
        default: return .gray
        }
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
        let xPosition = location.x - geometry[proxy.plotFrame!].origin.x
        guard let date: Date = proxy.value(atX: xPosition) else { return }
        let closest = series.dataPoints.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        selectedPoint = closest
    }
}

// MARK: - Candlestick Chart

struct CandlestickChart: View {
    let series: OHLCSeries
    let chartType: ChartType
    let enabledIndicators: Set<IndicatorType>

    var body: some View {
        Chart {
            ForEach(series.candles) { candle in
                if chartType == .candlestick {
                    // Wick (high-low line)
                    RuleMark(
                        x: .value("Date", candle.date),
                        yStart: .value("Low", candle.low),
                        yEnd: .value("High", candle.high)
                    )
                    .foregroundStyle(candle.isBullish ? .green : .red)
                    .lineStyle(StrokeStyle(lineWidth: 1))

                    // Body (open-close rectangle)
                    RectangleMark(
                        x: .value("Date", candle.date),
                        yStart: .value("Open", candle.bodyBottom),
                        yEnd: .value("Close", candle.bodyTop),
                        width: .ratio(0.6)
                    )
                    .foregroundStyle(candle.isBullish ? .green : .red)
                } else {
                    // OHLC bars
                    // Vertical line (high-low)
                    RuleMark(
                        x: .value("Date", candle.date),
                        yStart: .value("Low", candle.low),
                        yEnd: .value("High", candle.high)
                    )
                    .foregroundStyle(candle.isBullish ? .green : .red)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }

            // SMA overlays on candlestick chart
            if enabledIndicators.contains(.sma20) {
                let smaValues = TechnicalIndicators.sma(series.closePrices, period: 20)
                ForEach(Array(zip(series.candles.indices, series.candles)), id: \.0) { index, candle in
                    if let value = smaValues[index] {
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Value", value),
                            series: .value("Indicator", "SMA20")
                        )
                        .foregroundStyle(.orange)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }

            if enabledIndicators.contains(.sma50) {
                let smaValues = TechnicalIndicators.sma(series.closePrices, period: 50)
                ForEach(Array(zip(series.candles.indices, series.candles)), id: \.0) { index, candle in
                    if let value = smaValues[index] {
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Value", value),
                            series: .value("Indicator", "SMA50")
                        )
                        .foregroundStyle(.blue)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }

            if enabledIndicators.contains(.sma200) {
                let smaValues = TechnicalIndicators.sma(series.closePrices, period: 200)
                ForEach(Array(zip(series.candles.indices, series.candles)), id: \.0) { index, candle in
                    if let value = smaValues[index] {
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Value", value),
                            series: .value("Indicator", "SMA200")
                        )
                        .foregroundStyle(.purple)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }

            if enabledIndicators.contains(.ema12) {
                let emaValues = TechnicalIndicators.ema(series.closePrices, period: 12)
                ForEach(Array(zip(series.candles.indices, series.candles)), id: \.0) { index, candle in
                    if let value = emaValues[index] {
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Value", value),
                            series: .value("Indicator", "EMA12")
                        )
                        .foregroundStyle(.cyan)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }

            if enabledIndicators.contains(.ema26) {
                let emaValues = TechnicalIndicators.ema(series.closePrices, period: 26)
                ForEach(Array(zip(series.candles.indices, series.candles)), id: \.0) { index, candle in
                    if let value = emaValues[index] {
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Value", value),
                            series: .value("Indicator", "EMA26")
                        )
                        .foregroundStyle(.yellow)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month().day())
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let price = value.as(Double.self) {
                        Text(formatAxisPrice(price))
                            .font(.caption)
                    }
                }
            }
        }
    }

    private var yDomain: ClosedRange<Double> {
        guard let min = series.minLow, let max = series.maxHigh else {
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
}

// MARK: - Volume Chart

struct VolumeChart: View {
    let series: OHLCSeries

    var body: some View {
        Chart {
            ForEach(series.candles) { candle in
                BarMark(
                    x: .value("Date", candle.date),
                    y: .value("Volume", candle.volume)
                )
                .foregroundStyle(candle.isBullish ? .green.opacity(0.5) : .red.opacity(0.5))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { value in
                AxisValueLabel {
                    if let vol = value.as(Int64.self) {
                        Text(formatVolume(vol))
                            .font(.caption2)
                    }
                }
            }
        }
    }

    private func formatVolume(_ volume: Int64) -> String {
        if volume >= 1_000_000_000 {
            return String(format: "%.1fB", Double(volume) / 1_000_000_000)
        } else if volume >= 1_000_000 {
            return String(format: "%.1fM", Double(volume) / 1_000_000)
        } else if volume >= 1_000 {
            return String(format: "%.1fK", Double(volume) / 1_000)
        }
        return String(volume)
    }
}

// MARK: - RSI Panel

struct RSIPanel: View {
    let series: TimeSeries

    private var rsiValues: [Double?] {
        TechnicalIndicators.rsi(series.values)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("RSI (14)")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Chart {
                // Overbought/oversold zones
                RuleMark(y: .value("Overbought", 70))
                    .foregroundStyle(.red.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))

                RuleMark(y: .value("Oversold", 30))
                    .foregroundStyle(.green.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))

                // RSI line
                ForEach(Array(zip(series.timestamps.indices, series.timestamps)), id: \.0) { index, date in
                    if let value = rsiValues[index] {
                        LineMark(
                            x: .value("Date", date),
                            y: .value("RSI", value),
                            series: .value("Series", "RSI")
                        )
                        .foregroundStyle(.purple)
                        .interpolationMethod(.catmullRom)
                    }
                }
            }
            .chartYScale(domain: 0...100)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [30, 50, 70]) { value in
                    AxisValueLabel {
                        if let v = value.as(Int.self) {
                            Text("\(v)")
                                .font(.caption2)
                        }
                    }
                }
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - MACD Panel

struct MACDPanel: View {
    let series: TimeSeries

    private var macdResult: TechnicalIndicators.MACDResult {
        TechnicalIndicators.macd(series.values)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("MACD (12, 26, 9)")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Chart {
                // Zero line
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(.gray.opacity(0.3))

                // Histogram
                ForEach(Array(zip(series.timestamps.indices, series.timestamps)), id: \.0) { index, date in
                    if let value = macdResult.histogram[index] {
                        BarMark(
                            x: .value("Date", date),
                            y: .value("Histogram", value)
                        )
                        .foregroundStyle(value >= 0 ? .green.opacity(0.5) : .red.opacity(0.5))
                    }
                }

                // MACD line
                ForEach(Array(zip(series.timestamps.indices, series.timestamps)), id: \.0) { index, date in
                    if let value = macdResult.macdLine[index] {
                        LineMark(
                            x: .value("Date", date),
                            y: .value("Value", value),
                            series: .value("Series", "MACD")
                        )
                        .foregroundStyle(.blue)
                        .interpolationMethod(.catmullRom)
                    }
                }

                // Signal line
                ForEach(Array(zip(series.timestamps.indices, series.timestamps)), id: \.0) { index, date in
                    if let value = macdResult.signalLine[index] {
                        LineMark(
                            x: .value("Date", date),
                            y: .value("Value", value),
                            series: .value("Series", "Signal")
                        )
                        .foregroundStyle(.orange)
                        .interpolationMethod(.catmullRom)
                    }
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { _ in
                    AxisGridLine()
                }
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - Chart Settings Sheet

struct ChartSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var enabledIndicators: Set<IndicatorType>
    @Binding var showVolume: Bool
    @Binding var chartType: ChartType

    var body: some View {
        NavigationStack {
            Form {
                Section("Chart Type") {
                    Picker("Type", selection: $chartType) {
                        ForEach(ChartType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section("Volume") {
                    Toggle("Show Volume", isOn: $showVolume)
                }

                Section("Moving Averages") {
                    IndicatorToggle(indicator: .sma20, enabledIndicators: $enabledIndicators)
                    IndicatorToggle(indicator: .sma50, enabledIndicators: $enabledIndicators)
                    IndicatorToggle(indicator: .sma200, enabledIndicators: $enabledIndicators)
                    IndicatorToggle(indicator: .ema12, enabledIndicators: $enabledIndicators)
                    IndicatorToggle(indicator: .ema26, enabledIndicators: $enabledIndicators)
                }

                Section("Oscillators") {
                    IndicatorToggle(indicator: .rsi, enabledIndicators: $enabledIndicators)
                    IndicatorToggle(indicator: .macd, enabledIndicators: $enabledIndicators)
                }
            }
            .navigationTitle("Chart Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 350, height: 500)
        #endif
    }
}

struct IndicatorToggle: View {
    let indicator: IndicatorType
    @Binding var enabledIndicators: Set<IndicatorType>

    var body: some View {
        Toggle(isOn: Binding(
            get: { enabledIndicators.contains(indicator) },
            set: { enabled in
                if enabled {
                    enabledIndicators.insert(indicator)
                } else {
                    enabledIndicators.remove(indicator)
                }
            }
        )) {
            HStack {
                Circle()
                    .fill(colorForIndicator(indicator))
                    .frame(width: 12, height: 12)
                Text(indicator.rawValue)
            }
        }
    }

    private func colorForIndicator(_ indicator: IndicatorType) -> Color {
        switch indicator {
        case .sma20: return .orange
        case .sma50: return .blue
        case .sma200: return .purple
        case .ema12: return .cyan
        case .ema26: return .yellow
        case .bollingerBands: return .gray
        case .rsi: return .purple
        case .macd: return .blue
        }
    }
}

// MARK: - Supporting Views

/// Chart header showing current price and change
struct ChartHeader: View {
    let quote: Quote
    let selectedPoint: DataPoint?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // Symbol and name row
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                SymbolBadge(symbol: quote.symbol, isPositive: quote.isPositive)

                VStack(alignment: .leading, spacing: Spacing.xxxs) {
                    Text(quote.symbol)
                        .font(Typography.sectionHeader)

                    if let name = quote.name {
                        Text(name)
                            .font(Typography.secondary)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
            }

            // Price display with animation
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(displayPrice)
                    .font(Typography.displayMedium)
                    .contentTransition(.numericText())

                // Change badge
                PriceChangeBadge(
                    change: quote.formattedChange,
                    changePercent: quote.formattedChangePercent,
                    isPositive: quote.isPositive,
                    isSelected: false
                )

                Spacer()

                // Selected point date indicator
                if let point = selectedPoint {
                    Text(point.date, style: .date)
                        .font(Typography.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xxs)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(Spacing.md)
        .background(.ultraThinMaterial)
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
        } else {
            return String(format: "$%.4f", value)
        }
    }
}

/// Time range selector with pill design
struct RangeSelector: View {
    @Binding var selectedRange: TimeRange

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            ForEach(TimeRange.allCases, id: \.self) { range in
                Button {
                    withAnimation(AnimationPreset.spring) {
                        selectedRange = range
                    }
                    HapticFeedback.selection()
                } label: {
                    Text(range.rawValue)
                        .font(Typography.caption)
                        .fontWeight(selectedRange == range ? .semibold : .medium)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(
                            selectedRange == range
                                ? Color.accentColor
                                : Color.clear
                        )
                        .foregroundStyle(selectedRange == range ? .white : .secondary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Spacing.xxs)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

/// Placeholder while chart is loading with animated icon
struct ChartPlaceholder: View {
    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
                .symbolEffect(.pulse, options: .repeating, value: isAnimating)

            Text("Loading chart data...")
                .font(Typography.secondary)
                .foregroundStyle(.secondary)

            ProgressView()
                .scaleEffect(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            isAnimating = true
        }
    }
}

// MARK: - AppState Extension

extension AppState {
    /// Fetch OHLC data for candlestick charts
    func fetchOHLC(symbol: String, range: TimeRange) async throws -> OHLCSeries {
        try await yahooClient.fetchOHLC(symbol: symbol, range: range)
    }

    /// Make yahooClient accessible
    internal var yahooClient: YahooFinanceClient {
        _yahooClient
    }
}

#Preview {
    ChartView(
        quote: Quote(
            symbol: "AAPL",
            name: "Apple Inc.",
            price: 189.84,
            change: 2.34,
            changePercent: 1.25,
            volume: nil,
            marketCap: nil,
            high24h: nil,
            low24h: nil,
            open: nil,
            previousClose: nil,
            updatedAt: Date(),
            source: .yahoo
        )
    )
    .environment(AppState())
}
