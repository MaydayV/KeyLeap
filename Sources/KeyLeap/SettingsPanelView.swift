import AppKit
import ApplicationServices
import KeyLeapCore
import CoreGraphics
import SwiftUI

struct SettingsPanelView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var updates: UpdateManager
    @ObservedObject var theme = PanelThemeController.shared
    @ObservedObject var soundManager = SoundFeedbackManager.shared
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.isPanelVisible) var isPanelVisible

    @State var historyHotKey: HotKey = .historyDefault
    /// 快速操作草稿，选择项与快捷键整体保存。
    @State var quickActions = QuickActionBinding.defaults
    /// 快速截图预设草稿，增删与快捷键整体保存。
    @State var screenshotQuickPresets: [ScreenshotQuickPreset] = []
    /// 历史面板内的收藏快捷键草稿。
    @State var favoriteHotKey: HotKey = .favoriteDefault
    @State var todoHotKey: HotKey = .todoDefault
    @State var collageHotKey: HotKey = .collageDefault
    @State var screenshotHotKey: HotKey = .screenshotDefault
    @State var ocrScreenshotHotKey: HotKey = .ocrScreenshotDefault
    @State var translateScreenshotHotKey: HotKey = .translateScreenshotDefault
    @State var recordScreenshotHotKey: HotKey = .recordScreenshotDefault
    @State var pinHotKey: HotKey = .pinDefault
    @State var copyHotKey: HotKey = .copyDefault
    @State var screenshotSaveHotKey: HotKey = .screenshotSaveDefault
    @State var screenshotLongCaptureHotKey: HotKey = .screenshotLongCaptureDefault
    @State var screenshotOCRHotKey: HotKey = .screenshotOCRDefault
    @State var screenshotTranslateHotKey: HotKey = .screenshotTranslateDefault
    @State var screenshotRecordHotKey: HotKey = .screenshotRecordDefault
    @State var screenshotColorPickerHotKey: HotKey = .screenshotColorPickerDefault
    @State var previousScreenshotRegionHotKey: HotKey = .previousScreenshotRegionDefault
    @State var nextScreenshotRegionHotKey: HotKey = .nextScreenshotRegionDefault
    @State var pinClickThroughToggleHotKey: HotKey = .pinClickThroughToggleDefault
    @State var pasteQueueNextHotKey: HotKey = .unset

    @State var selectedSection: SettingsSection = .general
    @State var selectedShortcutTab: ShortcutSettingsTab = .global
    @State var accessibilityGranted = AXIsProcessTrusted()
    @State var screenCaptureGranted = CGPreflightScreenCaptureAccess()

    @State var historyDraft = ClipboardHistoryLimits.default
    @State var historyDraftError: String?
    @State var historyRiskMessage: String?
    @State var pendingHistoryLimits: ClipboardHistoryLimits?
    @State var pendingHistoryPreview: HistoryCleanupPreview?
    @State var historyApplyTask: Task<Void, Never>?
    @State var historyCountText = ""
    @State var historyTextItemText = ""
    @State var historyTotalText = ""
    @State var historyImageText = ""
    @State var historyPixelsText = ""
    @State var historyDiskText = ""
    @State var historyRetentionText = ""
    @State var isCustomRetentionSelected = false
    @State var clearHistoryMessage: String?
    @State var clearHistorySucceeded = false
    @State var isClearingHistory = false

    @State var diagnosticsMessage: String?
    @State var diagnosticsSucceeded = false
    @State var aiTestStatusMessage: String?
    @State var aiTestSucceeded = false
    @State var isTestingAIConnection = false
    @State var isApplyingHotKeyAssignment = false
    @State var microphoneDenied = false
    @State var soundVolumeDraft: Double = SoundFeedbackSettings.defaultVolume
    @State var isEditingSoundVolume = false
    @State var isSoundEventsExpanded = false
    @State var selectedIgnoredBundleID: String?

    @State var isHistoryTabsExpanded = true
    @State var isAdvancedHistoryQuotasExpanded = false
    @State var isToolbarCustomizationSheetPresented = false
    @State var highlightedTargetID: String?
    @State var pendingScrollTargetID: String?
    @State var highlightResetTask: Task<Void, Never>?
    @State private var didReloadSoundCatalogForSession = false

    @State private var searchQuery = ""
    @FocusState private var isSearchFocused: Bool

    private var trimmedSearchQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool {
        !trimmedSearchQuery.isEmpty
    }

    private var searchMatches: [SettingsSearchEntry] {
        SettingsSearchCatalog.search(trimmedSearchQuery)
    }

    var body: some View {
        let _ = theme.revision
        HStack(spacing: 0) {
            sidebar
                .frame(width: 220)
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.65))
                .frame(width: 0.5)
            detail
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 760, minHeight: 520)
        .background(
            Button("") {
                isSearchFocused = true
            }
            .keyboardShortcut("f", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
        )
        .foregroundStyle(PanelDesign.textPrimary)
        .appColorScheme()
        .onAppear {
            syncWindowOpenState()
        }
        .onDisappear {
            handleWindowClosed()
        }
        .onChange(of: isPanelVisible) { _, visible in
            if visible {
                syncWindowOpenState()
            } else {
                handleWindowClosed()
            }
        }
        .onChange(of: selectedSection) { oldSection, newSection in
            if oldSection != newSection {
                markBadgesSeen(for: oldSection)
            }
            if oldSection == .general && newSection != .general {
                SoundFeedbackManager.shared.stopAudition()
                commitSoundVolumeIfNeeded()
            }
            if newSection == .general {
                if !didReloadSoundCatalogForSession {
                    didReloadSoundCatalogForSession = true
                    soundManager.reloadCatalog()
                }
                if !isEditingSoundVolume {
                    soundVolumeDraft = appState.settings.soundFeedback.volume
                }
            }
            if newSection == .system || newSection == .recording {
                refreshAccessibilityStatus()
                refreshScreenCaptureStatus()
            }
            if newSection == .system {
                DiagnosticLogger.info(
                    .permission,
                    "status ax=\(accessibilityGranted) screen=\(screenCaptureGranted)"
                )
            }
        }
        .onChange(of: appState.settings.soundFeedback.volume) { _, newValue in
            if !isEditingSoundVolume {
                soundVolumeDraft = newValue
            }
        }
        .onChange(of: soundVolumeDraft) { _, newValue in
            if !isEditingSoundVolume, abs(appState.settings.soundFeedback.volume - newValue) > 0.0001 {
                appState.updateSettings {
                    $0.soundFeedback.volume = newValue
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appState.refreshLaunchAtLoginStatus()
            refreshAccessibilityStatus()
            refreshScreenCaptureStatus()
        }
        #if KEYLEAP_DEBUG_TOOLS
        .onReceive(appState.debugUIControl.$settingsSection) { command in
            guard let command else { return }
            appState.debugUIControl.consumeSettingsSection(command)
            searchQuery = ""
            switch command.key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "general", "appearance", "theme", "通用", "外观", "主题", "外觀", "主題": selectedSection = .general
            case "shortcuts", "hotkeys", "快捷键", "快速鍵": selectedSection = .shortcuts
            case "clipboard", "history", "剪贴板", "历史", "歷史": selectedSection = .clipboard
            case "quickactions", "quick_actions", "presets", "快速操作": selectedSection = .quickActions
            case "screenshot", "截图", "截圖", "截图与贴图": selectedSection = .screenshot
            case "ai", "ocr", "translate", "translation", "识别", "翻译", "识别与翻译", "ai 与翻译", "識別", "翻譯": selectedSection = .aiRecognition
            case "recording", "录屏", "錄屏", "錄影": selectedSection = .recording
            case "todo", "todos", "collage", "待办", "拼图", "待办与拼图": selectedSection = .todoAndCollage
            case "monitor", "stats", "system_monitor", "系统监控", "监控": selectedSection = .systemMonitor
            case "storage", "heatmap", "存储", "储存", "儲存", "存储与统计", "统计", "历史与隐私", "历史与存储", "歷史與儲存": selectedSection = .storage
            case "system", "permissions", "diagnostics", "系统", "权限", "权限与诊断", "诊断", "權限", "診斷": selectedSection = .system
            default: break
            }
        }
        .debugAutomationIdentifier(AccessibilityIdentifiers.settingsPanel)
        #endif
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            sidebarSearchField
                .padding(.horizontal, 12)
                .padding(.top, 38)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(SettingsSidebarGroup.allCases) { group in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.bottom, 3)

                            ForEach(group.sections) { section in
                                let isSelected = !isSearching && selectedSection == section
                                let isEmphasized = isSelected && controlActiveState != .inactive
                                SettingsSidebarRowButton(
                                    isSelected: isSelected,
                                    isEmphasized: isEmphasized
                                ) {
                                    searchQuery = ""
                                    isSearchFocused = false
                                    selectedSection = section
                                } content: {
                                    sidebarRowContent(section, isSelected: isSelected, isEmphasized: isEmphasized)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 2)
                .padding(.bottom, 10)
            }

            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color(nsColor: .separatorColor).opacity(0.45))
                    .frame(height: 0.5)
                sidebarFooter
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
        }
        .background(
            Group {
                if reduceTransparency {
                    Color(nsColor: .controlBackgroundColor)
                } else if #available(macOS 26.0, *), PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency) {
                    Color.clear
                } else {
                    NativeVisualEffectBackground(
                        material: .sidebar,
                        blendingMode: .behindWindow,
                        appearance: PanelTheme.nsAppearance
                    )
                }
            }
            .ignoresSafeArea(.container, edges: .top)
        )
    }

    private var sidebarSearchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isSearchFocused ? Color.accentColor : PanelDesign.textMuted)

            TextField(L("搜索", "Search"), text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(PanelDesign.textPrimary)
                .focused($isSearchFocused)
                .onSubmit {
                    if let first = searchMatches.first {
                        jumpToSearchResult(first)
                    }
                }
                .onExitCommand {
                    if !searchQuery.isEmpty {
                        searchQuery = ""
                    } else {
                        isSearchFocused = false
                    }
                }

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(PanelDesign.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("清除搜索", "Clear Search"))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(PanelDesign.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isSearchFocused ? Color.accentColor.opacity(0.70) : Color(nsColor: .separatorColor).opacity(0.45),
                    lineWidth: isSearchFocused ? 1 : 0.5
                )
        )
    }

    private func sidebarRowContent(_ section: SettingsSection, isSelected: Bool, isEmphasized: Bool) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            section.iconBadgeColor.opacity(0.90),
                            section.iconBadgeColor
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 22, height: 22)
                .overlay(
                    Image(systemName: AppSymbols.resolvedSystemName(for: section.systemImage))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                )

            Text(section.title)
                .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                .foregroundStyle(isEmphasized ? Color.white : PanelDesign.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            sidebarIndicatorDot(for: section, isSelected: isEmphasized)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func sidebarIndicatorDot(for section: SettingsSection, isSelected: Bool) -> some View {
        if section == .system && (!accessibilityGranted || !screenCaptureGranted) {
            Circle()
                .fill(isSelected ? Color.white.opacity(0.9) : Color(nsColor: .systemOrange))
                .frame(width: 6, height: 6)
                .accessibilityLabel(L("存在未开启的权限", "Missing required permissions"))
        } else if section.guidanceSections.contains(where: {
            appState.settings.settingsGuidance.hasUnseenFeatures(in: $0)
        }) {
            Circle()
                .fill(isSelected ? Color.white.opacity(0.9) : Color.accentColor)
                .frame(width: 6, height: 6)
                .accessibilityLabel(L("包含新功能", "Contains new features"))
        }
    }

    private var sidebarFooter: some View {
        HStack(spacing: 6) {
            SettingsCopyableVersionPill(
                versionText: Self.packagedVersionLabel,
                isBeta: Self.isCurrentVersionBeta
            )

            Spacer(minLength: 4)

            SidebarHelpMenuButton(
                onUserGuide: { NSWorkspace.shared.open(AppLinks.userGuideURL) },
                onChangelog: { NSWorkspace.shared.open(AppLinks.changelogURL) },
                feedbackRecipient: FeedbackMailPolicy.recipient,
                onSendFeedback: { sendFeedback() },
                onCopyEmail: { email in
                    _ = ClipboardCoordinator.shared.writeString(email, policy: .ignore)
                }
            )
            .help(L("指南、更新日志与反馈", "Guide, Changelog & Feedback"))
            .accessibilityLabel(L("帮助与反馈菜单", "Help and Feedback"))
        }
    }

    /// 当前运行的 Marketing Version 是否属于 Beta 预发布版。
    static var isCurrentVersionBeta: Bool {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return UpdateChannelPolicy.isBetaVersion(short)
    }

    /// 从当前 App Bundle 的 Info.plist 读取 Marketing Version 和 Build Number。
    static var packagedVersionLabel: String {
        let bundle = Bundle.main
        let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (short?.trimmingCharacters(in: .whitespacesAndNewlines),
                build?.trimmingCharacters(in: .whitespacesAndNewlines)) {
        case let (version?, build?) where !version.isEmpty && !build.isEmpty:
            return "v\(version) (\(build))"
        case let (version?, _) where !version.isEmpty:
            return "v\(version)"
        case let (_, build?) where !build.isEmpty:
            return "build \(build)"
        default:
            return L("开发构建", "Dev Build")
        }
    }

    // MARK: - Detail

    private var detail: some View {
        VStack(spacing: 0) {
            detailHeaderBar

            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if isSearching {
                            SettingsSearchResultsView(
                                query: trimmedSearchQuery,
                                results: searchMatches,
                                onSelect: { jumpToSearchResult($0) },
                                onClear: { searchQuery = "" }
                            )
                        } else {
                            if let persistenceMessage = appState.persistenceMessage {
                                Label(persistenceMessage, appSymbol: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(PanelDesign.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(PanelDesign.warning.opacity(0.12))
                                    .clipShape(PanelChromeShape(role: .control, corner: 8))
                            }

                            Group {
                                switch selectedSection {
                                case .general:
                                    generalSettings
                                case .shortcuts:
                                    shortcutSettings
                                case .clipboard:
                                    clipboardSettings
                                case .quickActions:
                                    quickActionsSettings
                                case .screenshot:
                                    screenshotSettings
                                case .aiRecognition:
                                    aiRecognitionSettings
                                case .recording:
                                    recordingSettings
                                case .todoAndCollage:
                                    todoAndCollageSettings
                                case .systemMonitor:
                                    systemMonitorSettings
                                case .storage:
                                    historyStorageSettings
                                case .system:
                                    systemSettings
                                }
                            }
                            .id(selectedSection)
                            .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: 580, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .onChange(of: pendingScrollTargetID) { _, targetID in
                    guard let targetID else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(90))
                        withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                            scrollProxy.scrollTo(targetID, anchor: .center)
                        }
                        if pendingScrollTargetID == targetID {
                            pendingScrollTargetID = nil
                        }
                    }
                }
            }
        }
        .background(
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea(.container, edges: .top)
        )
    }

    private var detailHeaderBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if !isSearching {
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    selectedSection.iconBadgeColor.opacity(0.90),
                                    selectedSection.iconBadgeColor
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 22, height: 22)
                        .overlay(
                            Image(systemName: AppSymbols.resolvedSystemName(for: selectedSection.systemImage))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                }

                Text(
                    isSearching
                        ? L("搜索结果 · \(searchMatches.count) 项", "Search Results · \(searchMatches.count)")
                        : selectedSection.title
                )
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 24)
            .frame(height: 52)
            .background(Color(nsColor: .windowBackgroundColor))

            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.55))
                .frame(height: 0.5)
        }
    }

    // MARK: - Lifecycle & Guidance Helpers

    private func jumpToSearchResult(_ entry: SettingsSearchEntry) {
        searchQuery = ""
        isSearchFocused = false
        if entry.expandSoundEvents {
            if !appState.settings.soundFeedback.isEnabled {
                // 不自动替用户打开开关，但若已开启则直接展开各事件音色
            }
            isSoundEventsExpanded = true
        }
        if entry.expandHistoryTabs {
            isHistoryTabsExpanded = true
        }
        if entry.section == .shortcuts {
            selectedShortcutTab = (entry.id == "key.in_panel") ? .panelAndScreenshot : .global
        }
        navigateTo(
            section: entry.section,
            highlightID: entry.targetID
        )
    }

    private func syncWindowOpenState() {
        syncShortcutDraftsFromSettings()
        historyDraft = appState.settings.historyLimits
        loadHistoryDraftFields()
        if selectedSection == .general {
            didReloadSoundCatalogForSession = true
            soundManager.reloadCatalog()
        }
        soundVolumeDraft = appState.settings.soundFeedback.volume
        appState.refreshLaunchAtLoginStatus()
        refreshAccessibilityStatus()
        refreshScreenCaptureStatus()
    }

    private func handleWindowClosed() {
        SoundFeedbackManager.shared.stopAudition()
        commitSoundVolumeIfNeeded()
        if historyApplyTask != nil {
            historyApplyTask?.cancel()
            historyApplyTask = nil
            flushNonDestructiveHistoryDraftOnClose()
        }
        pendingHistoryLimits = nil
        pendingHistoryPreview = nil
        markBadgesSeen(for: selectedSection)
        isSoundEventsExpanded = false
        isAdvancedHistoryQuotasExpanded = false
        searchQuery = ""
        isSearchFocused = false
        highlightedTargetID = nil
        pendingScrollTargetID = nil
        highlightResetTask?.cancel()
        highlightResetTask = nil
        didReloadSoundCatalogForSession = false
    }

    func markBadgesSeen(for section: SettingsSection) {
        let guidanceSections = section.guidanceSections
        let needsImageExportSeen = section == .screenshot
            && appState.settings.settingsGuidance.isFeatureUnseen(FeatureBadgeCatalog.imageExportFormat)
        let hasUnseen = guidanceSections.contains {
            appState.settings.settingsGuidance.hasUnseenFeatures(in: $0, isAdvanced: nil)
        }
        guard needsImageExportSeen || hasUnseen else {
            return
        }
        appState.updateSettings {
            for guidanceSection in guidanceSections {
                _ = $0.settingsGuidance.markSectionSeen(
                    guidanceSection,
                    includeBasic: true,
                    includeAdvanced: true
                )
            }
            if section == .screenshot {
                $0.settingsGuidance.markFeatureSeen(FeatureBadgeCatalog.imageExportFormat)
            }
        }
    }

    func navigateTo(
        section: SettingsSection,
        highlightID: String? = nil
    ) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.11)) {
            selectedSection = section
        }
        if highlightID == "history_disk_budget" {
            isAdvancedHistoryQuotasExpanded = true
        }
        guard let highlightID else { return }
        highlightedTargetID = highlightID
        pendingScrollTargetID = highlightID
        highlightResetTask?.cancel()
        highlightResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled, highlightedTargetID == highlightID else { return }
            withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                highlightedTargetID = nil
            }
        }
    }

    func chooseDirectory(
        message: String,
        initialDirectory: URL?,
        onSelected: @escaping (String) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = L("选择", "Choose")
        panel.message = message
        panel.directoryURL = initialDirectory
        guard panel.runModal() == .OK, let url = panel.url else { return }
        onSelected(url.path)
    }

    func isFeatureNew(_ featureID: String) -> Bool {
        appState.settings.settingsGuidance.isFeatureUnseen(featureID)
    }
}

enum SettingsSidebarGroup: CaseIterable, Identifiable {
    case preferences
    case features
    case system

    var id: Self { self }

    var title: String {
        switch self {
        case .preferences: L("偏好", "Preferences")
        case .features: L("核心功能", "Features")
        case .system: L("系统", "System")
        }
    }

    var sections: [SettingsSection] {
        switch self {
        case .preferences: [.general, .shortcuts]
        case .features: [.clipboard, .quickActions, .screenshot, .aiRecognition, .recording, .todoAndCollage]
        case .system: [.systemMonitor, .storage, .system]
        }
    }
}

enum SettingsSection: CaseIterable, Identifiable, Hashable {
    case general
    case shortcuts
    case clipboard
    case quickActions
    case screenshot
    case aiRecognition
    case recording
    case todoAndCollage
    case systemMonitor
    case storage
    case system

    var id: Self { self }

    var guidanceSections: [SettingsGuidanceSection] {
        switch self {
        case .general: [.general, .appearance]
        case .shortcuts: [.shortcuts]
        case .clipboard: [.history]
        case .quickActions: []
        case .screenshot: [.screenshot]
        case .aiRecognition: []
        case .recording: [.recording]
        case .todoAndCollage: []
        case .systemMonitor: []
        case .storage: []
        case .system: [.permissions, .diagnostics]
        }
    }

    var title: String {
        switch self {
        case .general: L("通用", "General")
        case .shortcuts: L("快捷键", "Shortcuts")
        case .clipboard: L("剪贴板", "Clipboard")
        case .quickActions: L("快速操作", "Quick Actions")
        case .screenshot: L("截图与贴图", "Screenshot & Pins")
        case .aiRecognition: L("AI 与翻译", "AI & Translation")
        case .recording: L("录屏", "Recording")
        case .todoAndCollage: L("待办与拼图", "Todos & Collage")
        case .systemMonitor: L("系统监控", "System Monitor")
        case .storage: L("存储与统计", "Storage & Stats")
        case .system: L("权限与诊断", "Permissions & Diagnostics")
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape.fill"
        case .shortcuts: "command"
        case .clipboard: "doc.on.clipboard.fill"
        case .quickActions: "bolt.fill"
        case .screenshot: "viewfinder"
        case .aiRecognition: "sparkles"
        case .recording: "record.circle"
        case .todoAndCollage: "checklist"
        case .systemMonitor: "gauge.with.dots.needle.67percent"
        case .storage: "internaldrive.fill"
        case .system: "hand.raised.fill"
        }
    }

    var iconBadgeColor: Color {
        switch self {
        case .general: Color(nsColor: .systemGray)
        case .shortcuts: Color(nsColor: .systemIndigo)
        case .clipboard: Color(nsColor: .systemBlue)
        case .quickActions: Color(nsColor: .systemOrange)
        case .screenshot: Color(nsColor: .systemOrange)
        case .aiRecognition: Color(nsColor: .systemPurple)
        case .recording: Color(nsColor: .systemRed)
        case .todoAndCollage: Color(nsColor: .systemGreen)
        case .systemMonitor: Color(nsColor: .systemMint)
        case .storage: Color(nsColor: .systemCyan)
        case .system: Color(nsColor: .systemTeal)
        }
    }
}

/// 侧栏底部极简版本号胶囊：单击复制版本号（不污染剪贴板历史）。
private struct SettingsSidebarRowButton<Content: View>: View {
    let isSelected: Bool
    let isEmphasized: Bool
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var isHovered = false

    private var rowFill: Color {
        if isEmphasized {
            return Color.accentColor
        }
        if isSelected {
            return Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
        }
        if isHovered {
            return Color.primary.opacity(0.055)
        }
        return Color.clear
    }

    var body: some View {
        Button(action: action) {
            content()
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(rowFill)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SettingsCopyableVersionPill: View {
    let versionText: String
    let isBeta: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    @State private var didCopy = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button(action: copy) {
            HStack(spacing: 5) {
                Text(didCopy ? L("已复制版本号", "Copied Version") : versionText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(didCopy ? PanelDesign.accent : (isHovering ? PanelDesign.textPrimary : PanelDesign.textMuted))
                    .lineLimit(1)

                if isBeta && !didCopy {
                    Text("BETA")
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(0.3)
                        .foregroundStyle(PanelDesign.accent)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(PanelDesign.accent.opacity(0.14))
                        .clipShape(PanelChromeShape(role: .capsule))
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .panelHoverSurface(cornerRadius: 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .onDisappear { resetTask?.cancel() }
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: isHovering)
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: didCopy)
        .help(L("点击复制版本号", "Click to copy version"))
        .accessibilityLabel("\(L("版本", "Version")) \(versionText)")
    }

    private func copy() {
        guard ClipboardCoordinator.shared.writeString(versionText, policy: .ignore) else { return }
        didCopy = true
        resetTask?.cancel()
        resetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled else { return }
            didCopy = false
        }
    }
}
