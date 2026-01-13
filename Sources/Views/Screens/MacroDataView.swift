import SwiftUI
import Charts

/// View for displaying macro economic data from FRED
struct MacroDataView: View {
    @Environment(AppState.self) private var appState
    @State private var macroOverview: MacroOverview?
    @State private var yieldCurveData: [YieldCurvePoint] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedIndicator: FREDClient.SeriesID?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Yield Curve Section
                YieldCurveSection(data: yieldCurveData, overview: macroOverview)

                // Key Rates Section
                KeyRatesSection(overview: macroOverview)

                // Economic Indicators Section
                EconomicIndicatorsSection(overview: macroOverview)

                if let error = errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding()
                }
            }
            .padding()
        }
        .navigationTitle("Macro")
        .overlay {
            if isLoading && macroOverview == nil {
                ProgressView("Loading macro data...")
            }
        }
        .refreshable {
            await loadMacroData()
        }
        .task {
            await loadMacroData()
        }
    }

    private func loadMacroData() async {
        guard let fredClient = appState.fredClient else {
            errorMessage = "FRED API key not configured"
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            macroOverview = try await fredClient.fetchMacroOverview()

            // Build yield curve data
            if let overview = macroOverview {
                var points: [YieldCurvePoint] = []
                if let y2 = overview.treasuryYield2Y {
                    points.append(YieldCurvePoint(maturity: "2Y", yield: y2, years: 2))
                }
                if let y10 = overview.treasuryYield10Y {
                    points.append(YieldCurvePoint(maturity: "10Y", yield: y10, years: 10))
                }
                if let y30 = overview.treasuryYield30Y {
                    points.append(YieldCurvePoint(maturity: "30Y", yield: y30, years: 30))
                }
                yieldCurveData = points
            }
        } catch {
            errorMessage = "Failed to load macro data: \(error.localizedDescription)"
        }

        isLoading = false
    }
}

// MARK: - Yield Curve Section

struct YieldCurveSection: View {
    let data: [YieldCurvePoint]
    let overview: MacroOverview?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Treasury Yield Curve")
                    .font(.headline)

                Spacer()

                if let overview = overview, let spread = overview.yieldCurveSpread {
                    HStack(spacing: 4) {
                        Text(String(format: "Spread: %.2f%%", spread))
                            .font(.caption)
                        if overview.isYieldCurveInverted {
                            Text("INVERTED")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.red.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }
                }
            }

            if !data.isEmpty {
                Chart(data) { point in
                    LineMark(
                        x: .value("Maturity", point.years),
                        y: .value("Yield", point.yield)
                    )
                    .foregroundStyle(curveColor)
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("Maturity", point.years),
                        y: .value("Yield", point.yield)
                    )
                    .foregroundStyle(curveColor)
                    .annotation(position: .top) {
                        VStack(spacing: 2) {
                            Text(point.maturity)
                                .font(.caption2)
                            Text(String(format: "%.2f%%", point.yield))
                                .font(.caption.monospacedDigit())
                        }
                    }

                    AreaMark(
                        x: .value("Maturity", point.years),
                        y: .value("Yield", point.yield)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [curveColor.opacity(0.3), curveColor.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis {
                    AxisMarks(values: [2, 10, 30]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let years = value.as(Int.self) {
                                Text("\(years)Y")
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let yield = value.as(Double.self) {
                                Text(String(format: "%.1f%%", yield))
                                    .font(.caption)
                            }
                        }
                    }
                }
                .frame(height: 200)
            } else {
                Text("No yield curve data available")
                    .foregroundStyle(.secondary)
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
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

    private var curveColor: Color {
        guard let overview = overview else { return .blue }
        return overview.isYieldCurveInverted ? .red : .green
    }
}

// MARK: - Key Rates Section

struct KeyRatesSection: View {
    let overview: MacroOverview?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Key Rates")
                .font(.headline)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 16) {
                RateCard(
                    title: "2Y Treasury",
                    value: overview?.treasuryYield2Y,
                    unit: "%",
                    icon: "chart.line.uptrend.xyaxis"
                )
                RateCard(
                    title: "10Y Treasury",
                    value: overview?.treasuryYield10Y,
                    unit: "%",
                    icon: "chart.line.uptrend.xyaxis"
                )
                RateCard(
                    title: "30Y Treasury",
                    value: overview?.treasuryYield30Y,
                    unit: "%",
                    icon: "chart.line.uptrend.xyaxis"
                )
                RateCard(
                    title: "Fed Funds Rate",
                    value: overview?.fedFundsRate,
                    unit: "%",
                    icon: "building.columns"
                )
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
}

// MARK: - Economic Indicators Section

struct EconomicIndicatorsSection: View {
    let overview: MacroOverview?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Economic Indicators")
                .font(.headline)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 16) {
                RateCard(
                    title: "Unemployment",
                    value: overview?.unemploymentRate,
                    unit: "%",
                    icon: "person.2"
                )
                RateCard(
                    title: "10Y-2Y Spread",
                    value: overview?.yieldCurveSpread,
                    unit: "%",
                    icon: "arrow.left.arrow.right",
                    isNegativeBad: true
                )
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
}

// MARK: - Rate Card

struct RateCard: View {
    let title: String
    let value: Double?
    let unit: String
    let icon: String
    var isNegativeBad: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let value = value {
                Text(String(format: "%.2f%@", value, unit))
                    .font(.title2.monospacedDigit())
                    .fontWeight(.semibold)
                    .foregroundStyle(valueColor(value))
            } else {
                Text("--")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        #if os(macOS)
        .background(Color(nsColor: .windowBackgroundColor))
        #else
        .background(Color(.tertiarySystemBackground))
        #endif
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func valueColor(_ value: Double) -> Color {
        if isNegativeBad && value < 0 {
            return .red
        }
        return .primary
    }
}

// MARK: - Supporting Types

struct YieldCurvePoint: Identifiable {
    let id = UUID()
    let maturity: String
    let yield: Double
    let years: Int
}

#Preview {
    NavigationStack {
        MacroDataView()
    }
    .environment(AppState())
}
