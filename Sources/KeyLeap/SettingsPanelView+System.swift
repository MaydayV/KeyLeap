import AppKit
import ApplicationServices
import CoreGraphics
import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    var systemSettings: some View {
        VStack(alignment: .leading, spacing: 20) {
            permissionSettings
            diagnosticsSettings
        }
    }

    var permissionSettings: some View {
        SettingsGroup(
            title: L("系统授权", "System Permissions"),
            footer: (!accessibilityGranted || !screenCaptureGranted)
                ? L(
                    "若系统设置中已勾选仍显示未授权，请选中 \(AppIdentity.displayName) 点「-」移除后重新添加。",
                    "If \(AppIdentity.displayName) is already checked in System Settings but still shows Not Granted, select \(AppIdentity.displayName), click \"-\" to remove it, and add it again."
                )
                : nil
        ) {
            SettingsRow(
                title: L("辅助功能权限", "Accessibility Permission"),
                detail: appState.permissionMessage ?? L("用于自动粘贴与按键显示", "For auto-paste and keystroke HUD")
            ) {
                HStack(spacing: 8) {
                    Label(
                        accessibilityGranted ? L("已授权", "Granted") : L("未授权", "Not Granted"),
                        appSymbol: accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accessibilityGranted ? PanelDesign.success : PanelDesign.warning)

                    Button(L("打开系统设置", "Open Settings")) {
                        openAccessibilitySettings()
                    }
                    .settingsActionButton(prominent: !accessibilityGranted)

                    Button {
                        refreshAccessibilityStatus()
                        DiagnosticLogger.info(
                            .permission,
                            "refresh ax=\(accessibilityGranted) screen=\(screenCaptureGranted)"
                        )
                    } label: {
                        Image(appSymbol: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .settingsActionButton()
                    .help(L("刷新状态", "Refresh"))
                }
            }

            SettingsDivider()

            SettingsRow(
                title: L("屏幕录制权限", "Screen Recording Permission"),
                detail: L("用于截图、长截图与录屏", "For screenshots, scrolling capture, and recording")
            ) {
                HStack(spacing: 8) {
                    Label(
                        screenCaptureGranted ? L("已授权", "Granted") : L("未授权", "Not Granted"),
                        appSymbol: screenCaptureGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(screenCaptureGranted ? PanelDesign.success : PanelDesign.warning)

                    if !screenCaptureGranted {
                        Button(L("请求权限", "Grant")) {
                            let before = screenCaptureGranted
                            _ = CGRequestScreenCaptureAccess()
                            refreshScreenCaptureStatus()
                            DiagnosticLogger.info(
                                .permission,
                                "requestScreenCapture before=\(before) after=\(screenCaptureGranted)"
                            )
                        }
                        .settingsActionButton()
                    }

                    Button(L("打开系统设置", "Open Settings")) {
                        openScreenCaptureSettings()
                    }
                    .settingsActionButton(prominent: !screenCaptureGranted)

                    Button {
                        refreshScreenCaptureStatus()
                        DiagnosticLogger.info(
                            .permission,
                            "refresh ax=\(accessibilityGranted) screen=\(screenCaptureGranted)"
                        )
                    } label: {
                        Image(appSymbol: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .settingsActionButton()
                    .help(L("刷新状态", "Refresh"))
                }
            }
        }
    }

    var diagnosticsSettings: some View {
        SettingsGroup(title: L("反馈与诊断", "Feedback & Diagnostics")) {
            SettingsRow(
                title: L("反馈问题或建议", "Send Feedback"),
                detail: FeedbackMailPolicy.recipient.map {
                    L("附带诊断日志至 \($0)", "Includes logs, sent to \($0)")
                } ?? L("导出诊断日志并前往 GitHub Issues 提交反馈", "Exports diagnostic logs and opens GitHub Issues")
            ) {
                Button {
                    sendFeedback()
                } label: {
                    Label(L("发送反馈", "Send Feedback"), appSymbol: "envelope")
                }
                .settingsActionButton(prominent: true)
            }

            SettingsDivider()

            SettingsRow(
                title: L("诊断日志", "Diagnostic Logs"),
                detail: diagnosticsMessage ?? L("仅含运行与权限状态，不含剪贴板或截图内容。", "Runtime & permission status only — never clipboard or screenshots.")
            ) {
                HStack(spacing: 8) {
                    Button(L("导出日志", "Export Logs")) {
                        exportDiagnostics()
                    }
                    .settingsActionButton()

                    Button(L("在访达中显示", "Reveal")) {
                        DiagnosticLogger.revealInFinder()
                    }
                    .settingsActionButton()

                    Button(L("清空", "Clear")) {
                        DiagnosticLogger.clear()
                        DiagnosticLogger.info(.settings, "logs cleared")
                        diagnosticsMessage = L("日志已清空。", "Logs cleared.")
                        diagnosticsSucceeded = true
                    }
                    .settingsActionButton()
                }
            }
        }
    }

    func refreshAccessibilityStatus() {
        accessibilityGranted = AXIsProcessTrusted()
        if accessibilityGranted {
            appState.permissionMessage = nil
        }
    }

    func refreshScreenCaptureStatus() {
        screenCaptureGranted = CGPreflightScreenCaptureAccess()
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openScreenCaptureSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// 默认邮件应用是「邮件」时直接带上日志附件；否则（Outlook、网页邮箱等）用 mailto 打开
    /// 用户选的默认邮件应用，并在访达中选中日志，让用户手动拖进邮件。
    /// `composeEmail` 总是走「邮件」，不能在用户另选了默认邮件应用时使用。
    func sendFeedback() {
        let snapshot = DiagnosticLogger.makeSnapshot(from: appState)
        let subject = FeedbackMailPolicy.subject(snapshot: snapshot)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(AppIdentity.filePrefix)-Feedback", isDirectory: true)
        let logURL = directory.appendingPathComponent(DiagnosticLogPolicy.exportFileName(date: Date()))
        var attachment: URL?
        do {
            try? FileManager.default.removeItem(at: directory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try DiagnosticLogger.writeExport(to: logURL, snapshot: snapshot)
            attachment = logURL
        } catch {
            DiagnosticLogger.error(.settings, "feedback log export failed")
        }

        guard let recipient = FeedbackMailPolicy.recipient else {
            NSWorkspace.shared.open(FeedbackMailPolicy.issuesURL)
            if let attachment {
                NSWorkspace.shared.activateFileViewerSelecting([attachment])
                diagnosticsMessage = L("已打开 GitHub Issues，请拖入访达中选中的诊断日志。", "Opened GitHub Issues. Drag the selected log file from Finder into the issue.")
            } else {
                diagnosticsMessage = L("已打开 GitHub Issues；日志生成失败，可稍后用「导出日志」补发。", "Opened GitHub Issues. Log export failed; you can attach it later using \"Export Logs\".")
            }
            diagnosticsSucceeded = attachment != nil
            return
        }

        let defaultMailApp = NSWorkspace.shared
            .urlForApplication(toOpen: URL(string: "mailto:\(recipient)")!)
            .flatMap { Bundle(url: $0)?.bundleIdentifier }
        if let attachment, defaultMailApp == "com.apple.mail",
           let service = NSSharingService(named: .composeEmail) {
            let items: [Any] = [FeedbackMailPolicy.body(snapshot: snapshot, attachesLog: true), attachment]
            service.recipients = [recipient]
            service.subject = subject
            if service.canPerform(withItems: items) {
                service.perform(withItems: items)
                diagnosticsMessage = L("已打开邮件草稿，诊断日志已作为附件。", "Opened mail draft with diagnostic logs attached.")
                diagnosticsSucceeded = true
                DiagnosticLogger.info(.settings, "feedback compose with attachment")
                return
            }
        }

        let body = FeedbackMailPolicy.body(snapshot: snapshot, attachesLog: false)
        guard let url = FeedbackMailPolicy.mailtoURL(to: recipient, subject: subject, body: body),
              NSWorkspace.shared.open(url) else {
            diagnosticsMessage = L("未找到可用的邮件应用，请手动发送到 \(recipient)。", "No mail client found. Please send manually to \(recipient).")
            diagnosticsSucceeded = false
            DiagnosticLogger.warn(.settings, "feedback no mail client")
            if let attachment { NSWorkspace.shared.activateFileViewerSelecting([attachment]) }
            return
        }
        if let attachment {
            NSWorkspace.shared.activateFileViewerSelecting([attachment])
            diagnosticsMessage = L("已打开邮件应用，请把访达中选中的日志拖进邮件。", "Opened your mail app. Drag the selected log file from Finder into the email.")
        } else {
            diagnosticsMessage = L("已打开邮件应用；日志生成失败，可稍后用「导出日志」补发。", "Opened your mail app. Log export failed; you can attach it later using \"Export Logs\".")
        }
        diagnosticsSucceeded = attachment != nil
        DiagnosticLogger.info(.settings, "feedback compose via mailto")
    }

    private func exportDiagnostics() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = DiagnosticLogPolicy.exportFileName(date: Date())
        panel.title = L("导出诊断日志", "Export Diagnostic Logs")
        panel.message = L("导出后发给开发者，用于排查快捷键或截图无法唤起的问题。", "Export and send to the developer to troubleshoot shortcut or screenshot issues.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try DiagnosticLogger.writeExport(
                to: url,
                snapshot: DiagnosticLogger.makeSnapshot(from: appState)
            )
            diagnosticsMessage = L("已导出 \(url.lastPathComponent)", "Exported \(url.lastPathComponent)")
            diagnosticsSucceeded = true
            DiagnosticLogger.info(.settings, "export ok")
        } catch {
            diagnosticsMessage = L("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)")
            diagnosticsSucceeded = false
            DiagnosticLogger.error(.settings, "export failed")
        }
    }
}
