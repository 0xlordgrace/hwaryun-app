import SwiftUI

/// View for managing watchlists - add, remove, reorder symbols
struct WatchlistEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var editingWatchlist: Watchlist?
    @State private var showingAddWatchlist = false
    @State private var showingDeleteConfirmation = false
    @State private var watchlistToDelete: Watchlist?

    var body: some View {
        List {
            ForEach(appState.config.watchlists) { watchlist in
                WatchlistEditorSection(
                    watchlist: watchlist,
                    onEdit: { editingWatchlist = watchlist },
                    onDelete: {
                        watchlistToDelete = watchlist
                        showingDeleteConfirmation = true
                    }
                )
            }
        }
        #if os(macOS)
        .listStyle(.sidebar)
        #else
        .listStyle(.insetGrouped)
        #endif
        .navigationTitle("Watchlists")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingAddWatchlist = true
                } label: {
                    Label("Add Watchlist", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editingWatchlist) { watchlist in
            NavigationStack {
                WatchlistSymbolEditor(watchlist: watchlist)
            }
        }
        .sheet(isPresented: $showingAddWatchlist) {
            NavigationStack {
                NewWatchlistView()
            }
        }
        .alert("Delete Watchlist?", isPresented: $showingDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                if let watchlist = watchlistToDelete {
                    deleteWatchlist(watchlist)
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            if let watchlist = watchlistToDelete {
                Text("Are you sure you want to delete \"\(watchlist.name)\"? This action cannot be undone.")
            }
        }
    }

    private func deleteWatchlist(_ watchlist: Watchlist) {
        // Note: In a full implementation, this would persist the change
        print("Would delete watchlist: \(watchlist.name)")
    }
}

/// Section showing a single watchlist for editing
struct WatchlistEditorSection: View {
    let watchlist: Watchlist
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Section {
            ForEach(watchlist.symbols, id: \.self) { symbol in
                HStack {
                    Text(symbol)
                        .font(.body.monospaced())
                    Spacer()
                }
            }

            if watchlist.symbols.isEmpty {
                Text("No symbols")
                    .foregroundStyle(.secondary)
                    .italic()
            }
        } header: {
            HStack {
                Image(systemName: "list.bullet")
                Text(watchlist.name)
                Spacer()
                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label("Edit Symbols", systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Delete Watchlist", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        } footer: {
            Text("\(watchlist.symbols.count) symbols")
        }
    }
}

/// Editor for symbols within a watchlist
struct WatchlistSymbolEditor: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let watchlist: Watchlist

    @State private var symbols: [String]
    @State private var showingSearch = false
    @State private var newSymbol = ""

    init(watchlist: Watchlist) {
        self.watchlist = watchlist
        self._symbols = State(initialValue: watchlist.symbols)
    }

    var body: some View {
        List {
            Section {
                ForEach(symbols, id: \.self) { symbol in
                    HStack {
                        Text(symbol)
                            .font(.body.monospaced())
                        Spacer()
                    }
                }
                .onMove(perform: moveSymbols)
                .onDelete(perform: deleteSymbols)
            } header: {
                Text("Symbols")
            } footer: {
                Text("Drag to reorder. Swipe to delete.")
            }

            Section {
                HStack {
                    TextField("Enter symbol", text: $newSymbol)
                        #if os(iOS)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        #endif
                        .onSubmit {
                            addSymbol()
                        }

                    Button {
                        addSymbol()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                    .disabled(newSymbol.isEmpty)
                }

                Button {
                    showingSearch = true
                } label: {
                    Label("Search for Symbol", systemImage: "magnifyingglass")
                }
            } header: {
                Text("Add Symbol")
            }
        }
        #if os(macOS)
        .listStyle(.sidebar)
        #else
        .listStyle(.insetGrouped)
        #endif
        .navigationTitle(watchlist.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    saveChanges()
                    dismiss()
                }
            }

            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }

            #if os(iOS)
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
            #endif
        }
        .sheet(isPresented: $showingSearch) {
            NavigationStack {
                SearchView()
            }
        }
    }

    private func moveSymbols(from source: IndexSet, to destination: Int) {
        symbols.move(fromOffsets: source, toOffset: destination)
    }

    private func deleteSymbols(at offsets: IndexSet) {
        symbols.remove(atOffsets: offsets)
    }

    private func addSymbol() {
        let symbol = newSymbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !symbol.isEmpty, !symbols.contains(symbol) else { return }
        symbols.append(symbol)
        newSymbol = ""
    }

    private func saveChanges() {
        // Note: In a full implementation, this would persist changes
        print("Would save symbols for \(watchlist.name): \(symbols)")
    }
}

/// View for creating a new watchlist
struct NewWatchlistView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var useWebSocket = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)

                Toggle("Real-time Updates", isOn: $useWebSocket)
            } header: {
                Text("Watchlist Details")
            } footer: {
                Text("Real-time updates use WebSocket for crypto symbols.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("New Watchlist")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Create") {
                    createWatchlist()
                    dismiss()
                }
                .disabled(name.isEmpty)
            }

            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }
        }
    }

    private func createWatchlist() {
        // Note: In a full implementation, this would persist the new watchlist
        let id = name.lowercased().replacingOccurrences(of: " ", with: "-")
        let newWatchlist = Watchlist(
            id: id,
            name: name,
            symbols: [],
            refreshInterval: 30,
            useWebSocket: useWebSocket
        )
        print("Would create watchlist: \(newWatchlist)")
    }
}

// MARK: - Layout Type Extensions

extension LayoutType {
    var icon: String {
        switch self {
        case .split: return "rectangle.split.2x1"
        case .list: return "list.bullet"
        case .grid: return "square.grid.2x2"
        case .macro: return "chart.line.uptrend.xyaxis"
        }
    }

    var displayName: String {
        switch self {
        case .split: return "Split View"
        case .list: return "List View"
        case .grid: return "Grid View"
        case .macro: return "Macro View"
        }
    }
}

#Preview {
    NavigationStack {
        WatchlistEditorView()
    }
    .environment(AppState())
}
