import Foundation
import SwiftUI
import WidgetKit

private enum WidgetTheme {
    static let mint = Color(red: 0.31, green: 0.86, blue: 0.68)
    static let blue = Color(red: 0.32, green: 0.61, blue: 0.98)
    static let amber = Color(red: 1.00, green: 0.73, blue: 0.32)
    static let red = Color(red: 1.00, green: 0.40, blue: 0.42)
    static let foreground = Color.white
    static let secondary = Color.white.opacity(0.62)
    static let muted = Color.white.opacity(0.43)
    static let surface = Color.white.opacity(0.06)

    static func remainingColor(_ percent: Int) -> Color {
        percent <= 15 ? red : (percent <= 40 ? amber : mint)
    }
}

private enum WidgetDateFormat {
    static func compact(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .month(.twoDigits)
                .day(.twoDigits)
                .hour()
                .minute()
                .locale(Locale(identifier: "zh_CN"))
        )
    }

    static func time(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .hour()
                .minute()
                .locale(Locale(identifier: "zh_CN"))
        )
    }
}

private struct WidgetHeader: View {
    let icon: String
    let title: String
    let subtitle: String
    var tint: Color = WidgetTheme.mint

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [tint, WidgetTheme.blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                )
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WidgetTheme.foreground)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(WidgetTheme.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

struct OpenCodeGoWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 4) {
            WidgetHeader(icon: "bolt.fill", title: "OpenCode Go", subtitle: "剩余额度")
            if let rolling = snapshot.rolling {
                rollingQuota(rolling, prominent: family == .systemLarge)
                HStack(spacing: family == .systemLarge ? 10 : 12) {
                    secondaryQuota("每周剩余", snapshot.weekly)
                    secondaryQuota("每月剩余", snapshot.monthly)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text("额度尚未同步")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(WidgetTheme.foreground)
                    Text(snapshot.openCodeStatus ?? "打开菜单栏 App 后刷新额度")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(WidgetTheme.secondary)
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            Spacer(minLength: 0)
            HStack {
                Text(snapshot.openCodeStatus ?? "额度待同步")
                Spacer()
                if let date = snapshot.updatedAt {
                    Text("刷新 \(WidgetDateFormat.compact(date))")
                }
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(WidgetTheme.muted)
            .lineLimit(1)
        }
        .padding(family == .systemLarge ? 16 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(
            LinearGradient(colors: [Color(red: 0.05, green: 0.13, blue: 0.18), Color(red: 0.06, green: 0.08, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing),
            for: .widget
        )
    }

    @ViewBuilder
    private func rollingQuota(_ window: WidgetQuotaWindow, prominent: Bool) -> some View {
        let remaining = remainingPercent(window)
        let used = usedPercent(window)
        let color = WidgetTheme.remainingColor(remaining)

        if prominent {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("5 小时窗口")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(WidgetTheme.secondary)
                        Text("剩余可用")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(WidgetTheme.muted)
                    }
                    Spacer(minLength: 4)
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(remaining)")
                            .font(.system(size: 46, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text("%")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(color)
                    .accessibilityLabel("5 小时额度剩余 \(remaining)%")
                }

                ProgressView(value: Double(remaining), total: 100)
                    .tint(color)
                    .accessibilityLabel("5 小时额度剩余 \(remaining)%")

                HStack(spacing: 8) {
                    Text("已用 \(used)%")
                    Spacer(minLength: 4)
                    if let reset = window.resetsAt {
                        Text("重置 \(reset, style: .relative)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(WidgetTheme.muted)
            }
            .padding(12)
            .background(WidgetTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("5 小时剩余")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(WidgetTheme.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 1) {
                            Text("\(remaining)")
                                .font(.system(size: 34, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                            Text("%")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(color)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("5 小时额度剩余 \(remaining)%")

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("已用 \(used)%")
                            .font(.system(size: 9, weight: .semibold))
                        if let reset = window.resetsAt {
                            Text("重置 \(reset, style: .relative)")
                                .font(.system(size: 8, weight: .medium))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(WidgetTheme.muted)
                }

                ProgressView(value: Double(remaining), total: 100)
                    .tint(color)
            }
        }
    }

    @ViewBuilder
    private func secondaryQuota(_ title: String, _ window: WidgetQuotaWindow?) -> some View {
        if family == .systemLarge {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(WidgetTheme.secondary)

                if let window {
                    let remaining = remainingPercent(window)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(remaining)%")
                            .font(.system(size: 23, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("可用")
                            .font(.system(size: 8, weight: .medium))
                    }
                    .foregroundStyle(WidgetTheme.remainingColor(remaining))

                    ProgressView(value: Double(remaining), total: 100)
                        .tint(WidgetTheme.remainingColor(remaining))

                    if let reset = window.resetsAt {
                        Text("重置 \(reset, style: .relative)")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(WidgetTheme.muted)
                            .lineLimit(1)
                    }
                } else {
                    Text("--")
                        .font(.system(size: 23, weight: .bold, design: .rounded))
                        .foregroundStyle(WidgetTheme.muted)
                    Text("等待同步")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(WidgetTheme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(WidgetTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(WidgetTheme.secondary)
                    if let window {
                        let remaining = remainingPercent(window)
                        Text("\(remaining)%")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(WidgetTheme.remainingColor(remaining))
                        if let reset = window.resetsAt {
                            Text("重置 \(reset, style: .relative)")
                                .font(.system(size: 7, weight: .medium))
                                .foregroundStyle(WidgetTheme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    } else {
                        Text("--")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(WidgetTheme.muted)
                    }
                }
                Spacer(minLength: 0)
                if let window {
                    let remaining = remainingPercent(window)
                    ProgressView(value: Double(remaining), total: 100)
                        .tint(WidgetTheme.remainingColor(remaining))
                        .frame(maxWidth: 48)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func usedPercent(_ window: WidgetQuotaWindow) -> Int {
        Int(min(max(window.percent, 0), 100).rounded())
    }

    private func remainingPercent(_ window: WidgetQuotaWindow) -> Int {
        100 - usedPercent(window)
    }
}

struct ChatGPTWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumLayout
            } else {
                largeLayout
            }
        }
        .padding(family == .systemLarge ? 16 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(
            LinearGradient(colors: [Color(red: 0.07, green: 0.15, blue: 0.14), Color(red: 0.06, green: 0.08, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing),
            for: .widget
        )
    }

    private var mediumLayout: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(LinearGradient(colors: [WidgetTheme.mint, WidgetTheme.blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text("ChatGPT 额度")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(WidgetTheme.foreground)
                        .lineLimit(1)
                    Text(snapshot.chatGPTPlan.map(planName) ?? "5 小时 · 每周")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(WidgetTheme.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
                Text(shortStatus)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                ChatGPTQuotaCard(title: "5 小时", window: snapshot.chatGPTFiveHour, compact: true)
                ChatGPTQuotaCard(title: "每周", window: snapshot.chatGPTWeekly, compact: true)
            }

            HStack(spacing: 6) {
                if let date = snapshot.updatedAt {
                    Text("更新 \(WidgetDateFormat.time(date))")
                        .lineLimit(1)
                } else {
                    Text("等待额度同步")
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Link(destination: URL(string: "https://chatgpt.com/settings/usage")!) {
                    Label("Usage", systemImage: "chart.bar.fill")
                        .lineLimit(1)
                }
                .accessibilityLabel("打开 ChatGPT 查看额度")
            }
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(WidgetTheme.muted)
        }
    }

    private var largeLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                WidgetHeader(
                    icon: "sparkles",
                    title: "ChatGPT 额度",
                    subtitle: snapshot.chatGPTPlan.map(planName) ?? "5 小时与每周额度",
                    tint: WidgetTheme.mint
                )
                Spacer(minLength: 4)
                statusBadge
            }

            if snapshot.chatGPTFiveHour != nil || snapshot.chatGPTWeekly != nil {
                HStack(spacing: 10) {
                    ChatGPTQuotaCard(title: "5 小时", window: snapshot.chatGPTFiveHour, compact: false)
                    ChatGPTQuotaCard(title: "每周", window: snapshot.chatGPTWeekly, compact: false)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text(snapshot.chatGPTUsageStatus ?? "额度尚未同步")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WidgetTheme.foreground)
                    if let hint = snapshot.chatGPTUsageHint {
                        Text(hint)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(WidgetTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                .padding(12)
                .background(WidgetTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Link(destination: URL(string: "https://chatgpt.com/settings/usage")!) {
                HStack {
                    Label("打开 ChatGPT 查看额度", systemImage: "chart.bar.fill")
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(WidgetTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(WidgetTheme.mint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Text("额度来自本机 OpenCode 的 Codex 登录；官方 Usage 页面可作核对。")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(WidgetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            if let date = snapshot.updatedAt {
                Text("上次刷新 \(WidgetDateFormat.compact(date))")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(WidgetTheme.muted)
                    .lineLimit(1)
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: 5, height: 5)
            Text(shortStatus)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .font(.system(size: 8, weight: .semibold))
        .foregroundStyle(statusColor)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(statusColor.opacity(0.1), in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }

    private var shortStatus: String {
        switch snapshot.chatGPTUsageStatus {
        case "额度已同步": return "已同步"
        case "尚未连接 OpenAI Codex": return "需登录"
        case "OpenAI Codex 登录无效或不兼容": return "登录失效"
        case nil: return "待同步"
        default: return "更新异常"
        }
    }

    private var statusColor: Color {
        switch snapshot.chatGPTUsageStatus {
        case "额度已同步": return WidgetTheme.mint
        case "OpenAI Codex 登录无效或不兼容": return WidgetTheme.red
        default: return WidgetTheme.amber
        }
    }

    private func planName(_ value: String) -> String {
        switch value.lowercased() {
        case "plus", "chatgpt_plus": return "ChatGPT Plus"
        case "pro", "chatgpt_pro": return "ChatGPT Pro"
        case "team", "business": return "ChatGPT Business"
        case "enterprise": return "ChatGPT Enterprise"
        default: return value.capitalized
        }
    }
}

private struct ChatGPTQuotaCard: View {
    let title: String
    let window: WidgetQuotaWindow?
    let compact: Bool

    private var remaining: Int {
        guard let window else { return 0 }
        return max(0, 100 - Int(min(max(window.percent, 0), 100).rounded()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: compact ? 9 : 11, weight: .semibold))
                    .foregroundStyle(WidgetTheme.secondary)
                Spacer(minLength: 2)
                Text(window == nil ? "--" : "\(remaining)%")
                    .font(.system(size: compact ? 20 : 27, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(window == nil ? WidgetTheme.muted : WidgetTheme.remainingColor(remaining))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            if let window {
                if !compact {
                    ProgressView(value: Double(remaining), total: 100)
                        .tint(WidgetTheme.remainingColor(remaining))
                }
                if let reset = window.resetsAt {
                    Text("重置 \(reset, style: .relative)")
                        .font(.system(size: compact ? 8 : 9, weight: .medium))
                        .foregroundStyle(WidgetTheme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            } else {
                Text("等待同步")
                    .font(.system(size: compact ? 8 : 9, weight: .medium))
                    .foregroundStyle(WidgetTheme.muted)
            }
        }
        .padding(.horizontal, compact ? 9 : 12)
        .padding(.vertical, compact ? 6 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WidgetTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct DeepSeekWidgetView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            WidgetHeader(icon: "sparkle", title: "DeepSeek API", subtitle: snapshot.deepSeekStatus ?? "余额待同步", tint: WidgetTheme.blue)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("账户余额")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(WidgetTheme.muted)
                    if let account = snapshot.deepSeekAccounts.first {
                        Text(DeepSeekWidgetFormat.money(account.totalBalance, currency: account.currency))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundStyle(WidgetTheme.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("充值 \(DeepSeekWidgetFormat.money(account.toppedUpBalance, currency: account.currency)) · 赠送 \(DeepSeekWidgetFormat.money(account.grantedBalance, currency: account.currency))")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(WidgetTheme.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    } else {
                        Text("--")
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundStyle(WidgetTheme.secondary)
                        Text(snapshot.deepSeekStatus ?? "配置 API Key 后查询")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(WidgetTheme.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("今日估算")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(WidgetTheme.muted)
                    Text(snapshot.deepSeekTodayUSD.map(DeepSeekWidgetFormat.usd) ?? "--")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(WidgetTheme.foreground)
                    Text("\(snapshot.deepSeekTodayRequests ?? 0) 条本机记录")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(WidgetTheme.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Text("余额为官方账户数据；今日估算仅统计本机 OpenCode DeepSeek 记录，不含 OpenCode Go。")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(WidgetTheme.muted)
                .lineLimit(2)
            HStack {
                Text("本机估算")
                Spacer()
                if let date = snapshot.updatedAt {
                    Text("刷新 \(WidgetDateFormat.compact(date))")
                }
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(WidgetTheme.muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(
            LinearGradient(colors: [Color(red: 0.04, green: 0.13, blue: 0.18), Color(red: 0.05, green: 0.08, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing),
            for: .widget
        )
    }
}

private enum DeepSeekWidgetFormat {
    static func money(_ amount: Double, currency: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        formatter.locale = Locale(identifier: currency == "CNY" ? "zh_CN" : "en_US")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: amount)) ?? "\(currency) \(amount)"
    }

    static func usd(_ amount: Double) -> String { String(format: "US$%.4f", amount) }
}
