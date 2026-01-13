import SwiftUI

/// View for searching and discovering symbols
struct SearchView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var selectedWatchlistId: String?
    @State private var showingAddConfirmation = false
    @State private var addedSymbol: String?

    private var watchlists: [Watchlist] {
        appState.config.watchlists
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            SearchBar(text: $searchText, isSearching: $isSearching) {
                Task { await performSearch() }
            }
            .padding()

            Divider()

            // Results
            if isSearching {
                Spacer()
                ProgressView("Searching...")
                Spacer()
            } else if let error = errorMessage {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(error)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else if searchResults.isEmpty && !searchText.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No results found")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else if searchResults.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Search for stocks, ETFs, indices, or crypto")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    // Popular symbols
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Popular")
                            .font(.headline)
                            .padding(.top)

                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: 8) {
                            ForEach(popularSymbols, id: \.self) { symbol in
                                Button {
                                    searchText = symbol
                                    Task { await performSearch() }
                                } label: {
                                    Text(symbol)
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        #if os(macOS)
                                        .background(Color(nsColor: .controlBackgroundColor))
                                        #else
                                        .background(Color(.secondarySystemBackground))
                                        #endif
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding()
                }
                Spacer()
            } else {
                List(searchResults) { result in
                    SearchResultRow(result: result, watchlists: watchlists) { watchlistId in
                        addSymbolToWatchlist(result.symbol, watchlistId: watchlistId)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Search")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }
        }
        #endif
        .alert("Symbol Added", isPresented: $showingAddConfirmation) {
            Button("OK") { }
        } message: {
            if let symbol = addedSymbol {
                Text("\(symbol) has been added to your watchlist.")
            }
        }
    }

    private var popularSymbols: [String] {
        ["AAPL", "MSFT", "GOOGL", "AMZN", "TSLA", "NVDA", "BTC-USD", "ETH-USD", "SPY"]
    }

    private func performSearch() async {
        guard !searchText.isEmpty else {
            searchResults = []
            return
        }

        isSearching = true
        errorMessage = nil

        do {
            searchResults = try await appState.searchSymbols(query: searchText)
        } catch {
            errorMessage = "Failed to search: \(error.localizedDescription)"
            searchResults = []
        }

        isSearching = false
    }

    private func addSymbolToWatchlist(_ symbol: String, watchlistId: String) {
        // Note: In a full implementation, this would persist the change
        // For now, we show confirmation
        addedSymbol = symbol
        showingAddConfirmation = true
    }
}

/// Search bar component
struct SearchBar: View {
    @Binding var text: String
    @Binding var isSearching: Bool
    let onSubmit: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Search symbols...", text: $text)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .onSubmit(onSubmit)
                    #if os(iOS)
                    .autocapitalization(.allCharacters)
                    .disableAutocorrection(true)
                    #endif

                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            #if os(macOS)
            .background(Color(nsColor: .controlBackgroundColor))
            #else
            .background(Color(.secondarySystemBackground))
            #endif
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if isFocused || !text.isEmpty {
                Button("Search") {
                    onSubmit()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .onAppear {
            isFocused = true
        }
    }
}

/// Row showing a search result
struct SearchResultRow: View {
    let result: SearchResult
    let watchlists: [Watchlist]
    let onAdd: (String) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: result.typeIcon)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.symbol)
                    .font(.headline)
                Text(result.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 8) {
                Text(result.exchange)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    #if os(macOS)
                    .background(Color(nsColor: .controlBackgroundColor))
                    #else
                    .background(Color(.tertiarySystemBackground))
                    #endif
                    .clipShape(Capsule())

                Menu {
                    ForEach(watchlists) { watchlist in
                        Button {
                            onAdd(watchlist.id)
                        } label: {
                            Label(watchlist.name, systemImage: "plus")
                        }
                    }
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.title2)
                        .foregroundStyle(.blue)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - AppState Extension

extension AppState {
    /// Search for symbols
    func searchSymbols(query: String) async throws -> [SearchResult] {
        try await _yahooClient.searchSymbols(query: query)
    }
}

#Preview {
    NavigationStack {
        SearchView()
    }
    .environment(AppState())
}
