import SwiftUI

/// Main content view with tab navigation
struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var columnVisibility: NavigationSplitViewVisibility = .doubleColumn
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
        HStack {
            // WebSocket status indicator
            HStack(spacing: 4) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)

                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Loading indicator
            if appState.isLoading {
                ProgressView()
                    .scaleEffect(0.7)
            }

            // Error message
            if let error = appState.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var statusColor: Color {
        switch appState.webSocketStatus {
        case .connected:
            return .green
        case .connecting, .reconnecting:
            return .yellow
        case .disconnected:
            return .red
        }
    }

    private var statusText: String {
        switch appState.webSocketStatus {
        case .connected:
            return "Live"
        case .connecting:
            return "Connecting..."
        case .reconnecting(let attempt):
            return "Reconnecting (\(attempt))..."
        case .disconnected:
            return "Disconnected"
        }
    }
}

#Preview {
    ContentView()
        .environment(AppState())
}
