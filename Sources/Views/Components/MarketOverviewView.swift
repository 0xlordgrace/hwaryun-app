import SwiftUI
import Charts

/// View showing global market overview data
struct MarketOverviewView: View {
    @Environment(AppState.self) private var appState
    @State private var globalData: GlobalMarketData?
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Crypto Market Overview")
                    .font(.headline)

                Spacer()

                if isLoading {
                    ProgressView()
                        .scaleEffect(0.8)
                }

                Button {
                    Task { await loadGlobalData() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
            }

            if let data = globalData {
                LazyVGrid(columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ], spacing: 12) {
                    MarketStatCard(
                        title: "Total Market Cap",
                        value: data.formattedMarketCap,
                        icon: "globe",
                        color: .blue
                    )

                    MarketStatCard(
                        title: "BTC Dominance",
                        value: String(format: "%.1f%%", data.btcDominance),
                        icon: "bitcoinsign.circle",
                        color: .orange
                    )

                    MarketStatCard(
                        title: "ETH Dominance",
                        value: String(format: "%.1f%%", data.ethDominance),
                        icon: "diamond",
                        color: .purple
                    )
                }

                // Dominance chart
                DominanceChart(btc: data.btcDominance, eth: data.ethDominance)
                    .frame(height: 120)
            } else if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            } else {
                Text("Pull to refresh or tap reload to load market data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            }
        }
        .padding()
        #if os(macOS)
        .background(Color(nsColor: .controlBackgroundColor))
        #else
        .background(Color(.secondarySystemBackground))
        #endif
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .task {
            await loadGlobalData()
        }
    }

    private func loadGlobalData() async {
        isLoading = true
        errorMessage = nil

        do {
            globalData = try await appState.fetchGlobalMarketData()
        } catch {
            errorMessage = "Failed to load market data"
        }

        isLoading = false
    }
}

/// Card showing a market statistic
struct MarketStatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Spacer()
            }

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.title3.monospacedDigit())
                .fontWeight(.semibold)
        }
        .padding()
        #if os(macOS)
        .background(Color(nsColor: .windowBackgroundColor))
        #else
        .background(Color(.tertiarySystemBackground))
        #endif
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Pie chart showing BTC/ETH/Other dominance
struct DominanceChart: View {
    let btc: Double
    let eth: Double

    private var other: Double { max(100 - btc - eth, 0) }

    private var data: [DominanceData] {
        [
            DominanceData(name: "BTC", value: btc, color: .orange),
            DominanceData(name: "ETH", value: eth, color: .purple),
            DominanceData(name: "Other", value: other, color: .gray)
        ]
    }

    var body: some View {
        HStack(spacing: 20) {
            // Pie chart
            Chart(data) { item in
                SectorMark(
                    angle: .value("Value", item.value),
                    innerRadius: .ratio(0.6),
                    angularInset: 1
                )
                .foregroundStyle(item.color)
            }
            .frame(width: 100, height: 100)

            // Legend
            VStack(alignment: .leading, spacing: 8) {
                ForEach(data) { item in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 10, height: 10)
                        Text(item.name)
                            .font(.caption)
                        Spacer()
                        Text(String(format: "%.1f%%", item.value))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
    }
}

struct DominanceData: Identifiable {
    let id = UUID()
    let name: String
    let value: Double
    let color: Color
}

// MARK: - AppState Extension

extension AppState {
    /// Fetch global market data
    func fetchGlobalMarketData() async throws -> GlobalMarketData {
        try await _coinGeckoClient.fetchGlobalData()
    }
}
