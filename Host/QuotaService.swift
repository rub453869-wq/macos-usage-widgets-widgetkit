import Foundation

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
