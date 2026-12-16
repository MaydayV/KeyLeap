import AppKit
import Combine
import KeyLeapCore
import CoreGraphics
import Darwin
import QuartzCore
import SwiftUI

/// 启动时接入的系统能力。正式版全部开启；调试版可以用启动参数关掉，避免和正式版抢快捷键、菜单栏图标或剪贴板。
struct SystemIntegrations {
    var updates = true
    var statusItem = true
    var clipboardMonitor = true
    var hotKeys = true
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var statusItemMenu: NSMenu?
    private let appState = AppState()
    private let clipboardCoordinator = ClipboardCoordinator.shared
    private var hotKeyManager: HotKeyManager?
    private var historyPanel: FloatingPanelController?
    private var todoEdgeDock: TodoEdgeDockController?
    private var settingsPanel: FloatingPanelController?
    private var collagePanel: FloatingPanelController?
    private let updateManager = UpdateManager()
    private var pasteTargetApplication: NSRunningApplication?
    private let externalApplicationTracker = ExternalApplicationTracker()
    private let screenRecordController = ScreenRecordController()
    private let screenshotController = ScreenshotCaptureController()
    private var historyPrewarmTask: Task<Void, Never>?
    private var settingsTeardownTask: Task<Void, Never>?
    private var collageTeardownTask: Task<Void, Never>?
    private var allocatorReliefTask: Task<Void, Never>?
    private var lastSettingsFrame: NSRect?
    private var lastCollageFrame: NSRect?
    private var hasCollageDraftContent = false
    private var pauseResumeTask: Task<Void, Never>?
    private var pauseAppearanceObservation: AnyCancellable?
    private let systemMonitor = SystemMonitorEngine()
    private var statusPanelController: StatusControlCenterPanelController?
    private var statusItemBrandImage: NSImage?
    private var latestMonitoringPaused = false
    private var latestMenuBarPayload: SystemMonitorMenuBarPayload?
    private var systemMonitorSettingsObservation: AnyCancellable?
    private var systemMonitorSummaryObservation: AnyCancellable?
    #if KEYLEAP_DEBUG_TOOLS
    private let debugTools: DebugToolsSession

    init(debugTools: DebugToolsSession) {
        self.debugTools = debugTools
        super.init()
    }
    #else
    private let instanceLock: SingleInstanceLock

    init(instanceLock: SingleInstanceLock) {
        self.instanceLock = instanceLock
        super.init()
    }
    #endif

    private var systemIntegrations: SystemIntegrations {
        #if KEYLEAP_DEBUG_TOOLS
        debugTools.systemIntegrations
        #else
        SystemIntegrations()
        #endif
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DiagnosticLogger.info(.launch, "applicationDidFinishLaunching")
        NSApplication.shared.setActivationPolicy(.accessory)
        installStandardEditMenu()
        let integrations = systemIntegrations
        appState.load()
        AppNotificationCenter.shared.configure(onOpenUpdate: { [weak self] in
            self?.updateManager.checkForUpdates()
        })
        if integrations.updates {
            if updateManager.isConfigured {
                DiagnosticLogger.info(.launch, "Sparkle updater configured")
            }
            updateManager.isBusy = { [weak self] in self?.isBusyForAutomaticUpdate ?? false }
            updateManager.start()
        }
        DiagnosticLogger.recordSessionStart(appState: appState)
        appState.refreshLaunchAtLoginStatus()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.appState.cleanupExpiredRecords()
        }
        Task.detached(priority: .utility) {
            ScreenRecordController.sweepStaleTemporaryArtifacts()
        }

        configurePanels()
        PanelThemeController.shared.startObservingSystemAppearance()
        PanelThemeController.shared.onSystemAppearanceThemeChanged = { [weak self] in
            self?.applyThemeSetting()
        }
        applyThemeSetting()
        if integrations.statusItem {
            configureStatusItem()
        }
        applyLanguageSetting()

        clipboardCoordinator.configure(appState: appState)
        PasteQueueController.shared.configure(appState: appState, externalApplicationTracker: externalApplicationTracker)
        ScreenshotPinBoard.shared.configure(appState: appState)
        ScreenshotPinBoard.shared.onEditPinRequested = { [weak self] pinID, payload, pinFrame, screen in
            self?.screenshotController.startPinEdit(
                pinID: pinID,
                payload: payload,
                pinFrame: pinFrame,
                screen: screen
            )
        }
        ScreenshotPinBoard.shared.onPinBoardStateChanged = nil
        if appState.settings.restorePinsOnLaunch {
            ScreenshotPinBoard.shared.restorePersistedPinsOnLaunch()
        } else {
            ScreenshotPinBoard.shared.discardStaleOpenPinsOnLaunch()
        }
        if integrations.clipboardMonitor {
            clipboardCoordinator.start()
        }

        screenRecordController.configure(appState: appState)
        screenshotController.configure(
            appState: appState,
            screenRecordController: screenRecordController,
            onPermissionNeeded: { [weak self] in self?.showSettingsPanel() }
        )
        #if KEYLEAP_DEBUG_TOOLS
        screenshotController.allowSelfSnap = debugTools.options.allowSelfSnap
        #endif

        if integrations.hotKeys {
            hotKeyManager = HotKeyManager(
                assignments: HotKeyAssignmentSet.from(settings: appState.settings),
                onHistory: { [weak self] in self?.showHistoryPanel() },
                onTodo: { [weak self] in self?.handleTodoHotKey() },
                onCollage: { [weak self] in self?.showCollagePanel() },
                onScreenshot: { [weak self] in self?.startScreenshot() },
                onOCRScreenshot: { [weak self] in self?.startScreenshot(postSelectionAction: .ocr) },
                onTranslateScreenshot: { [weak self] in self?.startScreenshot(postSelectionAction: .translate) },
                onRecordScreenshot: { [weak self] in self?.startScreenshot(postSelectionAction: .record) },
                onQuickAction: { [weak self] binding in self?.performQuickAction(binding) },
                onScreenshotPreset: { [weak self] preset in self?.startScreenshot(preset: preset) },
                onPinClickThroughToggle: { ScreenshotPinBoard.shared.toggleAllClickThrough() },
                onPasteQueueNext: { PasteQueueController.shared.pasteNext() }
            )
            hotKeyManager?.onRegistrationFailure = { [weak self] message in
                self?.appState.hotKeyMessage = message
            }
            _ = hotKeyManager?.start()
            ShortcutRecordingState.shared.onRecordingChange = { [weak hotKeyManager] recording in
                hotKeyManager?.setSuspended(recording)
            }
            appState.onHotKeysRequested = { [weak self] assignments in
                self?.hotKeyManager?.update(assignments) ?? false
            }
        }
        appState.onSettingsChanged = { [weak self] change, _ in
            if change.autoHideChanged {
                self?.applyAutoHideSetting()
            }
            if change.themeChanged {
                self?.applyThemeSetting()
            }
            if change.languageChanged {
                self?.applyLanguageSetting()
            }
            if change.panelPlacementChanged {
                self?.applyPanelPlacementSettings()
            }
            if change.screenSharingVisibilityChanged {
                self?.applyScreenSharingVisibilitySetting()
            }
        }
        appState.onReclaimIdleMemory = { [weak self] in
            self?.reclaimIdleCachesIfAllPanelsHidden()
        }
        latestMonitoringPaused = appState.settings.isMonitoringPaused
        pauseAppearanceObservation = appState.$settings
            .map(\.isMonitoringPaused)
            .removeDuplicates()
            .sink { [weak self] paused in
                guard let self else { return }
                self.latestMonitoringPaused = paused
                if !paused {
                    self.pauseResumeTask?.cancel()
                    self.pauseResumeTask = nil
                    self.appState.pauseResumeDeadline = nil
                }
                self.updateStatusItemAppearance(
                    isPaused: paused,
                    menuBarPayload: .some(self.latestMenuBarPayload)
                )
            }
        systemMonitor.applySettings(appState.settings.systemMonitor)
        latestMenuBarPayload = systemMonitor.menuBarDisplayPayload
        systemMonitorSettingsObservation = appState.$settings
            .map(\.systemMonitor)
            .removeDuplicates()
            .sink { [weak self] monitorSettings in
                self?.systemMonitor.applySettings(monitorSettings)
            }
        systemMonitorSummaryObservation = systemMonitor.$menuBarDisplayPayload
            .removeDuplicates()
            .sink { [weak self] payload in
                guard let self else { return }
                self.latestMenuBarPayload = payload
                self.updateStatusItemAppearance(
                    isPaused: self.latestMonitoringPaused,
                    menuBarPayload: .some(payload)
                )
            }
        #if KEYLEAP_DEBUG_TOOLS
        debugTools.didFinishLaunching(appDelegate: self, appState: appState)
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        #if KEYLEAP_DEBUG_TOOLS
        debugTools.stopControlPlane()
        #endif
        hotKeyManager?.stop()
        pauseResumeTask?.cancel()
        pauseResumeTask = nil
        pauseAppearanceObservation = nil
        systemMonitorSettingsObservation = nil
        systemMonitorSummaryObservation = nil
        closeStatusPopover()
        todoEdgeDock?.tearDown()
        screenRecordController.cancelForTermination()
        clipboardCoordinator.stop()
        PinPersistenceStore.shared.flush()
        appState.flushPendingSave()
        appState.cancelActiveExports()
        appState.closePersistence()
        DiagnosticLogger.flush()
        #if KEYLEAP_DEBUG_TOOLS
        debugTools.releaseInstanceLock()
        #else
        instanceLock.release()
        #endif
    }

    private func configurePanels() {
        historyPanel = FloatingPanelController(
            title: L("复制历史", "Clipboard History"),
            size: NSSize(width: 720, height: 520),
            presentation: historyPanelPresentation
        )
        // 设置与拼图窗口改为首次打开时懒创建；待办使用极轻量的边缘灵动贴片控制器按设置贴靠屏边。
        let dock = TodoEdgeDockController(appState: appState)
        dock.onVerticalRatioCommitted = { [weak self] ratio in
            self?.appState.updateSettings { $0.todoEdgeDockVerticalRatio = ratio }
        }
        dock.onExpandedChange = { [weak self] expanded in
            guard let self, !expanded else { return }
            self.reclaimIdleCachesIfAllPanelsHidden()
        }
        todoEdgeDock = dock
        applyAutoHideSetting()
        applyScreenSharingVisibilitySetting()

        configureHistoryPanelContent()
        scheduleHistoryPanelPrewarm()
    }

    /// Accessory apps ship without an Edit menu, so standard text shortcuts never dispatch.
    private func installStandardEditMenu() {
        let mainMenu = NSMenu()
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L("编辑", "Edit"))
        editItem.submenu = editMenu
        editMenu.addItem(NSMenuItem(title: L("撤销", "Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: L("重做", "Redo"), action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: L("剪切", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: L("复制", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: L("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: L("全选", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    private func makeMenuItem(
        title: String,
        symbol: String,
        action: Selector?,
        keyEquivalent: String = ""
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            image.isTemplate = true
            item.image = image
        }
        return item
    }

    private func populateStatusItemMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let historyTitle = appState.settings.historyHotKey.isAssigned
            ? L("剪贴板历史 (\(appState.settings.historyHotKey.displayString))", "Clipboard History (\(appState.settings.historyHotKey.displayString))")
            : L("剪贴板历史", "Clipboard History")
        menu.addItem(makeMenuItem(title: historyTitle, symbol: "clock.arrow.circlepath", action: #selector(showHistoryPanelAction)))
        let todoTitle = appState.settings.todoHotKey.isAssigned
            ? L("待办清单 (\(appState.settings.todoHotKey.displayString))", "Todo List (\(appState.settings.todoHotKey.displayString))")
            : L("待办清单", "Todo List")
        menu.addItem(makeMenuItem(title: todoTitle, symbol: "checklist", action: #selector(showTodoPanelAction)))
        menu.addItem(.separator())

        let screenshotTitle = appState.settings.screenshotHotKey.isAssigned
            ? L("区域截图 (\(appState.settings.screenshotHotKey.displayString))", "Screenshot (\(appState.settings.screenshotHotKey.displayString))")
            : L("区域截图", "Screenshot")
        menu.addItem(makeMenuItem(title: screenshotTitle, symbol: "camera.viewfinder", action: #selector(startScreenshotAction)))

        let presets = appState.settings.screenshotQuickPresets
        if !presets.isEmpty {
            let presetSubmenu = NSMenu()
            for preset in presets {
                let rawName = preset.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let baseName = rawName.isEmpty ? L("截图预设", "Preset") : rawName
                let title = (preset.hotKey?.isAssigned == true)
                    ? "\(baseName) (\(preset.hotKey!.displayString))"
                    : baseName
                let item = makeMenuItem(title: title, symbol: "camera.filters", action: #selector(startScreenshotPresetMenuAction(_:)))
                item.representedObject = preset.id.uuidString
                presetSubmenu.addItem(item)
            }
            let presetsRoot = makeMenuItem(title: L("快速截图预设", "Quick Presets"), symbol: "camera.filters", action: nil)
            presetsRoot.submenu = presetSubmenu
            menu.addItem(presetsRoot)
        }

        menu.addItem(makeMenuItem(title: L("OCR 识别截图", "OCR Screenshot"), symbol: "text.viewfinder", action: #selector(startOCRScreenshotAction)))
        menu.addItem(makeMenuItem(title: L("翻译截图", "Translate Screenshot"), symbol: "translate", action: #selector(startTranslateScreenshotAction)))
        menu.addItem(makeMenuItem(title: L("区域录屏", "Screen Recording"), symbol: "record.circle", action: #selector(startRecordScreenshotAction)))
        menu.addItem(makeMenuItem(title: L("拼图工作台", "Image Collage"), symbol: "rectangle.grid.2x2", action: #selector(showCollagePanelAction)))

        if ScreenshotPinBoard.shared.hasClickThroughPins || ScreenshotPinBoard.shared.hasRecentlyClosedPins {
            menu.addItem(.separator())
        }
        if ScreenshotPinBoard.shared.hasClickThroughPins {
            let toggleKey = appState.settings.pinClickThroughToggleHotKey
            let title = toggleKey.isAssigned
                ? L("取消全部贴图穿透（\(toggleKey.displayString)）", "Disable All Pin Click-Through (\(toggleKey.displayString))")
                : L("取消全部贴图穿透", "Disable All Pin Click-Through")
            menu.addItem(makeMenuItem(
                title: title,
                symbol: "hand.raised.slash",
                action: #selector(disableAllPinClickThroughAction)
            ))
        }
        if ScreenshotPinBoard.shared.hasRecentlyClosedPins {
            menu.addItem(makeMenuItem(
                title: L("恢复最近关闭的贴图", "Reopen Closed Pin"),
                symbol: "arrow.uturn.backward.circle",
                action: #selector(reopenClosedPinAction)
            ))
        }

        if PasteQueueController.shared.state.isActive {
            menu.addItem(.separator())
            let remaining = PasteQueueController.shared.state.remainingCount
            menu.addItem(makeMenuItem(
                title: L("顺序粘贴下一条（剩余 \(remaining) 条）", "Paste Next in Queue (\(remaining) left)"),
                symbol: "list.number",
                action: #selector(pasteQueueNextMenuAction)
            ))
            menu.addItem(makeMenuItem(
                title: L("跳过当前队列项", "Skip Current Queue Item"),
                symbol: "forward.frame",
                action: #selector(pasteQueueSkipMenuAction)
            ))
            menu.addItem(makeMenuItem(
                title: L("清空顺序粘贴队列", "Clear Paste Queue"),
                symbol: "xmark.circle",
                action: #selector(pasteQueueClearMenuAction)
            ))
        }

        menu.addItem(.separator())
        menu.addItem(makeMenuItem(
            title: L("打开保存文件夹", "Open Export Folder"),
            symbol: "folder",
            action: #selector(openExportFolderAction)
        ))

        if appState.settings.isMonitoringPaused {
            let remainingLabel: String = {
                guard let deadline = appState.pauseResumeDeadline else { return "" }
                let minutesLeft = max(1, Int(ceil(deadline.timeIntervalSinceNow / 60)))
                return L("（剩余 \(minutesLeft) 分钟）", " (\(minutesLeft) min left)")
            }()
            menu.addItem(makeMenuItem(
                title: L("恢复剪贴板监听", "Resume Clipboard Monitoring") + remainingLabel,
                symbol: "play.circle",
                action: #selector(resumeMonitoringAction)
            ))
        } else {
            let pauseSubmenu = NSMenu()
            let intervals: [(String, TimeInterval)] = [
                (L("暂停 5 分钟", "For 5 Minutes"), 5 * 60),
                (L("暂停 15 分钟", "For 15 Minutes"), 15 * 60),
                (L("暂停 1 小时", "For 1 Hour"), 60 * 60)
            ]
            for (title, seconds) in intervals {
                let item = NSMenuItem(title: title, action: #selector(pauseMonitoringForDurationAction(_:)), keyEquivalent: "")
                item.representedObject = NSNumber(value: seconds)
                pauseSubmenu.addItem(item)
            }
            pauseSubmenu.addItem(.separator())
            pauseSubmenu.addItem(NSMenuItem(
                title: L("直到手动恢复", "Until Resumed"),
                action: #selector(pauseMonitoringIndefinitelyAction),
                keyEquivalent: ""
            ))
            let pauseRoot = makeMenuItem(
                title: L("暂停剪贴板监听", "Pause Clipboard Monitoring"),
                symbol: "pause.circle",
                action: nil
            )
            pauseRoot.submenu = pauseSubmenu
            menu.addItem(pauseRoot)
        }

        menu.addItem(makeMenuItem(title: L("设置…", "Settings…"), symbol: "gearshape", action: #selector(showSettingsPanelAction), keyEquivalent: ","))
        let updateItem = makeMenuItem(title: L("检查更新…", "Check for Updates…"), symbol: "arrow.triangle.2.circlepath", action: #selector(checkForUpdatesAction))
        updateItem.isEnabled = updateManager.isConfigured
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menu.addItem(makeMenuItem(title: L("退出 \(AppIdentity.displayName)", "Quit \(AppIdentity.displayName)"), symbol: "power", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func showHistoryPanelAction() {
        showHistoryPanel()
    }

    @objc private func showTodoPanelAction() {
        handleTodoHotKey()
    }

    @objc private func startScreenshotAction() {
        startScreenshot()
    }

    @objc private func startOCRScreenshotAction() {
        startScreenshot(postSelectionAction: .ocr)
    }

    @objc private func startTranslateScreenshotAction() {
        startScreenshot(postSelectionAction: .translate)
    }

    @objc private func startRecordScreenshotAction() {
        startScreenshot(postSelectionAction: .record)
    }

    @objc private func showCollagePanelAction() {
        showCollagePanel()
    }

    @objc private func pauseMonitoringForDurationAction(_ sender: NSMenuItem) {
        let seconds = (sender.representedObject as? NSNumber)?.doubleValue
        pauseMonitoring(duration: seconds)
    }

    @objc private func pauseMonitoringIndefinitelyAction() {
        pauseMonitoring(duration: nil)
    }

    @objc private func resumeMonitoringAction() {
        pauseResumeTask?.cancel()
        pauseResumeTask = nil
        appState.pauseResumeDeadline = nil
        latestMonitoringPaused = false
        appState.updateSettings { $0.isMonitoringPaused = false }
        updateStatusItemAppearance(isPaused: false)
    }

    private func pauseMonitoring(duration: TimeInterval?) {
        pauseResumeTask?.cancel()
        pauseResumeTask = nil
        latestMonitoringPaused = true
        if let duration, duration > 0 {
            appState.pauseResumeDeadline = Date().addingTimeInterval(duration)
            appState.updateSettings { $0.isMonitoringPaused = true }
            pauseResumeTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.resumeMonitoringAction()
            }
        } else {
            appState.pauseResumeDeadline = nil
            appState.updateSettings { $0.isMonitoringPaused = true }
        }
        updateStatusItemAppearance(isPaused: true)
    }

    private func updateStatusItemAppearance(
        isPaused: Bool? = nil,
        menuBarPayload: SystemMonitorMenuBarPayload?? = nil
    ) {
        guard let item = statusItem, let button = item.button else { return }
        let paused = isPaused ?? latestMonitoringPaused
        let payload = menuBarPayload ?? latestMenuBarPayload
        button.alphaValue = paused ? 0.45 : 1.0
        if let payload,
           let rendered = SystemMonitorMenuBarRenderer.renderImage(
               payload: payload,
               brandImage: statusItemBrandImage
           ) {
            item.length = NSStatusItem.variableLength
            button.image = rendered
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
        } else if let brand = statusItemBrandImage {
            item.length = NSStatusItem.squareLength
            button.image = brand
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
        } else {
            item.length = NSStatusItem.squareLength
            button.title = L("剪", "KL")
        }
    }

    @objc private func startScreenshotPresetMenuAction(_ sender: NSMenuItem) {
        guard let idString = sender.representedObject as? String,
              let id = UUID(uuidString: idString),
              let preset = appState.settings.screenshotQuickPresets.first(where: { $0.id == id }) else {
            return
        }
        startScreenshot(preset: preset)
    }

    @objc private func pasteQueueNextMenuAction() {
        PasteQueueController.shared.pasteNext()
    }

    @objc private func pasteQueueSkipMenuAction() {
        PasteQueueController.shared.skipCurrent()
    }

    @objc private func pasteQueueClearMenuAction() {
        PasteQueueController.shared.close()
    }

    @objc private func openExportFolderAction() {
        let folder = ClipboardRecordExport.resolvedDirectory(configuredPath: appState.settings.exportDirectoryPath)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    @objc private func disableAllPinClickThroughAction() {
        ScreenshotPinBoard.shared.disableAllClickThrough()
    }

    @objc private func reopenClosedPinAction() {
        ScreenshotPinBoard.shared.reopenMostRecentClosedPin()
    }

    private func applyLanguageSetting() {
        switch appState.settings.language {
        case .system:
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        case .zhHans:
            UserDefaults.standard.set(["zh-Hans"], forKey: "AppleLanguages")
        case .zhHant:
            UserDefaults.standard.set(["zh-Hant"], forKey: "AppleLanguages")
        case .en:
            UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
        }
        installStandardEditMenu()
        historyPanel?.setTitle(L("复制历史", "Clipboard History"))
        todoEdgeDock?.setTitle(L("待办", "Todos"))
        settingsPanel?.setTitle(L("设置", "Settings"))
        collagePanel?.setTitle(L("拼图", "Collage"))
        let statusDescription = MenuBarPresentation.default.accessibilityDescription
        statusItem?.button?.toolTip = nil
        statusItem?.button?.image?.accessibilityDescription = statusDescription
        statusItem?.button?.setAccessibilityLabel(statusDescription)
        if let statusItemMenu {
            populateStatusItemMenu(statusItemMenu)
        }
    }

    private func configureStatusItem() {
        DiagnosticLogger.info(.launch, "configureStatusItem begin")
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let presentation = MenuBarPresentation.default
        if let sourceImage = KeyLeapBrandAssets.menuBarTemplateImage,
           let image = sourceImage.copy() as? NSImage {
            // 品牌模板图标由系统着色，自动适应深色与浅色菜单栏。
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            image.accessibilityDescription = presentation.accessibilityDescription
            statusItemBrandImage = image
            item.button?.image = image
            item.button?.imageScaling = .scaleProportionallyDown
            item.button?.imagePosition = .imageOnly
            DiagnosticLogger.info(.launch, "statusItem brand template loaded")
        } else if let image = NSImage(
            systemSymbolName: presentation.symbolName,
            accessibilityDescription: presentation.accessibilityDescription
        ) {
            DiagnosticLogger.warn(.launch, "statusItem app icon missing, using \(presentation.symbolName)")
            image.isTemplate = true
            statusItemBrandImage = image
            item.button?.image = image
            item.button?.imagePosition = .imageOnly
        } else {
            DiagnosticLogger.warn(.launch, "statusItem image missing, using CT fallback")
            statusItemBrandImage = nil
            item.button?.title = L("剪", "KL")
        }
        // 不设置 NSStatusBarButton.toolTip：macOS 睡眠唤醒或菜单栏重排时，
        // 系统原生状态栏 tooltip 容易异常触发并黑底白字驻留在屏幕上；
        // 无障碍朗读由 image.accessibilityDescription 与 button.setAccessibilityLabel 提供。
        item.button?.toolTip = nil
        item.button?.setAccessibilityLabel(presentation.accessibilityDescription)
        DiagnosticLogger.info(.launch, "statusItem button exists: \(item.button != nil)")

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        populateStatusItemMenu(menu)
        statusItemMenu = menu
        item.button?.target = self
        item.button?.action = #selector(handleStatusItemClick(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
        updateStatusItemAppearance()

        // 菜单栏排布要等几轮事件循环；延迟记录图标实际位置，排查「快捷键可用但看不到图标」。
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.logStatusItemPlacement()
        }
    }

    private func logStatusItemPlacement() {
        guard let item = statusItem else { return }
        let name = item.autosaveName ?? "nil"
        let defaults = UserDefaults.standard
        let savedVisible = defaults.object(forKey: "NSStatusItem Visible \(name)").map { "\($0)" } ?? "nil"
        let savedPosition = defaults.object(forKey: "NSStatusItem Preferred Position \(name)").map { "\($0)" } ?? "nil"
        let window = item.button?.window
        let windowInfo = window.map {
            "frame=\(NSStringFromRect($0.frame)) occlusionVisible=\($0.occlusionState.contains(.visible)) screen=\($0.screen?.localizedName ?? "nil")"
        } ?? "window=nil"
        let screens = NSScreen.screens.map {
            "\($0.localizedName) frame=\(NSStringFromRect($0.frame)) safeTop=\($0.safeAreaInsets.top) topRight=\($0.auxiliaryTopRightArea.map(NSStringFromRect) ?? "nil")"
        }.joined(separator: "; ")
        DiagnosticLogger.info(
            .launch,
            "statusItem placement: isVisible=\(item.isVisible) autosave=\(name) savedVisible=\(savedVisible) savedPosition=\(savedPosition) image=\(item.button?.image != nil) \(windowInfo) screens=[\(screens)]"
        )
    }

    /// 自动更新会重启应用：用户正在用 KeyLeap（截图、录屏、面板或贴图在屏幕上）时先不装。
    private var isBusyForAutomaticUpdate: Bool {
        ScreenRecordConcurrencyPolicy.isBusyForAutomaticUpdate(
            screenshotActive: screenshotController.phase != .idle,
            recordingPhase: screenRecordController.phase
        )
            || historyPanel?.isVisible == true
            || todoEdgeDock?.isExpanded == true
            || settingsPanel?.isVisible == true
            || collagePanel?.isVisible == true
            || statusPanelController?.isShown == true
            || ScreenshotPinBoard.shared.hasPins
            || appState.isExportingCollection
    }

    @objc private func checkForUpdatesAction() {
        updateManager.checkForUpdates()
    }

    @objc private func showSettingsPanelAction() {
        showSettingsPanel()
    }

    private func showHistoryPanel() {
        guard !screenshotController.blocksGlobalPanelActions else {
            appState.permissionMessage = L("录制或导出中，请先结束当前任务。", "Recording or exporting in progress. Finish the current task first.")
            return
        }
        guard PanelShortcutTogglePolicy.action(isVisible: historyPanel?.isVisible == true) == .show else {
            historyPanel?.hide(reason: "hotkey")
            pasteTargetApplication = nil
            return
        }
        let targetApplication = frontmostExternalApplication()
        pasteTargetApplication = targetApplication
        appState.prepareHistoryPresentation()
        if todoEdgeDock?.isPinned != true {
            todoEdgeDock?.collapse(reason: "history")
        }
        // Keep the shortcut path independent of WindowServer window enumeration.
        // The drawer animation moves the already-rendered window on the pointer's screen.
        historyPanel?.show()
    }

    /// 全局规则共用查询入口，粘贴前保留原目标应用。
    private func performQuickAction(_ binding: QuickActionBinding) {
        guard !screenshotController.blocksGlobalPanelActions else {
            appState.permissionMessage = L("录制或导出中，请先结束当前任务。", "Recording or exporting in progress. Finish the current task first.")
            return
        }
        let targetApplication = binding.action == .paste ? frontmostExternalApplication() : nil
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let record = try await self.appState.quickActionRecord(binding)
                guard !self.screenshotController.blocksGlobalPanelActions,
                      !ShortcutRecordingState.shared.suppressesGlobalActions,
                      self.appState.settings.quickActions.contains(binding) else { return }
                guard let record else {
                    self.appState.permissionMessage = L(
                        "\(binding.source.title)历史中没有第 \(binding.position) 项记录。",
                        "No item #\(binding.position) found in \(binding.source.title) history."
                    )
                    NSSound.beep()
                    return
                }
                switch binding.action {
                case .paste:
                    if self.screenshotController.insertQuickPasteIntoTextDraft(record) {
                        return
                    }
                    self.historyPanel?.hide(reason: "quickAction")
                    self.paste(record, targetApplication: targetApplication, source: "quickAction")
                case .pin:
                    guard HistoryPinSupport.pin(record) else {
                        self.appState.permissionMessage = L(
                            "贴图失败：图片不可用，或贴图数量、内存预算已达上限。",
                            "Pin failed: image is unavailable, or the pin count or memory limit has been reached."
                        )
                        NSSound.beep()
                        return
                    }
                    self.historyPanel?.hide(reason: "quickAction")
                case .download:
                    let configuredPath = self.appState.settings.exportDirectoryPath
                    let exportFormat = self.appState.settings.imageExportFormat
                    do {
                        let destination = try await Task.detached(priority: .userInitiated) {
                            try ClipboardRecordExport.save(
                                record,
                                configuredPath: configuredPath,
                                imageFormat: exportFormat
                            )
                        }.value
                        let folderName = destination.deletingLastPathComponent().lastPathComponent
                        self.appState.permissionMessage = L(
                            "已保存到「\(folderName)」：\(destination.lastPathComponent)",
                            "Saved to \(folderName): \(destination.lastPathComponent)"
                        )
                    } catch {
                        self.appState.permissionMessage = L(
                            "下载失败：\(error.localizedDescription)",
                            "Download failed: \(error.localizedDescription)"
                        )
                        NSSound.beep()
                    }
                }
            } catch {
                self.appState.persistenceMessage = L(
                    "读取快速操作记录失败：\(error.localizedDescription)",
                    "Failed to load quick action record: \(error.localizedDescription)"
                )
                NSSound.beep()
            }
        }
    }

    private func handleTodoHotKey() {
        guard !screenshotController.blocksGlobalPanelActions else {
            appState.permissionMessage = L("录制或导出中，请先结束当前任务。", "Recording or exporting in progress. Finish the current task first.")
            return
        }
        let isHistoryVisible = historyPanel?.isVisible == true
        let action = TodoShortcutRoutingPolicy.action(
            openTodoInHistoryPanel: appState.settings.openTodoInHistoryPanel,
            historyTabs: appState.settings.historyTabs,
            historyPanelVisible: isHistoryVisible,
            currentHistoryTab: appState.currentResolvedHistoryTab
        )
        switch action {
        case .toggleStandaloneTodoPanel:
            showTodoPanel()
        case .showHistoryOnTodos:
            pasteTargetApplication = frontmostExternalApplication()
            if todoEdgeDock?.isPinned != true {
                todoEdgeDock?.collapse(reason: "historyTodos")
            }
            appState.prepareHistoryPresentation(selecting: .todos)
            historyPanel?.show()
        case .switchVisibleHistoryToTodos:
            appState.requestHistoryTab(.todos)
        case .hideHistoryPanel:
            historyPanel?.hide(reason: "todoHotkey")
            pasteTargetApplication = nil
        }
    }

    @discardableResult
    private func ensureTodoEdgeDock() -> TodoEdgeDockController {
        if let existing = todoEdgeDock { return existing }
        let dock = TodoEdgeDockController(appState: appState)
        dock.onVerticalRatioCommitted = { [weak self] ratio in
            self?.appState.updateSettings { $0.todoEdgeDockVerticalRatio = ratio }
        }
        dock.onExpandedChange = { [weak self] expanded in
            guard let self, !expanded else { return }
            self.reclaimIdleCachesIfAllPanelsHidden()
        }
        dock.setAutoHide(appState.settings.autoHidePanels)
        dock.setShowDuringScreenSharing(appState.settings.showDuringScreenSharing)
        dock.applyTheme()
        todoEdgeDock = dock
        return dock
    }

    @discardableResult
    private func ensureSettingsPanel() -> FloatingPanelController {
        settingsTeardownTask?.cancel()
        settingsTeardownTask = nil
        if let existing = settingsPanel { return existing }
        let panel = FloatingPanelController(
            title: L("设置", "Settings"),
            size: NSSize(width: 820, height: 620),
            backgroundStyle: .settings,
            usesSeamlessTitlebar: true
        )
        if let lastSettingsFrame {
            panel.restoreFrame(lastSettingsFrame)
        }
        panel.setContent(
            SettingsPanelView(
                appState: appState,
                updates: updateManager
            )
        )
        panel.onVisibilityChanged = { [weak self] visible in
            guard let self else { return }
            if visible {
                self.settingsTeardownTask?.cancel()
                self.settingsTeardownTask = nil
            } else {
                self.scheduleSettingsPanelTeardown()
            }
        }
        panel.applyTheme(force: true)
        settingsPanel = panel
        return panel
    }

    @discardableResult
    private func ensureCollagePanel() -> FloatingPanelController {
        collageTeardownTask?.cancel()
        collageTeardownTask = nil
        if let existing = collagePanel { return existing }
        let panel = FloatingPanelController(
            title: L("拼图", "Collage"),
            size: NSSize(width: 1100, height: 720),
            backgroundStyle: .settings
        )
        if let lastCollageFrame {
            panel.restoreFrame(lastCollageFrame)
        }
        panel.setContent(
            CollagePanelView(
                appState: appState,
                onClose: { [weak self] in self?.collagePanel?.hide() },
                onDraftContentChanged: { [weak self] hasContent in
                    self?.hasCollageDraftContent = hasContent
                }
            )
        )
        panel.onVisibilityChanged = { [weak self] visible in
            guard let self else { return }
            if visible {
                self.collageTeardownTask?.cancel()
                self.collageTeardownTask = nil
            } else {
                self.scheduleCollagePanelTeardown()
            }
        }
        panel.applyTheme(force: true)
        panel.setShowDuringScreenSharing(appState.settings.showDuringScreenSharing)
        collagePanel = panel
        return panel
    }

    /// 设置窗口属于低频界面：关闭后静置 4 秒即销毁窗口与 SwiftUI ViewGraph，释放主题预览与 CoreAnimation 缓冲。
    private func scheduleSettingsPanelTeardown() {
        settingsTeardownTask?.cancel()
        settingsTeardownTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, !Task.isCancelled,
                  let panel = self.settingsPanel,
                  !panel.isVisible,
                  NSApp.modalWindow == nil else { return }
            self.lastSettingsFrame = panel.currentFrame
            self.settingsPanel = nil
            panel.tearDown()
            CATransaction.flush()
            self.reclaimIdleCachesIfAllPanelsHidden()
        }
    }

    /// 拼图窗口画布缓冲较大（约 24 MB）：关闭后静置 4 秒即销毁释放，下次打开自动按需重建。
    private func scheduleCollagePanelTeardown() {
        collageTeardownTask?.cancel()
        collageTeardownTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, !Task.isCancelled,
                  !self.hasCollageDraftContent,
                  let panel = self.collagePanel,
                  !panel.isVisible,
                  NSApp.modalWindow == nil else { return }
            self.lastCollageFrame = panel.currentFrame
            self.hasCollageDraftContent = false
            self.collagePanel = nil
            panel.tearDown()
            CATransaction.flush()
            self.reclaimIdleCachesIfAllPanelsHidden()
        }
    }

    private func showTodoPanel() {
        guard !screenshotController.blocksGlobalPanelActions else {
            appState.permissionMessage = L("录制或导出中，请先结束当前任务。", "Recording or exporting in progress. Finish the current task first.")
            return
        }
        let dock = ensureTodoEdgeDock()
        guard PanelShortcutTogglePolicy.action(isVisible: dock.isExpanded) == .show else {
            dock.collapse(reason: "hotkeyToggle")
            return
        }
        let targetScreen = workingScreen(for: frontmostExternalApplication())
        historyPanel?.hide(reason: "todo")
        dock.expand(on: targetScreen, focusQuickAdd: true, activateApp: true)
    }

    /// 历史面板固定使用底部/顶部横向卡片抽屉。
    private var historyPanelPresentation: PanelPresentation {
        PanelPresentation.historyDefault.placed(at: appState.settings.historyPanelPlacement.edge)
    }

    /// 贴靠边缘变化时只重新定位窗口，面板内容保持不动。
    private func applyPanelPlacementSettings() {
        historyPanel?.setPresentation(historyPanelPresentation)
        todoEdgeDock?.applySettings(
            placement: appState.settings.todoPanelPlacement,
            edgeDockEnabled: appState.settings.todoEdgeDockEnabled,
            verticalRatio: appState.settings.todoEdgeDockVerticalRatio
        )
    }

    /// 历史面板内容装配：统一收敛为横向卡片抽屉。
    private func configureHistoryPanelContent() {
        historyPanel?.setPresentation(historyPanelPresentation)
        historyPanel?.setVibrancySuppressed(false)

        let onPaste: (ClipboardRecord, Bool) -> Void = { [weak self] record, plainTextOnly in
            let target = self?.resolvedPasteTarget
            self?.historyPanel?.hide(reason: "paste")
            self?.paste(record, plainTextOnly: plainTextOnly, targetApplication: target, source: "history-cards")
        }
        // 待办、二维码不在历史里，粘贴后不当作一次使用写回历史。
        let onPasteDerived: (ClipboardRecord, Bool) -> Void = { [weak self] record, plainTextOnly in
            let target = self?.resolvedPasteTarget
            self?.historyPanel?.hide(reason: "paste")
            self?.paste(record, plainTextOnly: plainTextOnly, targetApplication: target, source: "history-cards-derived", marksUsed: false)
        }
        let onViewTodos: () -> Void = { [weak self] in self?.showTodoPanel() }
        let onOpenCollage: () -> Void = { [weak self] in self?.showCollagePanel() }
        // 历史面板是浮在最上层的抽屉，先收起再打开设置窗口，避免挡住设置。
        let onOpenSettings: () -> Void = { [weak self] in
            self?.historyPanel?.hide(reason: "settings")
            self?.showSettingsPanel()
        }
        let onClose: () -> Void = { [weak self] in self?.historyPanel?.hide(reason: "close") }
        let onAutoHideSuspensionChange: (Bool) -> Void = { [weak self] suspended in
            self?.historyPanel?.setAutoHideSuspended(suspended)
        }

        historyPanel?.setContent(
            HistoryPanelView(
                appState: appState,
                onPaste: onPaste,
                onPasteDerived: onPasteDerived,
                onViewTodos: onViewTodos,
                onOpenCollage: onOpenCollage,
                onOpenSettings: onOpenSettings,
                onClose: onClose,
                onAutoHideSuspensionChange: onAutoHideSuspensionChange
            ),
            scrollsHorizontallyWithWheel: true
        )
    }

    private func showSettingsPanel() {
        ensureSettingsPanel().show()
    }

    /// 启动或切换形态后，等主线程空下来再把历史面板预先布局一遍，第一次打开就不卡。
    private func scheduleHistoryPanelPrewarm() {
        historyPrewarmTask?.cancel()
        historyPrewarmTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.historyPanel?.prewarm()
        }
    }

    private func showCollagePanel() {
        guard !screenshotController.blocksGlobalPanelActions else {
            appState.permissionMessage = L("录制或导出中，请先结束当前任务。", "Recording or exporting in progress. Finish the current task first.")
            return
        }
        guard PanelShortcutTogglePolicy.action(isVisible: collagePanel?.isVisible == true) == .show else {
            collagePanel?.hide()
            return
        }
        historyPanel?.hide(reason: "collage")
        ensureCollagePanel().show()
    }

    private func startScreenshot(
        postSelectionAction: ScreenshotCapturePostSelectionAction = .none,
        preset: ScreenshotQuickPreset? = nil
    ) {
        if screenshotController.blocksScreenshotStart {
            DiagnosticLogger.warn(
                .screenshot,
                "start blocked=recording action=\(postSelectionAction.rawValue) preset=\(preset?.displayTitle ?? "-") phase=\(screenshotController.phase)"
            )
            appState.permissionMessage = L("录制或导出中，请先结束当前任务。", "Recording or exporting in progress. Finish the current task first.")
            return
        }
        DiagnosticLogger.info(.screenshot, "start requested action=\(postSelectionAction.rawValue) preset=\(preset?.displayTitle ?? "-")")
        // Do not hide history / todo / settings / collage — capture includes open KeyLeap UI
        // so users can screenshot their own panels.
        screenshotController.start(postSelectionAction: postSelectionAction, preset: preset)
    }

    private func frontmostExternalApplication() -> NSRunningApplication? {
        externalApplicationTracker.currentExternalApplication()
    }

    private func workingScreen(for application: NSRunningApplication?) -> NSScreen? {
        guard let application else {
            return nil
        }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
              let primaryTop = NSScreen.screens.first?.frame.maxY else {
            return nil
        }

        for window in windows {
            guard let ownerPID = window[kCGWindowOwnerPID as String] as? Int,
                  ownerPID == Int(application.processIdentifier),
                  let layer = window[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let quartzFrame = CGRect(dictionaryRepresentation: boundsDictionary),
                  !quartzFrame.isEmpty else {
                continue
            }
            let appKitFrame = NSRect(
                x: quartzFrame.minX,
                y: primaryTop - quartzFrame.maxY,
                width: quartzFrame.width,
                height: quartzFrame.height
            )
            return NSScreen.screens
                .map { ($0, $0.frame.intersection(appKitFrame).area) }
                .filter { $0.1 > 0 }
                .max { $0.1 < $1.1 }?
                .0
        }
        return nil
    }

    private func applyAutoHideSetting() {
        historyPanel?.setAutoHide(appState.settings.autoHidePanels)
        todoEdgeDock?.setAutoHide(appState.settings.autoHidePanels)
    }

    private func applyThemeSetting() {
        historyPanel?.applyTheme()
        todoEdgeDock?.applyTheme()
        settingsPanel?.applyTheme()
        collagePanel?.applyTheme()
        statusPanelController?.updateAppearance(PanelTheme.nsAppearance)
    }

    private func applyScreenSharingVisibilitySetting() {
        let visible = appState.settings.showDuringScreenSharing
        historyPanel?.setShowDuringScreenSharing(visible)
        todoEdgeDock?.setShowDuringScreenSharing(visible)
        collagePanel?.setShowDuringScreenSharing(visible)
        statusPanelController?.setShowDuringScreenSharing(visible)
        PasteQueueController.shared.setShowDuringScreenSharing(visible)
    }

    /// 所有预览型浮窗面板均隐藏后，主动释放缩略图与 QuickLook 缓存，并冲刷 CoreAnimation 离屏图层与堆碎片。
    private func reclaimIdleCachesIfAllPanelsHidden() {
        let hasVisiblePreviewPanel = (historyPanel?.isVisible == true)
            || (collagePanel?.isVisible == true)
        guard !hasVisiblePreviewPanel else { return }
        ImagePreviewCache.clear()
        FileRecordSupport.clearThumbnails()
        Task { @MainActor [weak self] in
            // 等 SwiftUI 将挂起态的空视图提交到 NSHostingView 后，立刻做一次离屏布局以卸载旧子视图和图层。
            await Task.yield()
            guard let self else { return }
            self.historyPanel?.flushHiddenLayoutIfNeeded()
            CATransaction.flush()
            self.scheduleAllocatorPressureRelief()
        }
    }

    /// 面板与缓存释放后稍等片刻让自动释放池排空，再向 libmalloc 请求归还空闲碎片页给操作系统。
    private func scheduleAllocatorPressureRelief() {
        allocatorReliefTask?.cancel()
        allocatorReliefTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled else { return }
            let hasAnyVisiblePanel = (self.historyPanel?.isVisible == true)
                || (self.collagePanel?.isVisible == true)
                || (self.settingsPanel?.isVisible == true)
                || (self.todoEdgeDock?.isExpanded == true)
            guard !hasAnyVisiblePanel else { return }
            _ = malloc_zone_pressure_relief(nil, 0)
        }
    }

    /// 粘贴目标：面板打开后用户切到过的外部应用优先。
    ///
    /// 晾衣架面板可以点穿，用户常常先点进下层应用定位光标再双击卡片，
    /// 这时目标应是刚点进的应用，而不是打开面板那一刻的前台应用。
    /// 没有切换过时两者相同。
    private var resolvedPasteTarget: NSRunningApplication? {
        externalApplicationTracker.currentExternalApplication()
            ?? pasteTargetApplication
    }

    private func paste(
        _ record: ClipboardRecord,
        plainTextOnly: Bool = false,
        targetApplication: NSRunningApplication? = nil,
        source: String,
        marksUsed: Bool = true
    ) {
        let target = targetApplication ?? resolvedPasteTarget
        let copyOnly = appState.settings.pasteBehavior == .copyToClipboardOnly
        PasteController.paste(
            record: record,
            plainTextOnly: plainTextOnly,
            copyOnly: copyOnly,
            targetApplication: target,
            source: source
        ) { [weak self] result in
            guard let self else { return }
            if marksUsed {
                switch result {
                case .writeFailed, .cancelled:
                    break
                default:
                    self.appState.markRecordUsed(record)
                }
            }
            switch result {
            case .pasted:
                SoundFeedbackManager.shared.play(.clipboardPaste)
            case .copiedOnly:
                SoundFeedbackManager.shared.play(.clipboardCopy)
            case .copiedNeedsPermission(let prompted):
                self.appState.permissionMessage = prompted
                    ? L(
                        "自动粘贴需要开启辅助功能权限。当前记录已复制到剪贴板。若你此前已授权，请先将 \(AppIdentity.displayName) 从「辅助功能」列表中移除，再重新添加一次。",
                        "Auto-paste requires Accessibility permission. The item has been copied to the clipboard. If you already granted access, remove and re-add the app in Accessibility settings."
                    )
                    : L(
                        "当前记录已复制，但自动粘贴仍需要辅助功能权限。",
                        "Item copied, but auto-paste still requires Accessibility permission."
                    )
                if prompted {
                    self.showSettingsPanel()
                }
            case .writeFailed:
                self.appState.permissionMessage = L(
                    "无法粘贴：原始数据不可用，或文件已被移动或删除。",
                    "Cannot paste: original data is unavailable, or the file was moved or deleted."
                )
            case .copiedNoTarget:
                self.appState.permissionMessage = L(
                    "已复制，未找到仍在运行的目标应用，未自动粘贴。",
                    "Copied, but no running target app was found for auto-paste."
                )
            case .activationFailed:
                self.appState.permissionMessage = L(
                    "已复制，但目标应用未能在超时内激活，未发送粘贴快捷键。",
                    "Copied, but the target app did not activate in time to receive the paste shortcut."
                )
            case .cancelled:
                break
            }
        }
        pasteTargetApplication = nil
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItemMenu else { return }
        populateStatusItemMenu(menu)
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === statusItemMenu else { return }
        statusItem?.menu = nil
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isContextMenu = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) == true)
        if isContextMenu {
            closeStatusPopover()
            if let item = statusItem, let menu = statusItemMenu {
                populateStatusItemMenu(menu)
                item.menu = menu
                item.button?.performClick(nil)
            }
            return
        }
        toggleStatusPopover()
    }

    private func toggleStatusPopover() {
        if statusPanelController?.isShown == true {
            closeStatusPopover()
            return
        }
        guard let button = statusItem?.button else { return }
        let controller = ensureStatusPanelController()
        controller.show(
            relativeTo: button,
            appearance: PanelTheme.nsAppearance,
            content: makeStatusControlCenterView()
        )
    }

    private func closeStatusPopover() {
        statusPanelController?.close()
    }

    private func ensureStatusPanelController() -> StatusControlCenterPanelController {
        if let existing = statusPanelController {
            return existing
        }
        let controller = StatusControlCenterPanelController()
        controller.setShowDuringScreenSharing(appState.settings.showDuringScreenSharing)
        controller.onWillShow = { [weak self] in
            self?.systemMonitor.setPopoverVisible(true)
        }
        controller.onDidClose = { [weak self] in
            self?.systemMonitor.setPopoverVisible(false)
        }
        statusPanelController = controller
        return controller
    }

    private func makeStatusControlCenterView() -> StatusControlCenterView {
        StatusControlCenterView(
            appState: appState,
            updates: updateManager,
            monitor: systemMonitor,
            onHistory: { [weak self] in
                self?.closeStatusPopover()
                self?.showHistoryPanel()
            },
            onScreenshot: { [weak self] in
                self?.closeStatusPopover()
                self?.startScreenshot()
            },
            onOCRScreenshot: { [weak self] in
                self?.closeStatusPopover()
                self?.startScreenshot(postSelectionAction: .ocr)
            },
            onTranslateScreenshot: { [weak self] in
                self?.closeStatusPopover()
                self?.startScreenshot(postSelectionAction: .translate)
            },
            onRecord: { [weak self] in
                self?.closeStatusPopover()
                self?.startScreenshot(postSelectionAction: .record)
            },
            onScreenshotPreset: { [weak self] preset in
                self?.closeStatusPopover()
                self?.startScreenshot(preset: preset)
            },
            onTodo: { [weak self] in
                self?.closeStatusPopover()
                self?.handleTodoHotKey()
            },
            onCollage: { [weak self] in
                self?.closeStatusPopover()
                self?.showCollagePanel()
            },
            onPauseDuration: { [weak self] duration in
                self?.pauseMonitoring(duration: duration)
            },
            onResumeMonitoring: { [weak self] in
                self?.resumeMonitoringAction()
            },
            onDisablePinClickThrough: { [weak self] in
                self?.closeStatusPopover()
                ScreenshotPinBoard.shared.disableAllClickThrough()
            },
            onReopenClosedPin: { [weak self] in
                self?.closeStatusPopover()
                ScreenshotPinBoard.shared.reopenMostRecentClosedPin()
            },
            onPasteQueueNext: { [weak self] in
                self?.closeStatusPopover()
                PasteQueueController.shared.pasteNext()
            },
            onPasteQueueSkip: {
                PasteQueueController.shared.skipCurrent()
            },
            onPasteQueueClear: {
                PasteQueueController.shared.close()
            },
            onSettings: { [weak self] in
                self?.closeStatusPopover()
                self?.showSettingsPanel()
            },
            onCheckUpdates: { [weak self] in
                self?.closeStatusPopover()
                self?.updateManager.checkForUpdates()
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
    }
}

private extension NSRect {
    var area: CGFloat {
        width * height
    }
}

#if KEYLEAP_DEBUG_TOOLS
// MARK: - Control Plane Debug Entry Points

extension AppDelegate {
    struct DebugWindowSnapshot: Sendable {
        let key: String
        let windowNumber: Int
        let isVisible: Bool
        let level: Int
        let frame: NSRect
    }

    func debugShowHistoryPanel(on screen: NSScreen?, autoHide: Bool, width: CGFloat? = nil) {
        appState.prepareHistoryPresentation()
        historyPanel?.setAutoHideSuspended(!autoHide)
        historyPanel?.show(on: screen, animated: false)
        if let width, let panel = historyPanel {
            let visible = (screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? panel.windowFrame
            let clampedWidth = min(visible.width, max(480, width))
            let height = panel.windowFrame.height
            let centeredX = visible.minX + (visible.width - clampedWidth) * 0.5
            panel.setWindowSize(NSSize(width: clampedWidth, height: height))
            panel.setFrameOrigin(NSPoint(x: centeredX.rounded(), y: panel.windowFrame.minY))
        }
    }

    func debugShowTodoPanel(on screen: NSScreen?, autoHide: Bool, collapsed: Bool = false) {
        let dock = ensureTodoEdgeDock()
        dock.setAutoHideSuspended(!autoHide)
        if collapsed {
            dock.collapse(on: screen, animated: false, reason: "controlPlaneCollapsed", forceShowCollapsed: true)
        } else {
            dock.expand(on: screen, focusQuickAdd: false, activateApp: true, animated: false)
        }
    }

    func debugShowSettingsPanel(on screen: NSScreen?, width: CGFloat? = nil, height: CGFloat? = nil) {
        let panel = ensureSettingsPanel()
        if let width, let height {
            panel.setWindowSize(NSSize(width: width, height: height))
        }
        panel.show(on: screen, animated: false)
    }

    func debugShowCollagePanel(on screen: NSScreen?, width: CGFloat? = nil, height: CGFloat? = nil) {
        let panel = ensureCollagePanel()
        if let width, let height {
            panel.setWindowSize(NSSize(width: width, height: height))
        }
        panel.show(on: screen, animated: false)
    }

    func debugShowStatusControlCenter(on screen: NSScreen?) {
        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let targetScreen else { return }
        ensureStatusPanelController().debugShow(
            centeredIn: targetScreen,
            appearance: PanelTheme.nsAppearance,
            content: makeStatusControlCenterView()
        )
    }

    func debugMovePanel(named name: String, origin: NSPoint) {
        switch name.lowercased() {
        case "history": historyPanel?.setFrameOrigin(origin)
        case "todo": ensureTodoEdgeDock().setFrameOrigin(origin)
        case "settings": ensureSettingsPanel().setFrameOrigin(origin)
        case "collage": ensureCollagePanel().setFrameOrigin(origin)
        default: break
        }
    }

    /// 收起面板时一并恢复自动隐藏，避免调试时的暂停状态残留到之后的手动操作。
    func debugHidePanel(named name: String) {
        let target = name.lowercased()
        let hidesAll = !["history", "todo", "settings", "collage", "status", "controlcenter"].contains(target)
        if hidesAll || target == "history" {
            historyPanel?.setAutoHideSuspended(false)
            historyPanel?.hide(animated: false, reason: "controlPlane")
        }
        if hidesAll || target == "todo" {
            todoEdgeDock?.setAutoHideSuspended(false)
            todoEdgeDock?.collapse(animated: false, reason: "controlPlane")
        }
        if hidesAll || target == "settings" {
            settingsPanel?.hide(animated: false, reason: "controlPlane")
        }
        if hidesAll || target == "collage" {
            collagePanel?.hide(animated: false, reason: "controlPlane")
        }
        if hidesAll || target == "status" || target == "controlcenter" {
            closeStatusPopover()
        }
    }

    func debugStartScreenshotDemo(on screen: NSScreen?, mode: String) async -> Bool {
        guard let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first else {
            return false
        }
        return await screenshotController.startDemoSession(on: targetScreen, mode: mode)
    }

    func debugDismissScreenshotDemo() {
        screenshotController.cancel()
    }

    /// 用户正在进行真实截图/录屏（不是控制通道打开的演示会话）。此时遮罩窗口里是整屏画面，不允许自截图。
    var debugIsRealCaptureSessionActive: Bool {
        (screenshotController.phase != .idle && !screenshotController.isDemoSessionActive)
            || screenRecordController.isActive
    }

    func debugWindowSnapshots(backdropWindowNumber: Int?, backdropFrame: NSRect?) -> [DebugWindowSnapshot] {
        var result: [DebugWindowSnapshot] = []
        if let bid = backdropWindowNumber, let frame = backdropFrame {
            result.append(DebugWindowSnapshot(key: "backdrop", windowNumber: bid, isVisible: true, level: NSWindow.Level.normal.rawValue, frame: frame))
        }
        let panels: [(String, FloatingPanelController?)] = [
            ("history", historyPanel),
            ("settings", settingsPanel),
            ("collage", collagePanel)
        ]
        for (key, panel) in panels {
            guard let panel else { continue }
            result.append(DebugWindowSnapshot(key: key, windowNumber: panel.windowNumber, isVisible: panel.isVisible, level: panel.windowLevel, frame: panel.windowFrame))
        }
        if let dock = todoEdgeDock, dock.isPanelVisible {
            result.append(DebugWindowSnapshot(key: "todo", windowNumber: dock.windowNumber, isVisible: dock.isPanelVisible, level: dock.windowLevel, frame: dock.windowFrame))
        }
        if let statusSnap = statusPanelController?.debugWindowSnapshot {
            result.append(DebugWindowSnapshot(key: "status", windowNumber: statusSnap.windowNumber, isVisible: statusSnap.isVisible, level: statusSnap.level, frame: statusSnap.frame))
        }
        for (idx, pin) in ScreenshotPinBoard.shared.windowFrames.enumerated() {
            result.append(DebugWindowSnapshot(key: "pin-\(idx)", windowNumber: pin.windowNumber, isVisible: true, level: pin.level, frame: pin.frame))
        }
        for snap in screenshotController.debugWindowSnapshots() + screenRecordController.debugWindowSnapshots() {
            result.append(DebugWindowSnapshot(key: snap.key, windowNumber: snap.windowNumber, isVisible: true, level: snap.level, frame: snap.frame))
        }
        return result
    }
}
#endif
