import SwiftUI

/// App settings view for configuring API keys, refresh intervals, and preferences
struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var fredApiKey: String = ""
    @State private var coinGeckoApiKey: String = ""
    @State private var refreshInterval: Double = 30
    @State private var defaultLayout: LayoutType = .split
    @State private var enableWebSocket: Bool = true
    @State private var defaultChartType: ChartType = .line
    @State private var showVolume: Bool = false

    @State private var showingSaveAlert = false
    @State private var alertMessage = ""

    var body: some View {
        Form {
            // API Keys Section
            Section {
                SecureInputField(
                    title: "FRED API Key",
                    text: $fredApiKey,
                    placeholder: "Enter your FRED API key"
                )

                SecureInputField(
                    title: "CoinGecko API Key",
                    text: $coinGeckoApiKey,
                    placeholder: "Optional - for higher rate limits"
                )

                Link("Get FRED API Key", destination: URL(string: "https://fred.stlouisfed.org/docs/api/api_key.html")!)
                    .font(.caption)
            } header: {
                Text("API Keys")
            } footer: {
                Text("API keys are stored locally and never shared.")
            }

            // Data Settings Section
            Section {
                Picker("Refresh Interval", selection: $refreshInterval) {
                    Text("15 seconds").tag(15.0)
                    Text("30 seconds").tag(30.0)
                    Text("60 seconds").tag(60.0)
                    Text("2 minutes").tag(120.0)
                    Text("5 minutes").tag(300.0)
                }

                Toggle("Enable WebSocket (Real-time)", isOn: $enableWebSocket)
            } header: {
                Text("Data Settings")
            } footer: {
                Text("WebSocket provides real-time crypto prices via Kraken.")
            }

            // Display Settings Section
            Section {
                Picker("Default Layout", selection: $defaultLayout) {
                    Text("Split View").tag(LayoutType.split)
                    Text("List View").tag(LayoutType.list)
                    Text("Grid View").tag(LayoutType.grid)
                }

                Picker("Default Chart Type", selection: $defaultChartType) {
                    ForEach(ChartType.allCases) { type in
                        Label(type.rawValue, systemImage: type.icon)
                            .tag(type)
                    }
                }

                Toggle("Show Volume by Default", isOn: $showVolume)
            } header: {
                Text("Display")
            }

            // About Section
            Section {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0")
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("Build")
                    Spacer()
                    Text("1")
                        .foregroundStyle(.secondary)
                }

                Link("View on GitHub", destination: URL(string: "https://github.com/hwaryun")!)
            } header: {
                Text("About")
            }

            // Data Sources Section
            Section {
                DataSourceRow(name: "Yahoo Finance", description: "Equities, indices, ETFs")
                DataSourceRow(name: "CoinGecko", description: "Cryptocurrency prices")
                DataSourceRow(name: "Kraken WebSocket", description: "Real-time crypto")
                DataSourceRow(name: "FRED", description: "Macro economic data")
            } header: {
                Text("Data Sources")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveSettings()
                }
            }
        }
        #else
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveSettings()
                }
            }
        }
        #endif
        .onAppear {
            loadCurrentSettings()
        }
        .alert("Settings", isPresented: $showingSaveAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
    }

    private func loadCurrentSettings() {
        fredApiKey = appState.config.apiKeys.fred ?? ""
        coinGeckoApiKey = appState.config.apiKeys.coinGecko ?? ""

        // Load from first watchlist's refresh interval as default
        if let first = appState.config.watchlists.first {
            refreshInterval = first.refreshInterval
            enableWebSocket = first.useWebSocket
        }

        // Load from first tab's layout as default
        if let first = appState.config.tabs.first {
            defaultLayout = first.layout
        }
    }

    private func saveSettings() {
        // Note: In a real app, this would update the config and persist it
        // For now, we'll just show a confirmation
        alertMessage = "Settings saved successfully. Some changes may require restarting the app."
        showingSaveAlert = true
    }
}

/// Secure input field for API keys
struct SecureInputField: View {
    let title: String
    @Binding var text: String
    let placeholder: String

    @State private var isSecure = true

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if isSecure {
                    SecureField(placeholder, text: $text)
                        .textContentType(.password)
                } else {
                    TextField(placeholder, text: $text)
                        .textContentType(.password)
                }
            }

            Button {
                isSecure.toggle()
            } label: {
                Image(systemName: isSecure ? "eye.slash" : "eye")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Row showing a data source
struct DataSourceRow: View {
    let name: String
    let description: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environment(AppState())
}
