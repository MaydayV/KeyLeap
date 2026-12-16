import Foundation

/// Settings -> Diagnostics feedback configuration and templates.
public enum FeedbackMailPolicy {
    /// Optional support email recipient; when nil, feedback directs users to GitHub Issues.
    public static let recipient: String? = nil

    public static var issuesURL: URL { AppIdentity.issuesURL }

    public static func subject(snapshot: DiagnosticExportSnapshot) -> String {
        L("\(AppIdentity.displayName) 反馈 v\(snapshot.version) (\(snapshot.build))", "\(AppIdentity.displayName) Feedback v\(snapshot.version) (\(snapshot.build))")
    }

    /// Summary body without local paths; full diagnostic log is exported separately.
    public static func body(snapshot: DiagnosticExportSnapshot, attachesLog: Bool) -> String {
        let macOS = DiagnosticLogPolicy.sanitizeMessage(snapshot.macOSVersion)
        let accessibility = snapshot.accessibilityTrusted ? "✓" : "✗"
        let screenCapture = snapshot.screenCaptureGranted ? "✓" : "✗"
        let enLogLine = attachesLog
            ? "Diagnostic log is attached (contains no clipboard contents, todos, or screenshots)."
            : "Please drag the selected diagnostic log file from Finder into this report (contains no clipboard contents, todos, or screenshots)."
        let enBody = """
        Type: Bug / Feature Request
        Description:

        Steps to Reproduce:
        1.

        Expected Result:

        --
        \(AppIdentity.displayName) v\(snapshot.version) (\(snapshot.build)) · macOS \(macOS) · Accessibility \(accessibility) · Screen Recording \(screenCapture)
        \(enLogLine)
        """
        let zhLogLine = attachesLog
            ? "诊断日志已作为附件（不含剪贴板内容、待办或截图画面）。"
            : "请把访达中选中的诊断日志文件拖进反馈中（不含剪贴板内容、待办或截图画面）。"
        let zhBody = """
        类型：Bug / 需求
        描述：

        复现步骤：
        1.

        期望结果：

        ——
        \(AppIdentity.displayName) v\(snapshot.version) (\(snapshot.build)) · macOS \(macOS) · 辅助功能 \(accessibility) · 屏幕录制 \(screenCapture)
        \(zhLogLine)
        """
        return L(zhBody, enBody)
    }

    /// Encodes `+` explicitly so mail clients do not treat it as a space.
    public static func mailtoURL(
        to recipientAddress: String? = recipient,
        subject: String,
        body: String
    ) -> URL? {
        guard let recipientAddress, !recipientAddress.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = recipientAddress
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}
