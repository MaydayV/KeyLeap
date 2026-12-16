import AppKit
import KeyLeapCore
import SwiftUI

private final class ControlCenterFloatingPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

@MainActor
final class StatusControlCenterPanelController: NSObject, NSWindowDelegate {
    private var panel: ControlCenterFloatingPanel?
    private var hostingController: NSHostingController<AnyView>?
    nonisolated(unsafe) private var globalMouseMonitor: Any?
    nonisolated(unsafe) private var localMouseMonitor: Any?
    private weak var anchorButton: NSStatusBarButton?
    private var debugPinned = false
    private var showDuringScreenSharing = true

    var onWillShow: (() -> Void)?
    var onDidClose: (() -> Void)?

    var isShown: Bool {
        panel?.isVisible == true
    }

    deinit {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
    }

    func show<Content: View>(
        relativeTo button: NSStatusBarButton,
        appearance: NSAppearance?,
        content: Content
    ) {
        removeMonitors()
        anchorButton = button

        let wrapped = StatusControlCenterShell(
            onPreferredSizeChange: { [weak self] size in
                self?.reposition(size: size)
            }
        ) {
            content
        }

        let hosting = NSHostingController(rootView: AnyView(wrapped))
        hosting.sizingOptions = [.preferredContentSize]
        hostingController = hosting

        let initialSize = hosting.view.fittingSize
        let window: ControlCenterFloatingPanel
        if let existing = panel {
            window = existing
        } else {
            let created = ControlCenterFloatingPanel(
                contentRect: NSRect(origin: .zero, size: initialSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.level = .statusBar
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.isMovable = false
            created.hidesOnDeactivate = false
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
            created.delegate = self
            created.onCancel = { [weak self] in
                self?.close()
            }
            panel = created
            window = created
        }

        window.appearance = appearance
        window.sharingType = showDuringScreenSharing ? .readOnly : .none
        window.contentViewController = hosting

        let measured = hosting.view.fittingSize
        reposition(size: measured)

        onWillShow?()
        window.orderFrontRegardless()
        window.makeKey()
        installMonitors()
    }

    func close() {
        removeMonitors()
        debugPinned = false
        guard let panel else { return }
        let wasVisible = panel.isVisible
        if wasVisible {
            panel.orderOut(nil)
        }
        panel.contentViewController = nil
        hostingController = nil
        anchorButton = nil
        if wasVisible {
            onDidClose?()
        }
    }

    func updateAppearance(_ appearance: NSAppearance?) {
        panel?.appearance = appearance
    }

    func setShowDuringScreenSharing(_ show: Bool) {
        showDuringScreenSharing = show
        panel?.sharingType = show ? .readOnly : .none
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isShown, !debugPinned, let panel else { return }
        let panelLevel = panel.level.rawValue
        let hasActivePopupMenu = NSApp.windows.contains {
            $0 !== panel && $0.isVisible && $0.level.rawValue > panelLevel
        }
        if !hasActivePopupMenu {
            close()
        }
    }

    private func reposition(size: NSSize) {
        guard let panel, let button = anchorButton, let buttonWindow = button.window,
              size.width > 0, size.height > 0 else {
            return
        }
        let rectInWindow = button.convert(button.bounds, to: nil)
        let buttonScreenRect = buttonWindow.convertToScreen(rectInWindow)
        let visibleFrame = (buttonWindow.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        let clampedWidth = min(ceil(size.width), max(280, visibleFrame.width - 16))
        let clampedHeight = min(ceil(size.height), max(240, visibleFrame.height - 16))
        var x = buttonScreenRect.midX - clampedWidth * 0.5
        x = min(max(x, visibleFrame.minX + 8), visibleFrame.maxX - clampedWidth - 8)
        let maxTopY = visibleFrame.maxY - 6
        let desiredY = buttonScreenRect.minY - 5 - clampedHeight
        let y = min(max(visibleFrame.minY + 8, desiredY), maxTopY - clampedHeight)

        let targetFrame = NSRect(x: round(x), y: round(y), width: clampedWidth, height: clampedHeight)
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
    }

    private func installMonitors() {
        guard !debugPinned else { return }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.close()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible else { return event }
            let eventWindow = event.window
            if eventWindow === panel {
                return event
            }
            if let eventWindow, eventWindow.level.rawValue > panel.level.rawValue {
                return event
            }
            if let button = self.anchorButton, let buttonWindow = button.window, eventWindow === buttonWindow {
                let pointInButton = button.convert(event.locationInWindow, from: nil)
                if button.bounds.contains(pointInButton) {
                    return event
                }
            }
            self.close()
            return event
        }
    }

    private func removeMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    #if KEYLEAP_DEBUG_TOOLS
    var debugWindowSnapshot: (windowNumber: Int, isVisible: Bool, level: Int, frame: NSRect)? {
        guard let panel, panel.isVisible else { return nil }
        return (panel.windowNumber, panel.isVisible, panel.level.rawValue, panel.frame)
    }

    func debugShow<Content: View>(
        centeredIn screen: NSScreen,
        appearance: NSAppearance?,
        content: Content
    ) {
        removeMonitors()
        anchorButton = nil
        debugPinned = true

        let wrapped = StatusControlCenterShell(
            onPreferredSizeChange: { [weak self] size in
                guard let self, self.debugPinned, let panel = self.panel,
                      size.width > 0, size.height > 0 else { return }
                let visible = (panel.screen ?? NSScreen.main)?.visibleFrame
                    ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
                let frame = NSRect(
                    x: round(visible.midX - size.width * 0.5),
                    y: round(visible.midY - size.height * 0.5),
                    width: ceil(size.width),
                    height: ceil(size.height)
                )
                if panel.frame != frame {
                    panel.setFrame(frame, display: true)
                }
            }
        ) {
            content
        }

        let hosting = NSHostingController(rootView: AnyView(wrapped))
        hosting.sizingOptions = [.preferredContentSize]
        hostingController = hosting

        let initialSize = hosting.view.fittingSize
        let window: ControlCenterFloatingPanel
        if let existing = panel {
            window = existing
        } else {
            let created = ControlCenterFloatingPanel(
                contentRect: NSRect(origin: .zero, size: initialSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.level = .statusBar
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.isMovable = false
            created.hidesOnDeactivate = false
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
            created.delegate = self
            created.onCancel = { [weak self] in
                self?.close()
            }
            panel = created
            window = created
        }

        window.appearance = appearance
        window.sharingType = showDuringScreenSharing ? .readOnly : .none
        window.contentViewController = hosting

        let measured = hosting.view.fittingSize
        let visible = screen.visibleFrame
        let centeredFrame = NSRect(
            x: round(visible.midX - measured.width * 0.5),
            y: round(visible.midY - measured.height * 0.5),
            width: ceil(measured.width),
            height: ceil(measured.height)
        )
        window.setFrame(centeredFrame, display: true)
        onWillShow?()
        window.orderFrontRegardless()
        window.makeKey()
    }
    #endif
}

private struct StatusControlCenterShell<Content: View>: View {
    let onPreferredSizeChange: (CGSize) -> Void
    @ViewBuilder let content: () -> Content

    @ObservedObject private var theme = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = theme.revision
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        content()
            .background {
                if reduceTransparency {
                    shape.fill(Color(nsColor: .windowBackgroundColor))
                } else if #available(macOS 26.0, *), PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency) {
                    Color.clear
                        .glassEffect(.regular, in: shape)
                } else {
                    NativeVisualEffectBackground(
                        material: .popover,
                        blendingMode: .behindWindow,
                        appearance: PanelTheme.nsAppearance
                    )
                }
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    PanelDesign.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08),
                    lineWidth: 0.5
                )
            )
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                onPreferredSizeChange(newSize)
            }
            .preferredColorScheme(PanelTheme.preferredColorScheme)
    }
}

struct StatusControlCenterView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var updates: UpdateManager
    let monitor: SystemMonitorEngine
    @ObservedObject private var pasteQueue = PasteQueueController.shared
    @ObservedObject private var pinBoard = ScreenshotPinBoard.shared
    @ObservedObject private var theme = PanelThemeController.shared

    var onHistory: () -> Void
    var onScreenshot: () -> Void
    var onOCRScreenshot: () -> Void
    var onTranslateScreenshot: () -> Void
    var onRecord: () -> Void
    var onScreenshotPreset: (ScreenshotQuickPreset) -> Void
    var onTodo: () -> Void
    var onCollage: () -> Void
    var onPauseDuration: (TimeInterval?) -> Void
    var onResumeMonitoring: () -> Void
    var onDisablePinClickThrough: () -> Void
    var onReopenClosedPin: () -> Void
    var onPasteQueueNext: () -> Void
    var onPasteQueueSkip: () -> Void
    var onPasteQueueClear: () -> Void
    var onSettings: () -> Void
    var onCheckUpdates: () -> Void
    var onQuit: () -> Void

    var body: some View {
        let _ = theme.revision
        VStack(spacing: 10) {
            topBentoSection

            if !appState.settings.screenshotQuickPresets.isEmpty {
                presetsTile
            }

            if appState.settings.systemMonitor.hasAnyPopoverMetric {
                StatusMonitorSectionView(
                    settings: appState.settings.systemMonitor,
                    monitor: monitor
                )
            }

            if pasteQueue.state.isActive || pinBoard.hasClickThroughPins || pinBoard.hasRecentlyClosedPins {
                activeToolsModule
            }

            bottomUtilityModule
        }
        .padding(12)
        .frame(width: 356)
        .preferredColorScheme(PanelTheme.preferredColorScheme)
    }

    // MARK: - Top Bento Grid

    private var topBentoSection: some View {
        HStack(alignment: .top, spacing: 10) {
            bentoContainer {
                VStack(spacing: 2) {
                    ControlActionRow(
                        symbol: "clock.arrow.circlepath",
                        title: L("剪贴板", "Clipboard"),
                        shortcut: appState.settings.historyHotKey.isAssigned ? appState.settings.historyHotKey.displayString : nil,
                        isHighlighted: true,
                        action: onHistory
                    )
                    ControlActionRow(
                        symbol: "camera.viewfinder",
                        title: L("区域截图", "Screenshot"),
                        shortcut: appState.settings.screenshotHotKey.isAssigned ? appState.settings.screenshotHotKey.displayString : nil,
                        isHighlighted: true,
                        action: onScreenshot
                    )
                    ControlActionRow(
                        symbol: "text.viewfinder",
                        title: L("AI 识别", "AI Recognition"),
                        shortcut: nil,
                        isHighlighted: false,
                        action: onOCRScreenshot
                    )
                    ControlActionRow(
                        symbol: "translate",
                        title: L("AI 翻译", "AI Translate"),
                        shortcut: nil,
                        isHighlighted: false,
                        action: onTranslateScreenshot
                    )
                    ControlActionRow(
                        symbol: "record.circle",
                        title: L("区域录屏", "Screen Recording"),
                        shortcut: nil,
                        isHighlighted: false,
                        action: onRecord
                    )
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, minHeight: 184, maxHeight: 184)

            VStack(spacing: 10) {
                monitoringPauseTile

                soundFeedbackTile

                HStack(spacing: 10) {
                    ControlSquareTile(
                        symbol: "checklist",
                        title: L("待办", "Todos"),
                        action: onTodo
                    )
                    ControlSquareTile(
                        symbol: "rectangle.grid.2x2",
                        title: L("拼图", "Collage"),
                        action: onCollage
                    )
                }
                .frame(width: 146, height: 68)
            }
            .frame(width: 146, height: 184)
        }
    }

    private var monitoringPauseTile: some View {
        bentoContainer {
            HStack(spacing: 6) {
                Button {
                    if appState.settings.isMonitoringPaused {
                        onResumeMonitoring()
                    } else {
                        onPauseDuration(15 * 60)
                    }
                } label: {
                    HStack(spacing: 7) {
                        ZStack {
                            Circle()
                                .fill(appState.settings.isMonitoringPaused ? PanelDesign.warning : controlIconNeutralFill)
                                .frame(width: 26, height: 26)
                            Image(systemName: appState.settings.isMonitoringPaused ? "pause.fill" : "clipboard")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(appState.settings.isMonitoringPaused ? .white : PanelDesign.textPrimary)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(appState.settings.isMonitoringPaused ? L("已暂停", "Paused") : L("监听中", "Listening"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(PanelDesign.textPrimary)
                                .lineLimit(1)
                            Text(pauseSubtitle)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(PanelDesign.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Menu {
                    if appState.settings.isMonitoringPaused {
                        Button(L("立即恢复监听", "Resume Monitoring"), action: onResumeMonitoring)
                        Divider()
                    }
                    Button(L("暂停 5 分钟", "Pause 5 Minutes")) { onPauseDuration(5 * 60) }
                    Button(L("暂停 15 分钟", "Pause 15 Minutes")) { onPauseDuration(15 * 60) }
                    Button(L("暂停 1 小时", "Pause 1 Hour")) { onPauseDuration(60 * 60) }
                    Divider()
                    Button(L("直到手动恢复", "Until Resumed")) { onPauseDuration(nil) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PanelDesign.textMuted)
                        .frame(width: 22, height: 26)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L("选择暂停时长", "Choose pause duration"))
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
        }
    }

    private var soundFeedbackTile: some View {
        let soundOn = appState.settings.soundFeedback.isEnabled
        return bentoContainer {
            Button {
                appState.updateSettings {
                    $0.soundFeedback.isEnabled.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(soundOn ? PanelDesign.accent : controlIconNeutralFill)
                            .frame(width: 26, height: 26)
                        Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(soundOn ? .white : PanelDesign.textPrimary)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("操作音效", "Sound"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(PanelDesign.textPrimary)
                            .lineLimit(1)
                        Text(soundOn ? L("已开启", "On") : L("已静音", "Muted"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(PanelDesign.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var pauseSubtitle: String {
        guard appState.settings.isMonitoringPaused else {
            return L("点击暂停", "Tap to pause")
        }
        guard let deadline = appState.pauseResumeDeadline else {
            return L("点击恢复", "Tap to resume")
        }
        let minutes = max(1, Int(ceil(deadline.timeIntervalSinceNow / 60)))
        return L("剩 \(minutes) 分钟", "\(minutes)m left")
    }

    private var presetsTile: some View {
        Menu {
            ForEach(appState.settings.screenshotQuickPresets) { preset in
                let rawName = preset.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let label = rawName.isEmpty ? L("截图预设", "Preset") : rawName
                Button(label) {
                    onScreenshotPreset(preset)
                }
            }
        } label: {
            bentoContainer {
                HStack(spacing: 6) {
                    Image(systemName: "camera.filters")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PanelDesign.accent)
                    Text(L("快速预设", "Presets"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(PanelDesign.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(PanelDesign.textMuted)
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }
}

// MARK: - Isolated 1Hz Monitor Grid

private struct StatusMonitorSectionView: View {
    let settings: SystemMonitorSettings
    @ObservedObject var monitor: SystemMonitorEngine
    @State private var copiedIPFeedback = false

    var body: some View {
        let metrics = settings.enabledPopoverMetrics
        let columns: [GridItem] = metrics.count == 1
            ? [GridItem(.flexible())]
            : [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ]
        VStack(spacing: 10) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(metrics) { metric in
                    switch metric {
                    case .cpu: cpuTile
                    case .ram: ramTile
                    case .network: networkTile
                    case .disk: diskTile
                    }
                }
            }

            if let expanded = monitor.expandedMetric {
                expandedMetricCard(for: expanded)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var cpuTile: some View {
        let cpu = monitor.snapshot.cpu
        let isExpanded = monitor.expandedMetric == .cpu
        let tint: Color = cpu.totalPercent >= 85
            ? PanelDesign.danger
            : (cpu.totalPercent >= 65 ? PanelDesign.warning : PanelDesign.accent.opacity(0.80))

        return Button { toggleExpanded(.cpu) } label: {
            bentoContainer(isSelected: isExpanded) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("CPU", systemImage: "cpu")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PanelDesign.textSecondary)
                            .labelStyle(CompactMetricLabelStyle(tint: tint))
                        Spacer(minLength: 0)
                        Text("\(Int(cpu.totalPercent.rounded()))%")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textPrimary)
                    }
                    .frame(height: 18)

                    SparklineView(samples: cpu.history, tint: tint)
                        .frame(height: 18)

                    HStack {
                        Text(L("用户 \(Int(cpu.userPercent.rounded()))%", "User \(Int(cpu.userPercent.rounded()))%"))
                        Spacer(minLength: 0)
                        Text(L("系统 \(Int(cpu.systemPercent.rounded()))%", "Sys \(Int(cpu.systemPercent.rounded()))%"))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(PanelDesign.textMuted)
                    .frame(height: 14)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
        }
        .buttonStyle(.plain)
    }

    private var ramTile: some View {
        let ram = monitor.snapshot.ram
        let isExpanded = monitor.expandedMetric == .ram
        let tint: Color = ram.pressure == .critical
            ? PanelDesign.danger
            : (ram.pressure == .warning ? PanelDesign.warning : PanelDesign.accent.opacity(0.80))

        return Button { toggleExpanded(.ram) } label: {
            bentoContainer(isSelected: isExpanded) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(L("内存", "RAM"), systemImage: "memorychip")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PanelDesign.textSecondary)
                            .labelStyle(CompactMetricLabelStyle(tint: tint))
                        Spacer(minLength: 0)
                        Text("\(Int(ram.usagePercent.rounded()))%")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textPrimary)
                    }
                    .frame(height: 18)

                    MonitorProgressBar(progress: ram.usagePercent / 100.0, tint: tint)
                        .frame(height: 6)
                        .frame(height: 18, alignment: .center)

                    HStack {
                        Text(SystemMonitorFormatting.formatMemoryPair(usedBytes: ram.usedBytes, totalBytes: ram.totalBytes))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(ram.pressure.title)
                            .foregroundStyle(ram.pressure == .normal ? PanelDesign.textMuted : tint)
                    }
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(PanelDesign.textMuted)
                    .frame(height: 14)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
        }
        .buttonStyle(.plain)
    }

    private var networkTile: some View {
        let net = monitor.snapshot.network
        let netUnit = settings.networkUnit
        let isExpanded = monitor.expandedMetric == .network
        let maxThroughput = max(net.downloadHistory.max() ?? 0, net.uploadHistory.max() ?? 0, 1024)
        let normalized = net.downloadHistory.map { min(100, ($0 / maxThroughput) * 100) }

        return Button { toggleExpanded(.network) } label: {
            bentoContainer(isSelected: isExpanded) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(L("网络", "Net"), systemImage: "network")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PanelDesign.textSecondary)
                            .labelStyle(CompactMetricLabelStyle(tint: PanelDesign.accent.opacity(0.80)))
                        Spacer(minLength: 0)
                        Text(net.interfaceName)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(PanelDesign.textMuted)
                    }
                    .frame(height: 18)

                    SparklineView(samples: normalized, tint: PanelDesign.accent.opacity(0.80))
                        .frame(height: 18)

                    HStack(spacing: 6) {
                        Text("↓\(SystemMonitorFormatting.formatRate(bytesPerSecond: net.downloadBytesPerSec, compact: true, unit: netUnit))")
                            .foregroundStyle(PanelDesign.textPrimary)
                        Spacer(minLength: 0)
                        Text("↑\(SystemMonitorFormatting.formatRate(bytesPerSecond: net.uploadBytesPerSec, compact: true, unit: netUnit))")
                            .foregroundStyle(PanelDesign.textSecondary)
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .frame(height: 14)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
        }
        .buttonStyle(.plain)
    }

    private var diskTile: some View {
        let disk = monitor.snapshot.disk
        let isExpanded = monitor.expandedMetric == .disk
        let tint: Color = disk.usagePercent >= 90 ? PanelDesign.warning : PanelDesign.accent.opacity(0.80)
        let freeStr = SystemMonitorFormatting.formatDiskCapacity(disk.freeBytes, compact: true)
        let totalStr = SystemMonitorFormatting.formatDiskCapacity(disk.totalBytes, compact: true)

        return Button { toggleExpanded(.disk) } label: {
            bentoContainer(isSelected: isExpanded) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(L("磁盘", "Disk"), systemImage: "internaldrive")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PanelDesign.textSecondary)
                            .labelStyle(CompactMetricLabelStyle(tint: tint))
                        Spacer(minLength: 0)
                        Text(L("剩 \(freeStr)/\(totalStr)", "\(freeStr)/\(totalStr)"))
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textMuted)
                            .lineLimit(1)
                    }
                    .frame(height: 18)

                    MonitorProgressBar(progress: disk.usagePercent / 100.0, tint: tint)
                        .frame(height: 6)
                        .frame(height: 18, alignment: .center)

                    HStack(spacing: 6) {
                        Text("\(L("读", "R")) \(SystemMonitorFormatting.formatRate(bytesPerSecond: disk.readBytesPerSec, compact: true))")
                        Spacer(minLength: 0)
                        Text("\(L("写", "W")) \(SystemMonitorFormatting.formatRate(bytesPerSecond: disk.writeBytesPerSec, compact: true))")
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(PanelDesign.textSecondary)
                    .frame(height: 14)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func expandedMetricCard(for metric: SystemMonitorMetric) -> some View {
        bentoContainer {
            VStack(alignment: .leading, spacing: 7) {
                switch metric {
                case .cpu:
                    let cpu = monitor.snapshot.cpu
                    detailHeader(
                        title: L("处理器负载与 Top 进程", "Processor & Top Processes"),
                        subtitle: String(format: L("用户 %.0f%% · 系统 %.0f%%", "User %.0f%% · Sys %.0f%%"), cpu.userPercent, cpu.systemPercent)
                    )
                    processRows(cpu.topProcesses)

                case .ram:
                    let ram = monitor.snapshot.ram
                    detailHeader(
                        title: L("内存占用与 Top 进程", "Memory & Top Processes"),
                        subtitle: "\(SystemMonitorFormatting.formatGigabytes(ram.usedBytes)) / \(SystemMonitorFormatting.formatGigabytes(ram.totalBytes)) · \(L("交换内存", "Swap")) \(SystemMonitorFormatting.formatGigabytes(ram.swapUsedBytes))"
                    )
                    processRows(ram.topProcesses)

                case .network:
                    let net = monitor.snapshot.network
                    let netUnit = settings.networkUnit
                    detailHeader(
                        title: L("网络详情 (\(net.interfaceName))", "Network Details (\(net.interfaceName))"),
                        subtitle: "↓ \(SystemMonitorFormatting.formatRate(bytesPerSecond: net.downloadBytesPerSec, unit: netUnit)) · ↑ \(SystemMonitorFormatting.formatRate(bytesPerSecond: net.uploadBytesPerSec, unit: netUnit))"
                    )
                    HStack {
                        Text(L("本机地址", "Local IP"))
                            .font(.system(size: 11))
                            .foregroundStyle(PanelDesign.textSecondary)
                        Spacer()
                        if let ip = net.localIP {
                            Button {
                                ClipboardCoordinator.shared.writeString(ip, policy: .ignore)
                                copiedIPFeedback = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                                    copiedIPFeedback = false
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(copiedIPFeedback ? L("已复制", "Copied") : ip)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundStyle(copiedIPFeedback ? PanelDesign.success : PanelDesign.accent)
                                    Image(systemName: copiedIPFeedback ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 10))
                                        .foregroundStyle(copiedIPFeedback ? PanelDesign.success : PanelDesign.textMuted)
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(L("未连接", "Disconnected"))
                                .font(.system(size: 11))
                                .foregroundStyle(PanelDesign.textMuted)
                        }
                    }

                case .disk:
                    let disk = monitor.snapshot.disk
                    detailHeader(
                        title: L("系统卷容量", "System Volume"),
                        subtitle: L(
                            "已用 \(SystemMonitorFormatting.formatDiskCapacity(disk.usedBytes)) / 总计 \(SystemMonitorFormatting.formatDiskCapacity(disk.totalBytes))",
                            "\(SystemMonitorFormatting.formatDiskCapacity(disk.usedBytes)) / \(SystemMonitorFormatting.formatDiskCapacity(disk.totalBytes))"
                        )
                    )
                    HStack {
                        Text(L("实时读写", "Throughput"))
                            .font(.system(size: 11))
                            .foregroundStyle(PanelDesign.textSecondary)
                        Spacer()
                        Text("\(L("读", "R")) \(SystemMonitorFormatting.formatRate(bytesPerSecond: disk.readBytesPerSec)) · \(L("写", "W")) \(SystemMonitorFormatting.formatRate(bytesPerSecond: disk.writeBytesPerSec))")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textPrimary)
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
        }
    }

    private func detailHeader(title: String, subtitle: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)
            Spacer(minLength: 4)
            Text(subtitle)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(PanelDesign.textMuted)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func processRows(_ processes: [MonitorProcessItem]) -> some View {
        if processes.isEmpty {
            Text(L("正在采集进程负载…", "Sampling top processes…"))
                .font(.system(size: 10.5))
                .foregroundStyle(PanelDesign.textMuted)
        } else {
            VStack(spacing: 3) {
                ForEach(processes) { proc in
                    HStack(spacing: 6) {
                        Text(proc.name)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PanelDesign.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(proc.valueText)
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textSecondary)
                    }
                }
            }
        }
    }

    private func toggleExpanded(_ metric: SystemMonitorMetric) {
        withAnimation(.easeOut(duration: 0.16)) {
            monitor.expandedMetric = (monitor.expandedMetric == metric) ? nil : metric
        }
    }

    private func bentoContainer<Content: View>(
        isSelected: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .modifier(ControlBentoSurface(isSelected: isSelected))
    }
}

private struct ControlBentoSurface: ViewModifier {
    var isSelected = false
    var isHovered = false
    var cornerRadius: CGFloat = 14

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let baseFill: Color = if reduceTransparency {
            Color(nsColor: .controlBackgroundColor)
        } else if isSelected {
            PanelDesign.isDark ? Color.white.opacity(0.18) : Color.white.opacity(0.92)
        } else if isHovered {
            PanelDesign.isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.86)
        } else {
            PanelDesign.isDark ? Color.white.opacity(0.10) : Color.white.opacity(0.74)
        }
        let strokeColor = isSelected
            ? PanelDesign.accent.opacity(0.55)
            : (PanelDesign.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
        let shadowColor = PanelDesign.isDark ? Color.black.opacity(0.22) : Color.black.opacity(0.06)

        content
            .background(shape.fill(baseFill))
            .overlay(shape.strokeBorder(strokeColor, lineWidth: isSelected ? 1 : 0.5))
            .shadow(color: shadowColor, radius: 4, x: 0, y: 1.5)
    }
}

private extension StatusControlCenterView {
    var activeToolsModule: some View {
        bentoContainer {
            VStack(spacing: 6) {
                if pasteQueue.state.isActive {
                    HStack(spacing: 6) {
                        Label(
                            L("粘贴队列 · 剩 \(pasteQueue.state.remainingCount) 条", "Paste Queue · \(pasteQueue.state.remainingCount) left"),
                            systemImage: "list.number"
                        )
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelDesign.textPrimary)
                        Spacer(minLength: 4)
                        Button(L("下一条", "Next"), action: onPasteQueueNext)
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        Button(L("跳过", "Skip"), action: onPasteQueueSkip)
                            .buttonStyle(.borderless)
                            .controlSize(.mini)
                        Button(action: onPasteQueueClear) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                    }
                }

                if pinBoard.hasClickThroughPins || pinBoard.hasRecentlyClosedPins {
                    HStack(spacing: 6) {
                        if pinBoard.hasClickThroughPins {
                            Button(action: onDisablePinClickThrough) {
                                Label(L("取消贴图穿透", "Disable Click-Through"), systemImage: "hand.raised.slash")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        if pinBoard.hasRecentlyClosedPins {
                            Button(action: onReopenClosedPin) {
                                Label(L("恢复关闭贴图", "Reopen Closed Pin"), systemImage: "arrow.uturn.backward.circle")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    // MARK: - Bottom Utility Bar

    var bottomUtilityModule: some View {
        bentoContainer {
            HStack(spacing: 8) {
                if let updateVer = updates.pendingInstallVersion ?? updates.availableVersion {
                    Button(action: onCheckUpdates) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(L("更新 v\(updateVer)", "Update v\(updateVer)"))
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(PanelDesign.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(PanelDesign.accent.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: onHistory) {
                        Text("\(AppIdentity.displayName) · \(L("\(appState.records.count) 条记录", "\(appState.records.count) items"))")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textMuted)
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 4)

                ControlFooterButton(
                    symbol: "gearshape",
                    title: L("设置", "Settings"),
                    action: onSettings
                )
                .fixedSize()

                ControlFooterButton(
                    symbol: "power",
                    title: L("退出", "Quit"),
                    action: onQuit
                )
                .fixedSize()
            }
            .padding(.horizontal, 8)
            .frame(height: 36)
        }
    }

    // MARK: - Bento Surface Helpers

    var controlIconNeutralFill: Color {
        PanelDesign.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.07)
    }

    func bentoContainer<Content: View>(
        isSelected: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .modifier(ControlBentoSurface(isSelected: isSelected))
    }
}

// MARK: - Control Center Subcomponents

private struct ControlActionRow: View {
    let symbol: String
    let title: String
    let shortcut: String?
    let isHighlighted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isHighlighted ? PanelDesign.accent : (PanelDesign.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.07)))
                        .frame(width: 24, height: 24)
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isHighlighted ? .white : PanelDesign.textPrimary)
                }

                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelDesign.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(PanelDesign.textMuted)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .buttonStyle(HoverSurfaceButtonStyle(cornerRadius: 8))
    }
}

private struct ControlSquareTile: View {
    let symbol: String
    let title: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(PanelDesign.textPrimary)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelDesign.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(ControlBentoSurface(isHovered: isHovered))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ControlFooterButton: View {
    let symbol: String
    let title: String
    var hasBadge = false
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(
                isDisabled
                    ? PanelDesign.textMuted
                    : (hasBadge ? PanelDesign.accent : PanelDesign.textSecondary)
            )
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
        }
        .buttonStyle(HoverSurfaceButtonStyle(cornerRadius: 8))
        .disabled(isDisabled)
    }
}

private struct CompactMetricLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            configuration.title
        }
    }
}

private struct SparklineView: View {
    let samples: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let points = normalizedPoints(width: w, height: h)

            ZStack {
                if points.count >= 2 {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: h))
                        for p in points { path.addLine(to: p) }
                        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: h))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.28), tint.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Path { path in
                        path.move(to: points[0])
                        for p in points.dropFirst() { path.addLine(to: p) }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                } else {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: h * 0.72))
                        path.addLine(to: CGPoint(x: w, y: h * 0.72))
                    }
                    .stroke(tint.opacity(0.35), lineWidth: 1)
                }
            }
        }
    }

    private func normalizedPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard !samples.isEmpty, width > 0, height > 0 else { return [] }
        let count = samples.count
        let step = count > 1 ? width / CGFloat(count - 1) : 0
        return samples.enumerated().map { idx, val in
            let clamped = min(100, max(0, val)) / 100.0
            let y = height - CGFloat(clamped) * (height - 2) - 1
            return CGPoint(x: CGFloat(idx) * step, y: y)
        }
    }
}

private struct MonitorProgressBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(1, max(0, progress.isFinite ? progress : 0))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(PanelDesign.isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: max(4, proxy.size.width * clamped))
            }
        }
    }
}
