import Foundation

/// 单个额度窗口（由官方 usage 接口返回）。
struct QuotaWindow: Codable, Equatable {
    /// 已使用百分比（0...100）；窗口被限流时按 100 处理。
    var percent: Double
    /// 重置时间；用量为 0 时上游返回的是占位值，这里会被丢弃为 nil。
    var resetsAt: Date?
    /// 上游返回的原始 status，例如 "ok" / "rate-limited"。
    var status: String

    var clampedPercent: Double { min(max(percent, 0), 100) }
    var roundedPercent: Int { Int(clampedPercent.rounded()) }
    var remainingPercent: Int { max(0, 100 - roundedPercent) }
    var rateLimited: Bool { status.lowercased() == "rate-limited" }
}

/// 一次成功拉取得到的额度快照。
struct QuotaSnapshot: Codable, Equatable {
    var rolling: QuotaWindow?
    var weekly: QuotaWindow?
    var monthly: QuotaWindow?
    var fetchedAt: Date
}

enum WindowKind: String, CaseIterable {
    case rolling
    case weekly
    case monthly

    var title: String {
        switch self {
        case .rolling: return "5 小时"
        case .weekly: return "每周"
        case .monthly: return "每月"
        }
    }
}

/// 面向用户展示的失败原因。
struct QuotaFailure: Error, Equatable {
    var title: String
    var hint: String
    /// 网络类 / 临时性错误：保留旧数据并自动重试。
    var isTransient: Bool = false
}
