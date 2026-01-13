import SwiftUI

/// Main content view with tab navigation
struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    // Use optional selection for proper iOS navigation behavior
    @State private var selectedTabOptional: String?

    var body: some View {
        @Bindable var state = appState

        NavigationSplitView(columnVisibility: $columnVisibility) {
            // Sidebar with tabs
            List(appState.config.tabs, id: \.name, selection: $selectedTabOptional) { tab in
                Label(tab.name, systemImage: iconForTab(tab.name))
            }
            .navigationTitle("Hwaryun")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 150, ideal: 180)
            #endif
        } detail: {
            // Main content area - shown when a tab is selected
            TabContentView()
        }
        .onAppear {
            // Initialize selection from AppState
            selectedTabOptional = appState.selectedTab
        }
        .onChange(of: selectedTabOptional) { _, newValue in
            // Sync selection to AppState
            if let newValue = newValue {
                state.selectedTab = newValue
            }
        }
        .task {
            appState.startFetching()
        }
    }

    private func iconForTab(_ name: String) -> String {
        switch name {
        case "Equities":
            return "chart.line.uptrend.xyaxis"
        case "Crypto":
            return "bitcoinsign.circle"
        case "Macro":
            return "globe"
        default:
            return "list.bullet"
        }
    }
}

/// Content view for the selected tab
struct TabContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        let tab = appState.config.tabs.first { $0.name == appState.selectedTab }

        NavigationStack {
            VStack(spacing: 0) {
                // Status bar
                StatusBar()

                // Main content based on layout - takes remaining space
                Group {
                    switch tab?.layout {
                    case .split:
                        SplitLayoutView()
                    case .list:
                        ListLayoutView()
                    case .grid:
                        GridLayoutView()
                    case .macro:
                        MacroDataView()
                    case .none:
                        Text("Select a tab")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(appState.selectedTab)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationDestination(for: String.self) { symbol in
                SymbolDetailView(symbol: symbol)
            }
        }
    }
}

/// Status bar showing connection status and last update
struct StatusBar: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: Spacing.sm) {
            // WebSocket status indicator with pill design
            StatusPill(status: appState.webSocketStatus)

            Spacer()

            // Loading indicator with subtle animation
            if appState.isLoading {
                HStack(spacing: Spacing.xs) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Updating...")
                        .font(Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Error message with icon
            if let error = appState.errorMessage {
                HStack(spacing: Spacing.xxs) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                    Text(error)
                        .font(Typography.caption)
                }
                .foregroundStyle(FinancialColor.loss)
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .background(.ultraThinMaterial)
    }
}

/// Connection status pill indicator
struct StatusPill: View {
    let status: WebSocketStatus

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
                .shadow(color: statusColor.opacity(0.5), radius: 4)

            Text(statusText)
                .font(Typography.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xxs)
        .background(statusColor.opacity(0.1))
        .clipShape(Capsule())
    }

    private var statusColor: Color {
        switch status {
        case .connected:
            return FinancialColor.gain
        case .connecting, .reconnecting:
            return .yellow
        case .disconnected:
            return FinancialColor.loss
        }
    }

    private var statusText: String {
        switch status {
        case .connected:
            return "Live"
        case .connecting:
            return "Connecting..."
        case .reconnecting(let attempt):
            return "Retry \(attempt)"
        case .disconnected:
            return "Offline"
        }
    }
}

#Preview {
    ContentView()
        .environment(AppState())
}
