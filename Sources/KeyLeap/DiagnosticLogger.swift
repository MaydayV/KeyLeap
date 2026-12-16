import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import KeyLeapCore

enum DiagnosticLogger {
    private static let queue = DispatchQueue(label: AppIdentity.identifier("diagnostic-log"))
    @MainActor private static var sessionLaunchedAt = Date()

    static var logsDirectory: URL {
        AppPaths.supportDirectory.appendingPathComponent(
            DiagnosticLogPolicy.directoryName,
            isDirectory: true
        )
    }

    static var currentLogURL: URL {
        logsDirectory.appendingPathComponent(DiagnosticLogPolicy.currentFileName)
    }

    static var rotatedLogURL: URL {
        logsDirectory.appendingPathComponent(DiagnosticLogPolicy.rotatedFileName)
    }

    static var legacyLaunchLogURL: URL {
        AppPaths.supportDirectory.appendingPathComponent(DiagnosticLogPolicy.legacyLaunchFileName)
    }

    static func info(_ category: DiagnosticLogCategory, _ message: String) {
        log(.info, category, message)
    }

    static func warn(_ category: DiagnosticLogCategory, _ message: String) {
        log(.warn, category, message)
    }

    static func error(_ category: DiagnosticLogCategory, _ message: String) {
        log(.error, category, message)
    }

    static func log(_ level: DiagnosticLogLevel, _ category: DiagnosticLogCategory, _ message: String) {
        let line = DiagnosticLogPolicy.formatLine(
            date: Date(),
            level: level,
            category: category,
            message: message
        )
        queue.async {
            appendLine(line)
        }
    }

    static func flush() {
        queue.sync {}
    }

    @MainActor
    static func recordSessionStart(appState: AppState) {
        sessionLaunchedAt = Date()
        let snapshot = makeSnapshot(from: appState)
        info(.launch, snapshot.sessionLogMessage)
        info(.launch, snapshot.hotKeysLogMessage)
    }

    @MainActor
    static func makeSnapshot(from appState: AppState) -> DiagnosticExportSnapshot {
        let bundle = Bundle.main
        let version = stringInfo(bundle, "CFBundleShortVersionString") ?? "dev"
        let build = stringInfo(bundle, "CFBundleVersion") ?? "0"
        let bundleIdentifier = bundle.bundleIdentifier ?? AppIdentity.bundleIdentifier
        let instances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).count
        let settings = appState.settings
        let hotKeys: [(String, HotKey)] = [
            ("history", settings.historyHotKey),
            ("todo", settings.todoHotKey),
            ("collage", settings.collageHotKey),
            ("screenshot", settings.screenshotHotKey),
            ("ocrScreenshot", settings.ocrScreenshotHotKey),
            ("translateScreenshot", settings.translateScreenshotHotKey),
            ("recordScreenshot", settings.recordScreenshotHotKey)
        ] + settings.quickActions.map { binding in
            (binding.title, binding.hotKey)
        } + settings.screenshotQuickPresets.compactMap { preset in
            guard preset.assignedHotKey.isAssigned else { return nil }
            return ("preset:\(preset.displayTitle)", preset.assignedHotKey)
        }
        return DiagnosticExportSnapshot(
            version: version,
            build: build,
            bundlePath: bundle.bundlePath,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            pid: ProcessInfo.processInfo.processIdentifier,
            launchedAt: sessionLaunchedAt,
            instanceCount: instances,
            accessibilityTrusted: AXIsProcessTrusted(),
            screenCaptureGranted: CGPreflightScreenCaptureAccess(),
            persistenceState: PersistenceLoadStateDiagnostic.label(for: appState.persistenceLoadState),
            hotKeyFields: hotKeys.map { name, hotKey in
                "\(name)=\(hotKey.diagnosticToken)"
            },
            lastHotKeyMessage: appState.hotKeyMessage
        )
    }

    static func exportText(snapshot: DiagnosticExportSnapshot) -> String {
        queue.sync {
            DiagnosticExportDocument.assemble(
                snapshot: snapshot,
                rotatedLog: readIfPresent(rotatedLogURL),
                currentLog: readIfPresent(currentLogURL),
                legacyLaunchLog: readIfPresent(legacyLaunchLogURL)
            )
        }
    }

    static func writeExport(to url: URL, snapshot: DiagnosticExportSnapshot) throws {
        let text = exportText(snapshot: snapshot)
        try text.write(to: url, atomically: true, encoding: .utf8)
        enforceOwnerOnlyFilePermissions(at: url)
    }

    static func clear() {
        queue.sync {
            let fm = FileManager.default
            try? fm.removeItem(at: currentLogURL)
            try? fm.removeItem(at: rotatedLogURL)
        }
    }

    static func revealInFinder() {
        let directory = logsDirectory
        try? ensureSecureLogsDirectory(at: directory)
        NSWorkspace.shared.activateFileViewerSelecting([directory])
    }

    private static func appendLine(_ line: String) {
        let fm = FileManager.default
        try? ensureSecureLogsDirectory(at: logsDirectory)
        guard let data = (line + "\n").data(using: .utf8) else { return }
        let url = currentLogURL
        let currentSize = (try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        if DiagnosticLogPolicy.shouldRotate(currentFileByteCount: currentSize, incomingByteCount: data.count) {
            try? fm.removeItem(at: rotatedLogURL)
            try? fm.moveItem(at: url, to: rotatedLogURL)
            enforceOwnerOnlyFilePermissions(at: rotatedLogURL)
        }
        if fm.fileExists(atPath: url.path), let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            enforceOwnerOnlyFilePermissions(at: url)
        } else {
            try? data.write(to: url)
            enforceOwnerOnlyFilePermissions(at: url)
        }
    }

    private static func ensureSecureLogsDirectory(at directory: URL) throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }

    private static func enforceOwnerOnlyFilePermissions(at url: URL) {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func readIfPresent(_ url: URL) -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private static func stringInfo(_ bundle: Bundle, _ key: String) -> String? {
        guard let value = bundle.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension HotKey {
    var diagnosticToken: String {
        "\(displayString) key=\(keyCode) mods=0x\(String(modifierFlags, radix: 16))"
    }
}
