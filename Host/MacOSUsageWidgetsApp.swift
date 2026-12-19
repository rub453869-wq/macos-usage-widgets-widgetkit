import AppKit
import SwiftUI

@main
struct MacOSUsageWidgetsApp: App {
    @StateObject private var controller = RefreshController()

    var body: some Scene {
        MenuBarExtra("macOS Usage Widgets", systemImage: "chart.bar.fill") {
            Text(controller.statusText)
                .font(.caption)
            Button(controller.isRefreshing ? "正在刷新…" : "立即刷新") {
                Task { await controller.refresh() }
            }
            .disabled(controller.isRefreshing)

            Toggle(
                "ChatGPT 已开通付费会员",
                isOn: Binding(
                    get: { controller.snapshot.chatGPTMemberActive },
                    set: { controller.setChatGPTMemberActive($0) }
                )
            )

            Divider()

            Button("退出 macOS Usage Widgets") {
                NSApp.terminate(nil)
            }
        }
        .menuBarExtraStyle(.menu)
    }
}
