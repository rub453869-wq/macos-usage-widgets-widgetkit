import Foundation

/// The App Group snapshot contains quota summaries only, never API keys or conversation text.
enum WidgetSnapshotStore {
    static var appGroupIdentifier: String {
        Bundle.main.object(forInfoDictionaryKey: "WidgetAppGroupIdentifier") as? String
            ?? "com.example.macos-usage-widgets.shared"
    }

    static func read() -> WidgetSnapshot {
        guard let url = snapshotURL(),
              let data = try? Data(contentsOf: url) else { return .empty }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return (try? decoder.decode(WidgetSnapshot.self, from: data)) ?? .empty
    }

    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let url = snapshotURL() else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        guard let data = try? encoder.encode(snapshot) else { return false }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static var isAvailable: Bool { snapshotURL() != nil }

    private static func snapshotURL() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appendingPathComponent("widget-snapshot.json", isDirectory: false)
    }
}
