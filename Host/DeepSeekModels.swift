import Foundation

struct DeepSeekBalanceAccount: Codable, Equatable, Identifiable {
    var currency: String
    var totalBalance: Double
    var grantedBalance: Double
    var toppedUpBalance: Double
    var id: String { currency }
}

struct DeepSeekBalance: Codable, Equatable {
    var isAvailable: Bool?
    var accounts: [DeepSeekBalanceAccount]
    var fetchedAt: Date
}

struct DeepSeekDailyUsage: Equatable {
    /// Sum of OpenCode's per-assistant `cost` values for providerID=deepseek today.
    var estimatedCostUSD: Double
    var assistantMessages: Int
    var fetchedAt: Date
}

struct DeepSeekFailure: Error, Equatable {
    var title: String
    var hint: String
    var isTransient: Bool = false
}

enum DeepSeekPhase: Equatable {
    case loading
    case live
    case noAPIKey
    case stale(DeepSeekFailure)
    case failed(DeepSeekFailure)
}
