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
        VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 6) {
            WidgetHeader(
                icon: "sparkles",
                title: "ChatGPT 额度",
                subtitle: "剩余量请查官方 Usage",
                tint: WidgetTheme.mint
            )
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("会员状态")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(WidgetTheme.secondary)
                    Text(snapshot.chatGPTMemberActive ? "已开通" : "未开通")
                        .font(.system(size: family == .systemLarge ? 30 : 25, weight: .heavy, design: .rounded))
                        .foregroundStyle(snapshot.chatGPTMemberActive ? WidgetTheme.mint : WidgetTheme.amber)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: snapshot.chatGPTMemberActive ? "checkmark.seal.fill" : "person.crop.circle.badge.questionmark")
                    .font(.system(size: family == .systemLarge ? 31 : 26, weight: .semibold))
                    .foregroundStyle(snapshot.chatGPTMemberActive ? WidgetTheme.mint : WidgetTheme.amber)
            }
            .padding(family == .systemLarge ? 12 : 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WidgetTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Link(destination: URL(string: "https://chatgpt.com/")!) {
                HStack {
                    Label("打开 ChatGPT 查看额度", systemImage: "chart.bar.fill")
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: family == .systemLarge ? 11 : 9, weight: .semibold))
                .foregroundStyle(WidgetTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, family == .systemLarge ? 9 : 7)
                .background(WidgetTheme.mint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if family == .systemLarge {
                Text("在 ChatGPT → Settings → Usage 查看剩余额度与重置时间。小组件不会读取登录信息，也不会猜测百分比。")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(WidgetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
            HStack {
                Text("状态由菜单栏开关设置")
                Spacer()
                if let date = snapshot.updatedAt {
                    Text("状态更新 \(WidgetDateFormat.compact(date))")
                }
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(WidgetTheme.muted)
            .lineLimit(1)
        }
        .padding(family == .systemLarge ? 16 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(
            LinearGradient(colors: [Color(red: 0.07, green: 0.15, blue: 0.14), Color(red: 0.06, green: 0.08, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing),
            for: .widget
        )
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
