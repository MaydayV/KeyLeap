import Foundation

public enum DiagnosticLogLevel: String, Sendable {
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"
}

public enum DiagnosticLogCategory: String, Sendable {
    case launch
    case hotkey
    case screenshot
    case permission
    case persist
    case settings
    /// 自动粘贴各阶段耗时，用于定位「粘贴慢」。
    case paste
    /// 面板显示与收起。
    case panel
    /// 更新检查、后台下载与自动安装。
    case update
}

public enum DiagnosticLogPolicy {
    public static let directoryName = "Logs"
    public static let currentFileName = "app.log"
    public static let rotatedFileName = "app.log.1"
    public static let legacyLaunchFileName = "launch.log"
    public static let currentFileByteLimit = 512 * 1024

    public static func shouldRotate(currentFileByteCount: Int, incomingByteCount: Int) -> Bool {
        currentFileByteCount > 0
            && incomingByteCount > 0
            && currentFileByteCount + incomingByteCount > currentFileByteLimit
    }

    public static func formatLine(
        date: Date,
        level: DiagnosticLogLevel,
        category: DiagnosticLogCategory,
        message: String
    ) -> String {
        let stamp = iso8601String(from: date)
        let sanitized = sanitizeMessage(message)
        return "\(stamp) \(level.rawValue)  \(category.rawValue) \(sanitized)"
    }

    public static func exportFileName(date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "\(AppIdentity.filePrefix)-diagnostics-\(formatter.string(from: date)).txt"
    }

    public static func iso8601String(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    public static func sanitizeMessage(_ message: String) -> String {
        let singleLine = message
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        return redactSensitivePaths(singleLine)
    }

    /// 脱敏日志和导出快照中的本机用户名路径（如 `/Users/<name>/...`）及凭证令牌。
    public static func redactSensitivePaths(_ text: String) -> String {
        var result = SecretRedactor.redact(text).text
        if let regex = try? NSRegularExpression(pattern: #"/Users/[^/\s"'`<>|;:]+"#) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: "/Users/<redacted>"
            )
        }
        return result
    }
}

public struct DiagnosticExportSnapshot: Equatable, Sendable {
    public var version: String
    public var build: String
    public var bundlePath: String
    public var macOSVersion: String
    public var pid: Int32
    public var launchedAt: Date
    public var instanceCount: Int
    public var accessibilityTrusted: Bool
    public var screenCaptureGranted: Bool
    public var persistenceState: String
    /// Preformatted `name=combo key=N mods=0x…` tokens. No clipboard or document text.
    public var hotKeyFields: [String]
    public var lastHotKeyMessage: String?

    public init(
        version: String,
        build: String,
        bundlePath: String,
        macOSVersion: String,
        pid: Int32,
        launchedAt: Date,
        instanceCount: Int,
        accessibilityTrusted: Bool,
        screenCaptureGranted: Bool,
        persistenceState: String,
        hotKeyFields: [String],
        lastHotKeyMessage: String? = nil
    ) {
        self.version = version
        self.build = build
        self.bundlePath = bundlePath
        self.macOSVersion = macOSVersion
        self.pid = pid
        self.launchedAt = launchedAt
        self.instanceCount = instanceCount
        self.accessibilityTrusted = accessibilityTrusted
        self.screenCaptureGranted = screenCaptureGranted
        self.persistenceState = persistenceState
        self.hotKeyFields = hotKeyFields
        self.lastHotKeyMessage = lastHotKeyMessage
    }

    public var sessionLogMessage: String {
        "session version=\(version) build=\(build) macos=\(DiagnosticLogPolicy.sanitizeMessage(macOSVersion)) pid=\(pid) instances=\(instanceCount) ax=\(accessibilityTrusted) screen=\(screenCaptureGranted) persist=\(persistenceState) bundle=\(DiagnosticLogPolicy.redactSensitivePaths(bundlePath))"
    }

    public var hotKeysLogMessage: String {
        if hotKeyFields.isEmpty {
            return "hotkeys (none)"
        }
        return "hotkeys \(hotKeyFields.joined(separator: " "))"
    }

    public var headerLines: [String] {
        var lines = [
            "=== \(AppIdentity.displayName) diagnostics ===",
            "version=\(version)",
            "build=\(build)",
            "bundle=\(DiagnosticLogPolicy.redactSensitivePaths(bundlePath))",
            "macos=\(DiagnosticLogPolicy.sanitizeMessage(macOSVersion))",
            "pid=\(pid)",
            "launchedAt=\(DiagnosticLogPolicy.iso8601String(from: launchedAt))",
            "instances=\(instanceCount)",
            "accessibility=\(accessibilityTrusted)",
            "screenCapture=\(screenCaptureGranted)",
            "persistence=\(persistenceState)"
        ]
        if hotKeyFields.isEmpty {
            lines.append("hotkeys=(none)")
        } else {
            for field in hotKeyFields {
                lines.append("hotkey.\(field)")
            }
        }
        if let lastHotKeyMessage, !lastHotKeyMessage.isEmpty {
            lines.append("hotKeyMessage=\(DiagnosticLogPolicy.sanitizeMessage(lastHotKeyMessage))")
        }
        return lines
    }

    public var headerText: String {
        headerLines.joined(separator: "\n")
    }
}

public enum DiagnosticExportDocument {
    public static func assemble(
        snapshot: DiagnosticExportSnapshot,
        rotatedLog: String?,
        currentLog: String?,
        legacyLaunchLog: String?
    ) -> String {
        var parts: [String] = [snapshot.headerText, ""]

        if let rotatedLog, !rotatedLog.isEmpty {
            parts.append("=== log: \(DiagnosticLogPolicy.rotatedFileName) ===")
            parts.append(normalizedBody(rotatedLog))
            parts.append("")
        }

        parts.append("=== log: \(DiagnosticLogPolicy.currentFileName) ===")
        parts.append(normalizedBody(currentLog ?? ""))

        if let legacyLaunchLog, !legacyLaunchLog.isEmpty {
            parts.append("")
            parts.append("=== log: \(DiagnosticLogPolicy.legacyLaunchFileName) (legacy) ===")
            parts.append(normalizedBody(legacyLaunchLog))
        }

        return parts.joined(separator: "\n")
    }

    private static func normalizedBody(_ text: String) -> String {
        guard !text.isEmpty else { return "(empty)" }
        if text.hasSuffix("\n") {
            return String(text.dropLast())
        }
        return text
    }
}

public enum PersistenceLoadStateDiagnostic {
    public static func label(for state: PersistenceLoadState) -> String {
        switch state {
        case .missing:
            return "missing"
        case .loaded:
            return "loaded"
        case .recoveredFromBackup:
            return "recoveredFromBackup"
        case .corrupt:
            return "corrupt"
        }
    }
}

/// Pure-core secret redactor shared across Release diagnostics and Debug control-plane output.
public enum SecretRedactor {
    private struct Rule: Sendable {
        let pattern: String
        let replacement: String
        /// 用于可见性匹配检查的替换文本：去掉敏感片段本身，且不引入 `[REDACTED:...]` 占位词。
        let strippedReplacement: String
        let options: NSRegularExpression.Options
    }

    private static let rules: [Rule] = [
        Rule(
            // 没有 END 标记（被截断的片段）时一直遮到文本末尾。
            pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----(?:[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----|[\s\S]*\z)"#,
            replacement: "[REDACTED:PRIVATE_KEY]",
            strippedReplacement: " ",
            options: []
        ),
        Rule(
            pattern: #"(?i)\bBearer\s+[A-Za-z0-9\-._~+/]+=*\b"#,
            replacement: "Bearer [REDACTED:TOKEN]",
            strippedReplacement: "Bearer ",
            options: []
        ),
        Rule(
            pattern: #"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b"#,
            replacement: "[REDACTED:JWT]",
            strippedReplacement: " ",
            options: []
        ),
        Rule(
            pattern: #"\b(?:sk-(?:proj-|ant-)?[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16})\b"#,
            replacement: "[REDACTED:API_KEY]",
            strippedReplacement: " ",
            options: []
        )
    ]

    public static func redact(_ text: String) -> (text: String, didRedact: Bool) {
        applyRules(to: text, stripped: false)
    }

    private static func applyRules(to text: String, stripped: Bool) -> (text: String, didRedact: Bool) {
        var current = text
        var didRedact = false
        for rule in rules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: rule.options) else {
                continue
            }
            let range = NSRange(current.startIndex..<current.endIndex, in: current)
            let updated = regex.stringByReplacingMatches(
                in: current,
                options: [],
                range: range,
                withTemplate: stripped ? rule.strippedReplacement : rule.replacement
            )
            if updated != current {
                current = updated
                didRedact = true
            }
        }
        return (current, didRedact)
    }

    /// 给外部调用方的剪贴板搜索结果摘要。
    ///
    /// 先对全文脱敏再截断，避免截断位置把密钥切成规则认不出的残片；
    /// 含密钥的条目只有在剔除敏感片段后的可见内容或来源应用名仍能命中查询时才返回，
    /// 避免调用方借助逐字符查询或 `[REDACTED:...]` 占位词子序列试探出密钥。返回 nil 表示不应返回这条记录。
    public static func searchResultPreview(
        fullText: String,
        query: String,
        sourceApplicationName: String?,
        limit: Int = 240
    ) -> (text: String, didRedact: Bool)? {
        let redacted = redact(fullText)
        let normalizedQuery = FuzzySearch.normalize(query)
        if redacted.didRedact, !normalizedQuery.isEmpty {
            let visibleOnly = applyRules(to: fullText, stripped: true).text
            let visibleMatch = FuzzySearch.matches(normalizedQuery, in: FuzzySearch.normalize(visibleOnly))
                || FuzzySearch.matchesSourceApplication(normalizedQuery, name: sourceApplicationName)
            guard visibleMatch else { return nil }
        }
        return (String(redacted.text.prefix(max(0, limit))), redacted.didRedact)
    }
}
