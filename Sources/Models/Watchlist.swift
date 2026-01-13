import Foundation

/// A watchlist containing a list of symbols to track
struct Watchlist: Identifiable, Codable, Sendable {
    let id: String
    let name: String
    let symbols: [String]
    let refreshInterval: TimeInterval
    let useWebSocket: Bool

    init(id: String, name: String, symbols: [String], refreshInterval: TimeInterval = 30, useWebSocket: Bool = false) {
        self.id = id
        self.name = name
        self.symbols = symbols
        self.refreshInterval = refreshInterval
        self.useWebSocket = useWebSocket
    }
}

/// Tab configuration
struct TabConfig: Identifiable, Codable, Sendable {
    var id: String { name }
    let name: String
    let watchlistIds: [String]
    let layout: LayoutType
}

/// Layout type for tabs
enum LayoutType: String, Codable, Sendable, CaseIterable, Identifiable {
    case list = "list"
    case split = "split"
    case grid = "grid"
    case macro = "macro"  // Special layout for FRED macro data

    var id: String { rawValue }
}

/// App configuration
struct AppConfig: Codable, Sendable {
    let watchlists: [Watchlist]
    let tabs: [TabConfig]
    let apiKeys: APIKeys

    struct APIKeys: Codable, Sendable {
        let fred: String?
        let coinGecko: String?
    }

    /// Default configuration
    static var `default`: AppConfig {
        AppConfig(
            watchlists: [
                Watchlist(
                    id: "indices",
                    name: "Indices",
                    symbols: ["^GSPC", "^NDX", "^DJI", "^RUT", "^VIX"],
                    refreshInterval: 60
                ),
                Watchlist(
                    id: "tech_stocks",
                    name: "Tech Stocks",
                    symbols: ["AAPL", "MSFT", "GOOGL", "AMZN", "NVDA", "META", "TSLA"],
                    refreshInterval: 60
                ),
                Watchlist(
                    id: "crypto",
                    name: "Crypto L1",
                    symbols: ["BTC-USD", "ETH-USD", "SOL-USD", "BNB-USD"],
                    refreshInterval: 30,
                    useWebSocket: true
                ),
                // Metals - Spot prices (futures)
                Watchlist(
                    id: "metals_spot",
                    name: "Spot Metals",
                    symbols: ["GC=F", "SI=F", "PL=F", "PA=F", "HG=F"],
                    refreshInterval: 60
                ),
                // Metals - ETFs for easier trading
                Watchlist(
                    id: "metals_etf",
                    name: "Metal ETFs",
                    symbols: ["GLD", "SLV", "PPLT", "PALL", "CPER", "URA"],
                    refreshInterval: 60
                ),
                // Mining stocks
                Watchlist(
                    id: "miners",
                    name: "Miners",
                    symbols: ["GDX", "NEM", "GOLD", "WPM", "FCX", "CCJ", "RIO", "BHP"],
                    refreshInterval: 120
                ),
            ],
            tabs: [
                TabConfig(name: "Equities", watchlistIds: ["indices", "tech_stocks"], layout: .split),
                TabConfig(name: "Crypto", watchlistIds: ["crypto"], layout: .split),
                TabConfig(name: "Metals", watchlistIds: ["metals_spot", "metals_etf", "miners"], layout: .split),
                TabConfig(name: "Macro", watchlistIds: [], layout: .macro),
            ],
            apiKeys: APIKeys.load()
        )
    }
}

// MARK: - API Keys Loading

extension AppConfig.APIKeys {
    /// Load API keys from config file or environment
    static func load() -> AppConfig.APIKeys {
        // Try config file first, then environment variables
        if let fileKeys = loadFromConfigFile() {
            return fileKeys
        }

        // Fall back to environment variables
        return AppConfig.APIKeys(
            fred: ProcessInfo.processInfo.environment["FRED_API_KEY"],
            coinGecko: ProcessInfo.processInfo.environment["COINGECKO_API_KEY"]
        )
    }

    /// Load from config file
    private static func loadFromConfigFile() -> AppConfig.APIKeys? {
        // First, try loading from SPM module bundle (for Swift Package resources)
        if let bundleURL = Bundle.module.url(forResource: "config", withExtension: "json"),
           let data = try? Data(contentsOf: bundleURL),
           let config = try? JSONDecoder().decode(ConfigFile.self, from: data) {
            print("[Config] Loaded API keys from module bundle: \(bundleURL.path)")
            return AppConfig.APIKeys(
                fred: config.api_keys?.fred,
                coinGecko: config.api_keys?.coingecko
            )
        }

        // Try main bundle (for Xcode projects)
        if let bundleURL = Bundle.main.url(forResource: "config", withExtension: "json"),
           let data = try? Data(contentsOf: bundleURL),
           let config = try? JSONDecoder().decode(ConfigFile.self, from: data) {
            print("[Config] Loaded API keys from main bundle: \(bundleURL.path)")
            return AppConfig.APIKeys(
                fred: config.api_keys?.fred,
                coinGecko: config.api_keys?.coingecko
            )
        }

        // Build list of paths to check
        var configPaths: [String] = []

        #if os(iOS)
        // iOS: Check app's Documents directory
        if let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            configPaths.append(documentsURL.appendingPathComponent("config.json").path)
        }
        // iOS: Check app container
        configPaths.append(NSHomeDirectory() + "/config.json")
        #else
        // macOS: Check user config directories
        configPaths.append(NSHomeDirectory() + "/.config/hwaryun/config.json")
        configPaths.append(NSHomeDirectory() + "/.hwaryun.json")
        configPaths.append(FileManager.default.currentDirectoryPath + "/config.json")

        // Add executable directory path (works when running from Xcode or command line)
        if let executablePath = Bundle.main.executablePath {
            let execDir = (executablePath as NSString).deletingLastPathComponent
            configPaths.insert(execDir + "/config.json", at: 0)
            let parentDir = (execDir as NSString).deletingLastPathComponent
            configPaths.insert(parentDir + "/config.json", at: 1)
        }
        #endif

        print("[Config] Searching for config in paths:")
        for (index, path) in configPaths.enumerated() {
            let exists = FileManager.default.fileExists(atPath: path)
            print("[Config]   \(index + 1). \(path) (\(exists ? "exists" : "not found"))")
        }

        for path in configPaths {
            if let data = FileManager.default.contents(atPath: path),
               let config = try? JSONDecoder().decode(ConfigFile.self, from: data) {
                print("[Config] Loaded API keys from: \(path)")
                return AppConfig.APIKeys(
                    fred: config.api_keys?.fred,
                    coinGecko: config.api_keys?.coingecko
                )
            }
        }

        print("[Config] No config file found, falling back to environment variables")
        return nil
    }
}

/// Config file structure (matches JSON format)
private struct ConfigFile: Codable {
    let api_keys: ConfigAPIKeys?

    struct ConfigAPIKeys: Codable {
        let fred: String?
        let coingecko: String?
    }
}
