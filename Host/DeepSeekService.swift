import Foundation
import SQLite3
import CoreFoundation

/// DeepSeek 官方余额 API + 本机 OpenCode 使用记录估算。
/// Remote: GET https://api.deepseek.com/user/balance
/// Local: sum `message.data.$.cost` for providerID == "deepseek" since local midnight.
enum DeepSeekService {
    static let balanceURL = URL(string: "https://api.deepseek.com/user/balance")!
    static let authRelativePath = "opencode/auth.json"
    static let usageDBRelativePath = "opencode/opencode.db"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    static func loadAPIKey() -> String? {
        let env = ProcessInfo.processInfo.environment
        if let key = nonEmpty(env["DEEPSEEK_API_KEY"]) { return key }

        let dataHome = resolvedDataHome()
        let authURL = dataHome.appendingPathComponent(authRelativePath)
        if let data = try? Data(contentsOf: authURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let entry = root["deepseek"] as? [String: Any],
           let key = nonEmpty(entry["key"] as? String) {
            return key
        }

        let configURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/deepseek-widget/config.json")
        if let data = try? Data(contentsOf: configURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let key = nonEmpty(root["apiKey"] as? String) {
            return key
        }
        return nil
    }

    static func fetchBalance(apiKey: String) async -> Result<DeepSeekBalance, DeepSeekFailure> {
        var request = URLRequest(url: balanceURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("DeepSeekQuotaWidget/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            return .failure(mapNetworkError(error))
        } catch {
            return .failure(DeepSeekFailure(title: "网络请求失败", hint: "请检查网络连接，稍后会自动重试。", isTransient: true))
        }

        guard let http = response as? HTTPURLResponse else {
            return .failure(DeepSeekFailure(title: "响应无效", hint: "服务器返回了无法识别的响应。"))
        }

        switch http.statusCode {
        case 200...299:
            guard let balance = parseBalance(data, now: Date()) else {
                return .failure(DeepSeekFailure(title: "余额响应格式异常", hint: "DeepSeek 返回的数据暂时无法解析。", isTransient: true))
            }
            return .success(balance)
        case 401:
            return .failure(DeepSeekFailure(title: "DeepSeek API Key 无效", hint: "请检查本地保存的 DeepSeek API Key。"))
        case 402:
            return .failure(DeepSeekFailure(title: "账户余额不足", hint: "API Key 有效，但账户当前余额不足。"))
        case 403:
            return .failure(DeepSeekFailure(title: "请求被拒绝 (403)", hint: "请确认此 API Key 有权访问 DeepSeek 余额接口。"))
        case 429:
            return .failure(DeepSeekFailure(title: "请求过于频繁 (429)", hint: "稍后会自动重试。", isTransient: true))
        default:
            return .failure(DeepSeekFailure(
                title: "DeepSeek 服务异常 (HTTP \(http.statusCode))",
                hint: "请稍后重试。",
                isTransient: http.statusCode >= 500
            ))
        }
    }

    static func parseBalance(_ data: Data, now: Date = Date()) -> DeepSeekBalance? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawAccounts = root["balance_infos"] as? [[String: Any]] else { return nil }

        let accounts = rawAccounts.compactMap { item -> DeepSeekBalanceAccount? in
            guard let currency = item["currency"] as? String,
                  let total = number(item["total_balance"]),
                  let granted = number(item["granted_balance"]),
                  let toppedUp = number(item["topped_up_balance"]) else { return nil }
            return DeepSeekBalanceAccount(
                currency: currency.uppercased(),
                totalBalance: total,
                grantedBalance: granted,
                toppedUpBalance: toppedUp
            )
        }
        guard !accounts.isEmpty else { return nil }
        return DeepSeekBalance(isAvailable: root["is_available"] as? Bool, accounts: accounts, fetchedAt: now)
    }

    /// 汇总本机 OpenCode 中今天（本地时区）providerID=deepseek 的 assistant cost。
    /// 仅读取聚合金额和行数，不读取或导出对话文本。
    static func loadTodayUsage(databaseURL: URL? = nil, now: Date = Date()) -> Result<DeepSeekDailyUsage, DeepSeekFailure> {
        let dbURL = databaseURL ?? resolvedDataHome().appendingPathComponent(usageDBRelativePath)
        guard FileManager.default.fileExists(atPath: dbURL.path) else {
            return .failure(DeepSeekFailure(title: "本机用量不可用", hint: "未找到 OpenCode 本地数据库。", isTransient: false))
        }

        var db: OpaquePointer?
        let openResult = sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard openResult == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return .failure(DeepSeekFailure(title: "无法读取本机用量", hint: "OpenCode 数据库暂时无法打开。", isTransient: false))
        }
        defer { sqlite3_close(db) }

        let sql = """
        SELECT
          COALESCE(SUM(CAST(json_extract(data, '$.cost') AS REAL)), 0.0),
          COUNT(*)
        FROM message
        WHERE json_valid(data)
          AND json_extract(data, '$.providerID') = 'deepseek'
          AND json_extract(data, '$.role') = 'assistant'
          AND json_type(data, '$.cost') IN ('integer', 'real')
          AND CAST(COALESCE(json_extract(data, '$.time.created'), time_created) AS INTEGER) >= ?1
          AND CAST(COALESCE(json_extract(data, '$.time.created'), time_created) AS INTEGER) < ?2
        """

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            return .failure(DeepSeekFailure(title: "本机用量格式不兼容", hint: "无法查询 OpenCode 的 DeepSeek 使用记录。", isTransient: false))
        }
        defer { sqlite3_finalize(statement) }

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
            return .failure(DeepSeekFailure(title: "日期计算失败", hint: "无法确定本地日期范围。"))
        }
        sqlite3_bind_int64(statement, 1, Int64(start.timeIntervalSince1970 * 1000))
        sqlite3_bind_int64(statement, 2, Int64(end.timeIntervalSince1970 * 1000))

        guard sqlite3_step(statement) == SQLITE_ROW else {
            return .failure(DeepSeekFailure(title: "本机用量查询失败", hint: "读取 OpenCode DeepSeek 记录时出错。", isTransient: true))
        }
        return .success(DeepSeekDailyUsage(
            estimatedCostUSD: sqlite3_column_double(statement, 0),
            assistantMessages: Int(sqlite3_column_int64(statement, 1)),
            fetchedAt: now
        ))
    }

    private static func resolvedDataHome() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        if let xdg = nonEmpty(ProcessInfo.processInfo.environment["XDG_DATA_HOME"]), xdg.hasPrefix("/") {
            return URL(fileURLWithPath: xdg, isDirectory: true)
        }
        return home.appendingPathComponent(".local/share", isDirectory: true)
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            let result = number.doubleValue
            return result.isFinite ? result : nil
        }
        if let string = value as? String {
            guard let result = Double(string), result.isFinite else { return nil }
            return result
        }
        return nil
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    private static func mapNetworkError(_ error: URLError) -> DeepSeekFailure {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return DeepSeekFailure(title: "网络不可用", hint: "恢复联网后会自动刷新。", isTransient: true)
        case .timedOut:
            return DeepSeekFailure(title: "连接超时", hint: "稍后会自动重试。", isTransient: true)
        case .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .secureConnectionFailed,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot:
            return DeepSeekFailure(title: "无法连接 DeepSeek", hint: "请检查网络或代理设置。", isTransient: true)
        default:
            return DeepSeekFailure(title: "网络请求失败", hint: error.localizedDescription, isTransient: true)
        }
    }
}
