import SwiftUI
import WidgetKit

private struct UsageWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

private struct UsageWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageWidgetEntry {
        UsageWidgetEntry(date: .now, snapshot: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageWidgetEntry) -> Void) {
        completion(UsageWidgetEntry(date: .now, snapshot: WidgetSnapshotStore.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageWidgetEntry>) -> Void) {
        let entry = UsageWidgetEntry(date: .now, snapshot: WidgetSnapshotStore.read())
        // WidgetKit may refresh later than requested and applies a per-widget daily budget.
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

@main
struct MacOSUsageWidgetsBundle: WidgetBundle {
    var body: some Widget {
        OpenCodeGoWidget()
        ChatGPTMembershipWidget()
        DeepSeekAPIWidget()
    }
}

struct OpenCodeGoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OpenCodeGoUsageWidget", provider: UsageWidgetProvider()) { entry in
            OpenCodeGoWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("OpenCode Go 额度")
        .description("查看 OpenCode Go 的 5 小时、每周和每月额度及剩余重置时间。")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct ChatGPTMembershipWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ChatGPTMembershipWidget", provider: UsageWidgetProvider()) { entry in
            ChatGPTWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("ChatGPT 会员状态")
        .description("显示会员状态，并打开 ChatGPT 设置中的 Usage 页面。")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct DeepSeekAPIWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DeepSeekAPIWidget", provider: UsageWidgetProvider()) { entry in
            DeepSeekWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("DeepSeek API 余额")
        .description("显示账户余额和本机 OpenCode 的今日用量估算。")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
