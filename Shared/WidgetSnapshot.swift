import Foundation

struct WidgetQuotaWindow: Codable {
    var percent: Double
    var resetsAt: Date?
}

struct WidgetBalanceAccount: Codable, Identifiable {
    var currency: String
    var totalBalance: Double
    var grantedBalance: Double
    var toppedUpBalance: Double
    var id: String { currency }
}

struct WidgetSnapshot: Codable {
    var rolling: WidgetQuotaWindow?
    var weekly: WidgetQuotaWindow?
    var monthly: WidgetQuotaWindow?
    var openCodeStatus: String?

    var deepSeekAccounts: [WidgetBalanceAccount]
    var deepSeekAvailable: Bool?
    var deepSeekTodayUSD: Double?
    var deepSeekTodayRequests: Int?
    var deepSeekStatus: String?

    var chatGPTMemberActive: Bool
    var chatGPTFiveHour: WidgetQuotaWindow?
    var chatGPTWeekly: WidgetQuotaWindow?
    var chatGPTPlan: String?
    var chatGPTUsageStatus: String?
    var chatGPTUsageHint: String?
    var updatedAt: Date?

    static let empty = WidgetSnapshot(
        rolling: nil,
        weekly: nil,
        monthly: nil,
        openCodeStatus: "等待主程序同步",
        deepSeekAccounts: [],
        deepSeekAvailable: nil,
        deepSeekTodayUSD: nil,
        deepSeekTodayRequests: nil,
        deepSeekStatus: "等待主程序同步",
        chatGPTMemberActive: false,
        chatGPTFiveHour: nil,
        chatGPTWeekly: nil,
        chatGPTPlan: nil,
        chatGPTUsageStatus: "等待 OpenAI Codex 登录",
        chatGPTUsageHint: nil,
        updatedAt: nil
    )
}
