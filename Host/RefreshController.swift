import Combine
import Foundation
import WidgetKit

@MainActor
final class RefreshController: ObservableObject {
    @Published private(set) var snapshot: WidgetSnapshot
    @Published private(set) var statusText: String
    @Published private(set) var isRefreshing = false

    private var timer: Timer?

    init() {
        snapshot = WidgetSnapshotStore.read()
        statusText = WidgetSnapshotStore.isAvailable
            ? "WidgetKit 主程序已就绪"
            : "App Group 尚未授权；请在 Xcode 中配置签名"
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.refresh() }
        }
        Task { @MainActor [weak self] in await self?.refresh() }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var next = snapshot
        next.updatedAt = Date()

        switch await QuotaService.fetchQuota() {
        case .success(let usage):
            next.rolling = usage.rolling.map { WidgetQuotaWindow(percent: $0.clampedPercent, resetsAt: $0.resetsAt) }
            next.weekly = usage.weekly.map { WidgetQuotaWindow(percent: $0.clampedPercent, resetsAt: $0.resetsAt) }
            next.monthly = usage.monthly.map { WidgetQuotaWindow(percent: $0.clampedPercent, resetsAt: $0.resetsAt) }
            next.openCodeStatus = "已同步"
        case .failure(let failure):
            next.openCodeStatus = failure.title
        }

        switch await ChatGPTQuotaService.fetchQuota() {
        case .success(let usage):
            next.chatGPTFiveHour = usage.fiveHour.map {
                WidgetQuotaWindow(percent: $0.clampedPercent, resetsAt: $0.resetsAt)
            }
            next.chatGPTWeekly = usage.weekly.map {
                WidgetQuotaWindow(percent: $0.clampedPercent, resetsAt: $0.resetsAt)
            }
            next.chatGPTPlan = usage.plan
            next.chatGPTUsageStatus = "额度已同步"
            next.chatGPTUsageHint = nil
            if let plan = usage.plan?.lowercased(),
               !["free", "guest"].contains(plan) {
                next.chatGPTMemberActive = true
            }
        case .failure(let failure):
            next.chatGPTUsageStatus = failure.title
            next.chatGPTUsageHint = failure.hint
            if !failure.isTransient {
                next.chatGPTFiveHour = nil
                next.chatGPTWeekly = nil
                next.chatGPTPlan = nil
            }
        }

        if let key = DeepSeekService.loadAPIKey() {
            switch await DeepSeekService.fetchBalance(apiKey: key) {
            case .success(let balance):
                next.deepSeekAccounts = balance.accounts.map {
                    WidgetBalanceAccount(
                        currency: $0.currency,
                        totalBalance: $0.totalBalance,
                        grantedBalance: $0.grantedBalance,
                        toppedUpBalance: $0.toppedUpBalance
                    )
                }
                next.deepSeekAvailable = balance.isAvailable
                next.deepSeekStatus = "已同步"
            case .failure(let failure):
                next.deepSeekStatus = failure.title
            }
        } else {
            next.deepSeekStatus = "未配置 DeepSeek API Key"
        }

        switch DeepSeekService.loadTodayUsage() {
        case .success(let usage):
            next.deepSeekTodayUSD = usage.estimatedCostUSD
            next.deepSeekTodayRequests = usage.assistantMessages
        case .failure:
            next.deepSeekTodayUSD = nil
            next.deepSeekTodayRequests = nil
        }

        snapshot = next
        if WidgetSnapshotStore.write(next) {
            statusText = "数据已同步；WidgetKit 会按系统计划刷新"
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            statusText = "共享容器不可用；请在 Xcode 中配置 App Group 签名"
        }
    }

    func setChatGPTMemberActive(_ value: Bool) {
        snapshot.chatGPTMemberActive = value
        snapshot.updatedAt = Date()
        if WidgetSnapshotStore.write(snapshot) {
            WidgetCenter.shared.reloadTimelines(ofKind: "ChatGPTMembershipWidget")
        } else {
            statusText = "共享容器不可用；请在 Xcode 中配置 App Group 签名"
        }
    }
}
