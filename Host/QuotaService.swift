import Foundation
import SQLite3
import CoreFoundation

/// 通过 OpenCode Go 官方额度接口查询订阅用量。
/// GET https://opencode.ai/zen/go/v1/usage
/// Authorization: Bearer <OpenCode Go API Key>
enum QuotaService {
    static let endpoint = URL(string: "https://opencode.ai/zen/go/v1/usage")!

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    // MARK: - 凭据读取

    /// 依次尝试：环境变量 → OpenCode 登录凭据 → 组件独立配置文件。
    /// 每次刷新都会重新读取，所以重新登录 OpenCode 后无需重启组件。
    static func loadAPIKey() -> String? {
        let env = ProcessInfo.processInfo.environment
        if let value = trimmed(env["OPENCODE_GO_API_KEY"]) {
            return value
        }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let dataHome: URL
        if let xdg = trimmed(env["XDG_DATA_HOME"]), xdg.hasPrefix("/") {
            dataHome = URL(fileURLWithPath: xdg, isDirectory: true)
        } else {
            dataHome = home.appendingPathComponent(".local/share", isDirectory: true)
        }

        // OpenCode 的 auth.json：优先 opencode-go，其次 opencode。
        let authURL = dataHome.appendingPathComponent("opencode/auth.json")
        if let data = try? Data(contentsOf: authURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for name in ["opencode-go", "opencode"] {
                if let entry = root[name] as? [String: Any],
                   let key = trimmed(entry["key"] as? String) {
                    return key
                }
            }
        }

        // 独立配置文件（适合没有安装 OpenCode 的机器）：~/.config/opencode-go-widget/config.json
        let configURL = home.appendingPathComponent(".config/opencode-go-widget/config.json")
        if let data = try? Data(contentsOf: configURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let key = trimmed(root["apiKey"] as? String) {
            return key
        }

        return nil
    }

    // MARK: - 拉取

    static func fetchQuota() async -> Result<QuotaSnapshot, QuotaFailure> {
        guard let key = loadAPIKey() else {
            return .failure(QuotaFailure(
                title: "未找到 OpenCode 登录凭据",
                hint: "请先登录 OpenCode 桌面版或 CLI；也可以设置环境变量 OPENCODE_GO_API_KEY。"
            ))
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("OpenCodeGoWidget/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            return .failure(mapURLError(error))
        } catch {
            return .failure(QuotaFailure(
                title: "网络请求失败",
                hint: "请检查网络连接，稍后会自动重试。",
                isTransient: true
            ))
        }

        guard let http = response as? HTTPURLResponse else {
            return .failure(QuotaFailure(title: "响应无效", hint: "服务器返回了无法识别的响应。"))
        }

        let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let errorObject = payload?["error"] as? [String: Any]

        switch http.statusCode {
        case 200...299:
            guard let snapshot = parseSnapshot(data) else {
                return .failure(QuotaFailure(
                    title: "响应格式异常",
                    hint: "额度接口返回了无法解析的数据，稍后会自动重试。",
                    isTransient: true
                ))
            }
            return .success(snapshot)

        case 401:
            let code = (errorObject?["code"] as? String)?.lowercased()
            if code == "api_key_expired" {
                return .failure(QuotaFailure(
                    title: "API Key 已过期",
                    hint: "请在 OpenCode 中重新登录，以刷新本机保存的凭据。"
                ))
            }
            return .failure(QuotaFailure(
                title: "API Key 无效 (401)",
                hint: "请在 OpenCode 中重新登录，以刷新本机保存的凭据。"
            ))

        case 403:
            let type = (errorObject?["type"] as? String)?.lowercased()
            if type == "entitlementerror" {
                return .failure(QuotaFailure(
                    title: "当前账号未开通 Go 订阅",
                    hint: "这个 Key 是有效的，但它没有 OpenCode Go 订阅额度。"
                ))
            }
            return .failure(QuotaFailure(
                title: "请求被拒绝 (403)",
                hint: "请确认该 Key 有权限查询 OpenCode Go 额度。"
            ))

        case 429:
            return .failure(QuotaFailure(
                title: "请求过于频繁 (429)",
                hint: "额度接口暂时限流，稍后会自动重试。",
                isTransient: true
            ))

        default:
            let message = (errorObject?["message"] as? String) ?? "服务器暂时无法处理请求。"
            return .failure(QuotaFailure(
                title: "服务异常 (HTTP \(http.statusCode))",
                hint: message,
                isTransient: http.statusCode >= 500
            ))
        }
    }

    private static func mapURLError(_ error: URLError) -> QuotaFailure {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
             .internationalRoamingOff, .callIsActive:
            return QuotaFailure(title: "网络不可用", hint: "恢复联网后会自动刷新，无需手动操作。", isTransient: true)
        case .timedOut:
            return QuotaFailure(title: "连接超时", hint: "网络较慢或无法访问 opencode.ai，稍后会自动重试。", isTransient: true)
        case .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .secureConnectionFailed,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot:
            return QuotaFailure(title: "无法连接服务器", hint: "请检查网络或代理设置，稍后会自动重试。", isTransient: true)
        case .cancelled:
            return QuotaFailure(title: "请求已取消", hint: "稍后会自动重试。", isTransient: true)
        default:
            return QuotaFailure(
                title: "网络请求失败",
                hint: error.localizedDescription,
                isTransient: true
            )
        }
    }

    // MARK: - 解析

    static func parseSnapshot(_ data: Data, now: Date = Date()) -> QuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let usage = root["usage"] as? [String: Any] else {
            return nil
        }
        let rolling = parseWindow(usage["rolling"])
        let weekly = parseWindow(usage["weekly"])
        let monthly = parseWindow(usage["monthly"])
        guard rolling != nil || weekly != nil || monthly != nil else { return nil }
        return QuotaSnapshot(rolling: rolling, weekly: weekly, monthly: monthly, fetchedAt: now)
    }

    static func parseWindow(_ raw: Any?) -> QuotaWindow? {
        guard let dict = raw as? [String: Any],
              let rawPercent = number(dict["percent"]) else {
            return nil
        }
        let status = (dict["status"] as? String)?.lowercased() ?? "ok"
        let clamped = min(max(rawPercent, 0), 100)
        let effective = status == "rate-limited" ? 100 : clamped
        var resetsAt = parseDate(dict["resetsAt"])
        // 用量为 0 时，上游返回的 resetsAt 只是“当前时间 + 窗口长度”的占位值，丢弃。
        if effective == 0 {
            resetsAt = nil
        }
        return QuotaWindow(percent: effective, resetsAt: resetsAt, status: status)
    }

    private static func number(_ raw: Any?) -> Double? {
        if let value = raw as? NSNumber {
            // 排除 JSON 布尔值（NSNumber 桥接后也会被当成数字）。
            if CFGetTypeID(value) == CFBooleanGetTypeID() { return nil }
            let double = value.doubleValue
            return double.isFinite ? double : nil
        }
        if let text = raw as? String {
            let double = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
            return double.flatMap { $0.isFinite ? $0 : nil }
        }
        return nil
    }

    private static let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func parseDate(_ raw: Any?) -> Date? {
        if let text = raw as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let date = isoFractional.date(from: trimmed) { return date }
            if let date = isoPlain.date(from: trimmed) { return date }
            // 少数情况下可能是毫秒/秒时间戳字符串。
            if let numeric = Double(trimmed) { return dateFromEpoch(numeric) }
            return nil
        }
        if let numeric = number(raw) {
            return dateFromEpoch(numeric)
        }
        return nil
    }

    private static func dateFromEpoch(_ value: Double) -> Date? {
        guard value.isFinite, value > 0 else { return nil }
        let seconds = value > 1_000_000_000_000 ? value / 1000 : value
        guard seconds > 946_684_800 else { return nil } // 2000-01-01 之前视为非法
        return Date(timeIntervalSince1970: seconds)
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}

/// 通过 OpenCode 中的 OpenAI Codex OAuth 凭据读取 ChatGPT 订阅额度。
/// 这使用 ChatGPT 网页的内部接口，并非 OpenAI 公布的公共 API。
enum ChatGPTQuotaService {
    static let endpoint = URL(string: "https://chatgpt.com/backend-api/wham/usage")!

    private static let fiveHourSeconds = 5 * 60 * 60
    private static let weeklySeconds = 7 * 24 * 60 * 60

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    struct Snapshot {
        var plan: String?
        var fiveHour: QuotaWindow?
        var weekly: QuotaWindow?
    }

    private struct OAuthCredential {
        var accessToken: String
        var accountID: String?
    }

    private enum CredentialResult {
        case available(OAuthCredential)
        case missing
        case tokenSharing
    }

    private struct ParsedWindow {
        var duration: Int
        var quota: QuotaWindow
    }

    static func fetchQuota(now: Date = Date()) async -> Result<Snapshot, QuotaFailure> {
        let credential: OAuthCredential
        switch loadCredential() {
        case .available(let value):
            credential = value
        case .missing:
            return .failure(QuotaFailure(
                title: "尚未连接 OpenAI Codex",
                hint: "在 OpenCode 执行 /connect → OpenAI → Codex browser/device code（legacy）登录。"
            ))
        case .tokenSharing:
            return .failure(QuotaFailure(
                title: "当前 OpenAI 登录方式不兼容",
                hint: "请在 OpenCode 中重新连接 OpenAI，并选择 Codex browser/device code（legacy）。"
            ))
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("Bearer \(credential.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accountID = credential.accountID {
            request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            return .failure(QuotaFailure(
                title: "ChatGPT 额度暂时无法刷新",
                hint: "检查网络连接后稍后重试；上次成功同步的数据会保留。",
                isTransient: true
            ))
        }

        guard let http = response as? HTTPURLResponse else {
            return .failure(QuotaFailure(
                title: "ChatGPT 返回了无效响应",
                hint: "稍后重试，或使用官方 Usage 页面查看额度。",
                isTransient: true
            ))
        }

        guard (200...299).contains(http.statusCode) else {
            switch http.statusCode {
            case 401, 403:
                return .failure(QuotaFailure(
                    title: "OpenAI Codex 登录无效或不兼容",
                    hint: "请在 OpenCode 中重新连接 OpenAI，并选择 Codex browser/device code（legacy）。"
                ))
            case 429:
                return .failure(QuotaFailure(
                    title: "ChatGPT 额度接口暂时限流",
                    hint: "稍后自动重试；也可以打开官方 Usage 页面查看。",
                    isTransient: true
                ))
            default:
                return .failure(QuotaFailure(
                    title: "ChatGPT 额度暂时不可用（HTTP \(http.statusCode)）",
                    hint: "内部接口可能暂时不可用；稍后重试或打开官方 Usage 页面。",
                    isTransient: http.statusCode >= 500
                ))
            }
        }

        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let rateLimit = root["rate_limit"] as? [String: Any]
        else {
            return .failure(QuotaFailure(
                title: "ChatGPT 额度响应格式已变化",
                hint: "该内部接口可能已更新；请使用官方 Usage 页面查看。",
                isTransient: true
            ))
        }

        let windows = [
            parseWindow(rateLimit["primary_window"], now: now),
            parseWindow(rateLimit["secondary_window"], now: now)
        ].compactMap { $0 }
        let fiveHour = windows.first { $0.duration == fiveHourSeconds }?.quota
        let weekly = windows.first { $0.duration == weeklySeconds }?.quota

        guard fiveHour != nil || weekly != nil else {
            return .failure(QuotaFailure(
                title: "没有返回 5 小时或每周额度",
                hint: "额度窗口可能因账号或接口变化而不同；请查看官方 Usage 页面。",
                isTransient: true
            ))
        }

        return .success(Snapshot(
            plan: trimmed(root["plan_type"] as? String),
            fiveHour: fiveHour,
            weekly: weekly
        ))
    }

    // OpenCode 新版把 integration 凭据存入本地 SQLite；旧版使用 auth.json。
    // 只在主程序内存中读取 access token，不读取浏览器 Cookie，也不写入 App Group。
    private static func loadCredential() -> CredentialResult {
        let dataHome = resolvedDataHome()
        let databaseURL = dataHome.appendingPathComponent("opencode/opencode.db")
        if let credential = loadDatabaseCredential(at: databaseURL) {
            return credential
        }

        return loadLegacyCredential(at: dataHome.appendingPathComponent("opencode/auth.json"))
    }

    /// Reads only the active OpenAI credential from OpenCode's local credential store.
    /// The SQL result stays in process memory and is never logged or copied to the widget snapshot.
    private static func loadDatabaseCredential(at url: URL) -> CredentialResult? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        var db: OpaquePointer?
        guard sqlite3_open_v2(
            url.path,
            &db,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }

        let sql = """
        SELECT value
        FROM credential
        WHERE integration_id = 'openai' AND COALESCE(active, 0) = 1
        ORDER BY time_updated DESC
        LIMIT 1
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            return nil
        }
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW,
              let valueBytes = sqlite3_column_text(statement, 0) else {
            return nil
        }
        let valueLength = Int(sqlite3_column_bytes(statement, 0))
        guard valueLength > 0 else { return .missing }

        let valueData = Data(bytes: valueBytes, count: valueLength)
        guard let entry = try? JSONSerialization.jsonObject(with: valueData) as? [String: Any] else {
            return .missing
        }
        return credentialResult(from: entry)
    }

    private static func loadLegacyCredential(at authURL: URL) -> CredentialResult {
        guard
            let data = try? Data(contentsOf: authURL),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let entry = root["openai"] as? [String: Any]
        else {
            return .missing
        }

        return credentialResult(from: entry)
    }

    private static func credentialResult(from entry: [String: Any]) -> CredentialResult {
        let methodID = trimmed(entry["methodID"] as? String)
        if methodID == "chatgpt-token-sharing" {
            return .tokenSharing
        }

        guard
            (entry["type"] as? String)?.lowercased() == "oauth",
            let accessToken = trimmed(entry["access"] as? String)
        else {
            return .missing
        }

        let metadata = entry["metadata"] as? [String: Any]
        let accountID = trimmed(entry["accountID"] as? String)
            ?? trimmed(entry["accountId"] as? String)
            ?? trimmed(metadata?["accountID"] as? String)
            ?? trimmed(metadata?["accountId"] as? String)
            ?? trimmed(metadata?["chatgpt_account_id"] as? String)
            ?? jwtAccountID(accessToken)
        return .available(OAuthCredential(
            accessToken: accessToken,
            accountID: accountID
        ))
    }

    private static func resolvedDataHome() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        if let xdg = trimmed(ProcessInfo.processInfo.environment["XDG_DATA_HOME"]), xdg.hasPrefix("/") {
            return URL(fileURLWithPath: xdg, isDirectory: true)
        }
        return home.appendingPathComponent(".local/share", isDirectory: true)
    }

    private static func parseWindow(_ raw: Any?, now: Date) -> ParsedWindow? {
        guard
            let value = raw as? [String: Any],
            let duration = integer(value["limit_window_seconds"]),
            let usedPercent = number(value["used_percent"])
        else {
            return nil
        }

        let status = (value["status"] as? String)?.lowercased() ?? "ok"
        let used = status == "rate-limited" ? 100 : min(max(usedPercent, 0), 100)
        let reset = epochDate(value["reset_at"])
            ?? number(value["reset_after_seconds"]).flatMap { seconds in
                seconds > 0 ? now.addingTimeInterval(seconds) : nil
            }

        return ParsedWindow(
            duration: duration,
            quota: QuotaWindow(percent: used, resetsAt: reset, status: status)
        )
    }

    private static func jwtAccountID(_ token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = payload.count % 4
        if remainder != 0 {
            payload += String(repeating: "=", count: 4 - remainder)
        }
        guard
            let data = Data(base64Encoded: payload),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let auth = root["https://api.openai.com/auth"] as? [String: Any]
        else {
            return nil
        }
        return trimmed(auth["chatgpt_account_id"] as? String)
    }

    private static func integer(_ raw: Any?) -> Int? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        return number.intValue
    }

    private static func number(_ raw: Any?) -> Double? {
        if let value = raw as? NSNumber {
            guard CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
            let number = value.doubleValue
            return number.isFinite ? number : nil
        }
        if let text = raw as? String {
            let number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
            return number.flatMap { $0.isFinite ? $0 : nil }
        }
        return nil
    }

    private static func epochDate(_ raw: Any?) -> Date? {
        guard let value = number(raw), value > 0 else { return nil }
        let seconds = value > 1_000_000_000_000 ? value / 1000 : value
        return Date(timeIntervalSince1970: seconds)
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}
