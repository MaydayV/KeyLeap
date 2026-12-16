import AppKit
import KeyLeapCore
import SwiftUI
import UniformTypeIdentifiers

extension SettingsPanelView {
    var generalSettings: some View {
        let currentVersion = SettingsGuidance.currentAppVersion()
        let guidance = appState.settings.settingsGuidance

        return VStack(alignment: .leading, spacing: 20) {
            if !guidance.quickStartDismissed {
                SettingsQuickStartCard(
                    historyShortcut: appState.settings.historyHotKey.displayString,
                    screenshotShortcut: appState.settings.screenshotHotKey.displayString,
                    accessibilityGranted: accessibilityGranted,
                    screenCaptureGranted: screenCaptureGranted,
                    onOpenAccessibility: { openAccessibilitySettings() },
                    onOpenScreenCapture: { openScreenCaptureSettings() },
                    onDismiss: {
                        appState.updateSettings {
                            $0.settingsGuidance.dismissQuickStart()
                        }
                    }
                )
            } else if guidance.shouldShowUpdateBanner(currentVersion: currentVersion) {
                SettingsUpdateMicroBanner(
                    version: currentVersion,
                    onOpenChangelog: {
                        NSWorkspace.shared.open(AppLinks.changelogURL)
                    },
                    onDismiss: {
                        appState.updateSettings {
                            $0.settingsGuidance.dismissUpdateBanner(version: currentVersion)
                        }
                    }
                )
            }

            SettingsGroup(title: L("基本", "General")) {
                SettingsRow(title: L("语言", "Language")) {
                    SettingsSegmentedPicker(
                        selection: languageBinding,
                        options: AppLanguage.allCases.map {
                            .init(value: $0, title: $0.compactDisplayName)
                        }
                    )
                }

                SettingsDivider()

                SettingsRow(title: L("开机自启动", "Launch at Login"),
                            detail: launchAtLoginDetail,
                            isEnabled: appState.launchAtLoginStatus.canToggle) {
                    SettingsToggle(isOn: launchAtLoginBinding)
                        .disabled(!appState.launchAtLoginStatus.canToggle)
                }
            }

            appearanceSettings

            basicSoundFeedbackGroup

            SettingsGroup(title: L("更新", "Updates")) {
                SettingsRow(title: L("软件更新", "Software Update"), detail: updateStatusDetail) {
                    Button {
                        updates.checkForUpdates()
                    } label: {
                        if updates.pendingInstallVersion != nil {
                            Label(L("立即安装", "Install Now"), appSymbol: "square.and.arrow.down")
                        } else {
                            Label(L("检查更新", "Check Now"), appSymbol: "arrow.clockwise")
                        }
                    }
                    .settingsActionButton(
                        prominent: updates.availableVersion != nil || updates.pendingInstallVersion != nil
                    )
                    .disabled(!updates.isConfigured)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("自动检查更新", "Check Automatically"),
                    isEnabled: updates.isConfigured
                ) {
                    SettingsToggle(isOn: Binding(
                        get: { updates.automaticallyChecks },
                        set: { updates.setAutomaticallyChecks($0) }
                    ))
                    .disabled(!updates.isConfigured)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("自动下载并安装", "Auto-Install Updates"),
                    isEnabled: updates.isConfigured && updates.automaticallyChecks
                ) {
                    SettingsToggle(isOn: Binding(
                        get: { updates.automaticallyInstalls },
                        set: { updates.setAutomaticallyInstalls($0) }
                    ))
                    .disabled(!updates.isConfigured || !updates.automaticallyChecks)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("接收测试版更新", "Receive Beta Updates"),
                    detail: L("提前体验新功能，关闭后下个正式版切回稳定版", "Early access; returns to stable on next release"),
                    isEnabled: updates.isConfigured
                ) {
                    SettingsToggle(isOn: Binding(
                        get: { updates.receivesBetaUpdates },
                        set: { updates.setReceivesBetaUpdates($0) }
                    ))
                    .disabled(!updates.isConfigured)
                }
            }
        }
    }

    var clipboardSettings: some View {
        VStack(alignment: .leading, spacing: 20) {
            pasteBehaviorGroup
                .id("paste_behavior")

            SettingsGroup(title: L("采集与搜索", "Capture & Search")) {
                SettingsRow(
                    title: L("暂停监听剪贴板", "Pause Clipboard Monitoring"),
                    detail: L("临时停止记录新复制的文本与图片", "Temporarily pause recording new copies")
                ) {
                    SettingsToggle(isOn: pausedBinding)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("剪贴板图片后台文字搜索", "Offline Clipboard Image Search"),
                    detail: L(
                        "在后台离线识别历史图片中的文字，支持在剪贴板直接搜图内文字",
                        "Recognizes text inside copied images in the background so you can search image text"
                    ),
                    isHighlighted: highlightedTargetID == "clipboard_ocr_index"
                ) {
                    SettingsToggle(isOn: Binding(
                        get: { appState.settings.indexClipboardImagesWithOCR },
                        set: { enabled in
                            appState.updateSettings { $0.indexClipboardImagesWithOCR = enabled }
                        }
                    ))
                }
                .id("clipboard_ocr_index")
            }

            SettingsGroup(title: L("面板布局与交互", "Panel Layout & Interaction")) {
                SettingsRow(title: L("历史面板位置", "History Panel Position")) {
                    SettingsSegmentedPicker(
                        selection: historyPanelPlacementBinding,
                        options: [
                            .init(value: .bottom, title: L("底部", "Bottom"), systemImage: "rectangle.bottomthird.inset.filled"),
                            .init(value: .top, title: L("顶部", "Top"), systemImage: "rectangle.topthird.inset.filled")
                        ]
                    )
                }

                SettingsDivider()

                SettingsRow(title: L("点击外部自动隐藏", "Auto-Hide on Click Outside")) {
                    SettingsToggle(isOn: autoHideBinding)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("收藏夹 Markdown 导出位置", "Collection Markdown Export Folder"),
                    detail: markdownExportDirectoryDetail,
                    isHighlighted: highlightedTargetID == "markdown_export_dir"
                ) {
                    HStack(spacing: 8) {
                        if !appState.settings.markdownExportDirectoryPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button(L("恢复默认", "Reset")) {
                                appState.updateSettings {
                                    $0.markdownExportDirectoryPath = ""
                                }
                            }
                            .settingsActionButton()
                        }
                        Button {
                            chooseMarkdownExportDirectory()
                        } label: {
                            Label(L("选择…", "Choose…"), appSymbol: "folder")
                        }
                        .settingsActionButton()
                    }
                }
                .id("markdown_export_dir")
            }

            HistoryTabsSettingsView(
                appState: appState,
                isExpanded: $isHistoryTabsExpanded,
                hasNewBadge: isFeatureNew(FeatureBadgeCatalog.historyTabs)
            )

            privacyProtectionGroup
                .id("privacy_protection")

            basicIgnoredAppsGroup
                .id("ignored_apps")
        }
    }

    private var pasteBehaviorGroup: some View {
        let plainTextKey = appState.settings.plainTextPasteModifier.symbol
        return SettingsGroup(title: L("粘贴项目", "Paste Items")) {
            ForEach(Array(ClipboardPasteBehavior.allCases.enumerated()), id: \.element.id) { idx, mode in
                if idx > 0 {
                    SettingsDivider()
                }
                let isSelected = appState.settings.pasteBehavior == mode
                Button {
                    appState.updateSettings { $0.pasteBehavior = mode }
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: isSelected ? "record.circle.fill" : "circle")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(isSelected ? Color.accentColor : PanelDesign.textMuted)
                            .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(PanelDesign.textPrimary)
                            Text(mode.detail)
                                .font(PanelDesign.captionFont)
                                .foregroundStyle(PanelDesign.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            SettingsDivider()

            SettingsRow(
                title: L("始终以纯文本粘贴", "Always Paste as Plain Text"),
                detail: L(
                    "开启后默认去除富文本格式；按住 \(plainTextKey) 可临时保留原格式粘贴",
                    "Strips formatting by default; hold \(plainTextKey) to paste with original formatting"
                ),
                isHighlighted: highlightedTargetID == "paste_behavior"
            ) {
                SettingsToggle(isOn: Binding(
                    get: { appState.settings.alwaysPasteAsPlainText },
                    set: { enabled in
                        appState.updateSettings { $0.alwaysPasteAsPlainText = enabled }
                    }
                ))
            }
        }
    }

    private var privacyProtectionGroup: some View {
        SettingsGroup(
            title: L("隐私保护", "Privacy"),
            footer: L(
                "链接仅在本机解析，\(AppIdentity.displayName) 不会向外部网页发送预览请求。",
                "Links are parsed locally only; \(AppIdentity.displayName) never fetches external web previews."
            )
        ) {
            SettingsRow(
                title: L("在屏幕共享期间显示", "Show During Screen Sharing"),
                detail: L(
                    "关闭后，屏幕共享或录屏时自动隐藏剪贴板历史、控制中心、粘贴队列与待办/拼图（不影响桌面贴图）",
                    "When off, hides History, Control Center, Paste Queue, and Todo/Collage during screen sharing or recording (pins stay visible)"
                ),
                isHighlighted: highlightedTargetID == "privacy_protection"
            ) {
                SettingsToggle(isOn: Binding(
                    get: { appState.settings.showDuringScreenSharing },
                    set: { visible in
                        appState.updateSettings { $0.showDuringScreenSharing = visible }
                    }
                ))
            }

            SettingsDivider()

            SettingsRow(
                title: L("忽略机密内容", "Ignore Confidential Content"),
                detail: L("检测到密码管理器标记的敏感数据时自动跳过", "Skip sensitive items marked by password managers")
            ) {
                SettingsToggle(isOn: Binding(
                    get: { appState.settings.ignoreConfidentialContent },
                    set: { enabled in
                        appState.updateSettings { $0.ignoreConfidentialContent = enabled }
                    }
                ))
            }

            SettingsDivider()

            SettingsRow(
                title: L("忽略瞬时内容", "Ignore Transient Content"),
                detail: L("不保存其他应用程序生成的临时或自动剪贴板数据", "Skip temporary or auto-generated clipboard data from other apps")
            ) {
                SettingsToggle(isOn: Binding(
                    get: { appState.settings.ignoreTransientContent },
                    set: { enabled in
                        appState.updateSettings { $0.ignoreTransientContent = enabled }
                    }
                ))
            }
        }
    }

    private var basicSoundFeedbackGroup: some View {
        let isEnabled = appState.settings.soundFeedback.isEnabled
        let hasCustomEventSounds = appState.settings.soundFeedback.eventSounds != SoundFeedbackSettings.defaultEventSounds()
        return SettingsGroup(title: L("操作音效", "Sound Feedback")) {
            SettingsRow(
                title: L("启用操作音效", "Enable Sound Feedback"),
                detail: L("录屏时自动静音", "Muted while recording"),
                isNew: isFeatureNew(FeatureBadgeCatalog.soundFeedback)
            ) {
                SettingsToggle(isOn: soundFeedbackEnabledBinding)
            }

            if isEnabled {
                SettingsDivider()

                SettingsRow(title: L("音量", "Volume")) {
                    SettingsSliderControl(
                        value: $soundVolumeDraft,
                        range: 0...1,
                        valueText: "\(Int((soundVolumeDraft * 100).rounded()))%",
                        accessibilityLabel: L("音量", "Volume"),
                        onEditingChanged: { editing in
                            isEditingSoundVolume = editing
                            if !editing {
                                commitSoundVolumeIfNeeded()
                            }
                        },
                        canReset: abs(soundVolumeDraft - SoundFeedbackSettings.defaultVolume) > 0.005,
                        resetHelp: L("恢复默认音量", "Reset volume")
                    ) {
                        soundVolumeDraft = SoundFeedbackSettings.defaultVolume
                        commitSoundVolumeIfNeeded()
                    }
                }

                SettingsDivider()

                SettingsExpandableRow(
                    isExpanded: $isSoundEventsExpanded,
                    title: L("自定义各事件音色", "Customize Event Sounds"),
                    badgeText: hasCustomEventSounds ? L("已自定义", "Customized") : nil
                ) {
                    inlineSoundEventRows
                }
                .id("sound_events")
            }
        }
    }



    @ViewBuilder
    private var inlineSoundEventRows: some View {
        let soundSettings = appState.settings.soundFeedback
        let catalog = soundManager.catalog
        let isHighlighted = highlightedTargetID == "sound_events"

        ForEach(Array(SoundFeedbackEvent.allCases.enumerated()), id: \.element) { index, event in
            let currentChoice = soundSettings.choice(for: event)
            if index > 0 {
                SettingsDivider()
            }
            SettingsRow(title: event.title, isHighlighted: isHighlighted && index == 0) {
                HStack(spacing: 8) {
                    Picker("", selection: soundChoiceBinding(for: event)) {
                        Text(L("无（静音）", "None (Silent)"))
                            .tag(SoundChoice.none)

                        if !catalog.contains(currentChoice) {
                            Divider()
                            Text(fallbackSoundChoiceTitle(currentChoice, catalog: catalog))
                                .tag(currentChoice)
                        }

                        if !catalog.coreAudioSounds.isEmpty || !catalog.systemSounds.isEmpty {
                            Section(L("系统内置", "Built-in System")) {
                                ForEach(catalog.coreAudioSounds, id: \.fileName) { entry in
                                    Text(entry.displayName)
                                        .tag(entry.choice)
                                }
                                ForEach(catalog.systemSounds, id: \.self) { name in
                                    Text(name)
                                        .tag(SoundChoice.system(name: name))
                                }
                            }
                        }

                        if !catalog.userSounds.isEmpty {
                            Section(L("用户音效", "User Sounds")) {
                                ForEach(catalog.userSounds, id: \.self) { fileName in
                                    Text(catalog.displayName(forUserSound: fileName))
                                        .tag(SoundChoice.userSound(fileName: fileName))
                                }
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 184, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)

                    Button {
                        SoundFeedbackManager.shared.audition(
                            currentChoice,
                            volume: soundVolumeDraft,
                            fallbackEvent: event
                        )
                    } label: {
                        Image(appSymbol: "speaker.wave.2")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(IconOnlyButtonStyle())
                    .disabled(currentChoice == .none || soundVolumeDraft <= 0.001)
                    .help(L("试听当前音效", "Preview Sound"))
                    .accessibilityLabel(L("试听 \(event.title)", "Preview \(event.title)"))
                }
            }
        }

        SettingsDivider()

        HStack(alignment: .center, spacing: 12) {
            Text(L("支持 ~/Library/Sounds/ 自定义音频", "Custom audio: ~/Library/Sounds/"))
            .font(PanelDesign.captionFont)
            .foregroundStyle(PanelDesign.textMuted)
            .lineSpacing(1.5)
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Button(L("恢复默认音色", "Reset Defaults")) {
                appState.updateSettings {
                    $0.soundFeedback.eventSounds = SoundFeedbackSettings.defaultEventSounds()
                }
            }
            .settingsActionButton()
            .disabled(soundSettings.eventSounds == SoundFeedbackSettings.defaultEventSounds())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Helpers & Bindings

    private var updateStatusDetail: String {
        guard updates.isConfigured else { return L("当前构建未启用更新", "Updates unavailable in this build") }
        if let version = updates.pendingInstallVersion {
            return L("v\(version) 已就绪，空闲时自动安装", "v\(version) ready; installs when idle")
        }
        if let version = updates.downloadingVersion {
            return L("正在后台下载 v\(version)…", "Downloading v\(version)…")
        }
        if let version = updates.availableVersion {
            return L("发现新版本 v\(version)", "v\(version) available")
        }
        guard let date = updates.lastCheckDate else { return L("尚未检查更新", "Not checked yet") }
        let formatted = date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: AppLocalization.locale))
        return L("上次检查：\(formatted)", "Last checked: \(formatted)")
    }

    /// 仅在需要用户处理或更新失败时解释开机自启动状态。
    private var launchAtLoginDetail: String? {
        if let message = appState.launchAtLoginMessage {
            return message
        }
        guard appState.launchAtLoginStatus == .requiresApproval else { return nil }
        return appState.launchAtLoginStatus.settingsDetail
    }

    func commitSoundVolumeIfNeeded() {
        isEditingSoundVolume = false
        let committed = soundVolumeDraft
        guard abs(appState.settings.soundFeedback.volume - committed) > 0.0001 else { return }
        appState.updateSettings {
            $0.soundFeedback.volume = committed
        }
    }

    private var soundFeedbackEnabledBinding: Binding<Bool> {
        Binding(
            get: { appState.settings.soundFeedback.isEnabled },
            set: { enabled in
                appState.updateSettings { $0.soundFeedback.isEnabled = enabled }
            }
        )
    }

    private func soundChoiceBinding(for event: SoundFeedbackEvent) -> Binding<SoundChoice> {
        Binding(
            get: { appState.settings.soundFeedback.choice(for: event) },
            set: { newChoice in
                appState.updateSettings {
                    $0.soundFeedback.setChoice(newChoice, for: event)
                }
            }
        )
    }

    private func fallbackSoundChoiceTitle(_ choice: SoundChoice, catalog: SoundFeedbackCatalog) -> String {
        switch choice {
        case .none:
            return L("无（静音）", "None (Silent)")
        case let .system(name):
            return L("\(name)（不可用）", "\(name) (Unavailable)")
        case let .coreAudioSystem(fileName):
            let base = SoundFeedbackCatalogSpec.coreAudioEntry(for: fileName)?.displayName ?? fileName
            return L("\(base)（不可用）", "\(base) (Unavailable)")
        case let .userSound(fileName):
            let base = catalog.displayName(forUserSound: fileName)
            return L("\(base)（不可用）", "\(base) (Unavailable)")
        }
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding {
            appState.settings.language
        } set: { value in
            appState.updateSettings { $0.language = value }
        }
    }

    private var historyPanelPlacementBinding: Binding<HistoryPanelPlacement> {
        Binding {
            appState.settings.historyPanelPlacement
        } set: { value in
            appState.updateSettings { $0.historyPanelPlacement = value }
        }
    }

    var todoPanelPlacementBinding: Binding<TodoPanelPlacement> {
        Binding {
            appState.settings.todoPanelPlacement
        } set: { value in
            appState.updateSettings { $0.todoPanelPlacement = value }
        }
    }

    private var pausedBinding: Binding<Bool> {
        Binding {
            appState.settings.isMonitoringPaused
        } set: { value in
            appState.updateSettings { $0.isMonitoringPaused = value }
        }
    }

    var basicIgnoredAppsGroup: some View {
        let ignored = appState.settings.ignoredBundleIdentifiers
        let isCustomized = ignored != AppSettings.defaultIgnoredBundleIdentifiers
        let ownBundleID = Bundle.main.bundleIdentifier?.lowercased()
        let runningApps = NSWorkspace.shared.runningApplications
            .filter { app in
                guard app.activationPolicy == .regular,
                      let bundleID = app.bundleIdentifier?.lowercased(),
                      bundleID != ownBundleID,
                      !ignored.contains(bundleID) else {
                    return false
                }
                return true
            }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }

        return VStack(alignment: .leading, spacing: 7) {
            SettingsGroupHeader(title: L("忽略应用程序", "Ignored Applications")) {
                if isCustomized {
                    Button(L("恢复默认", "Reset Defaults")) {
                        selectedIgnoredBundleID = nil
                        appState.updateSettings {
                            $0.ignoredBundleIdentifiers = AppSettings.defaultIgnoredBundleIdentifiers
                        }
                    }
                    .settingsActionButton()
                }
            }

            SettingsGroup(
                footer: L(
                    "不要保存从以下应用程序复制的内容。",
                    "Do not save content copied from the applications below."
                )
            ) {
                if ignored.isEmpty {
                    Text(L("暂无忽略应用程序", "No ignored applications"))
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                } else {
                    ForEach(Array(ignored.enumerated()), id: \.element) { idx, bundleID in
                        if idx > 0 {
                            SettingsDivider()
                        }
                        let appName = resolvedApplicationDisplayName(for: bundleID)
                        let isSelected = selectedIgnoredBundleID == bundleID
                        HStack(spacing: 10) {
                            SourceApplicationIconView(
                                bundleIdentifier: bundleID,
                                applicationName: appName,
                                size: 20
                            )
                            Text(appName ?? bundleID)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(isSelected ? Color.white : PanelDesign.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(isSelected ? Color.accentColor : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedIgnoredBundleID = isSelected ? nil : bundleID
                        }
                        .help(bundleID)
                    }
                }

                SettingsDivider()

                HStack(spacing: 0) {
                    Menu {
                        Button(L("选择应用程序…", "Choose Application…")) {
                            chooseIgnoredApplication()
                        }
                        if !runningApps.isEmpty {
                            Divider()
                            ForEach(runningApps, id: \.processIdentifier) { app in
                                if let bundleID = app.bundleIdentifier {
                                    Button(app.localizedName ?? bundleID) {
                                        addIgnoredBundleID(bundleID)
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 26, height: 22)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(L("添加忽略应用程序", "Add Ignored Application"))

                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(0.6))
                        .frame(width: 0.5, height: 14)

                    Button {
                        guard let target = selectedIgnoredBundleID else { return }
                        selectedIgnoredBundleID = nil
                        appState.updateSettings {
                            $0.ignoredBundleIdentifiers.removeAll { $0 == target }
                        }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 26, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(selectedIgnoredBundleID == nil ? PanelDesign.textDim : PanelDesign.textPrimary)
                    .disabled(selectedIgnoredBundleID == nil)
                    .help(L("移除选中的应用程序", "Remove Selected Application"))

                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
            }
        }
    }

    private func resolvedApplicationDisplayName(for bundleIdentifier: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return FileManager.default.displayName(atPath: url.path)
    }

    private func addIgnoredBundleID(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return }
        appState.updateSettings {
            $0.ignoredBundleIdentifiers = AppSettings.normalizedIgnoredBundleIdentifiers(
                $0.ignoredBundleIdentifiers + [trimmed]
            )
        }
    }

    private func chooseIgnoredApplication() {
        let panel = NSOpenPanel()
        panel.title = L("选择要忽略的应用程序", "Choose Application to Ignore")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.begin { response in
            guard response == .OK else { return }
            let bundleIDs = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
            guard !bundleIDs.isEmpty else { return }
            Task { @MainActor in
                for id in bundleIDs {
                    addIgnoredBundleID(id)
                }
            }
        }
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding {
            appState.launchAtLoginStatus.isSwitchOn
        } set: { value in
            appState.setLaunchAtLoginEnabled(value)
        }
    }

    private var autoHideBinding: Binding<Bool> {
        Binding {
            appState.settings.autoHidePanels
        } set: { value in
            appState.updateSettings { $0.autoHidePanels = value }
        }
    }

    var imageExportFormatBinding: Binding<ImageExportFormat> {
        Binding {
            appState.settings.imageExportFormat
        } set: { value in
            appState.updateSettings {
                $0.imageExportFormat = value
            }
        }
    }

    var exportDirectoryDetail: String {
        let path = appState.settings.exportDirectoryPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty {
            return L("默认（下载）", "Default (Downloads)")
        }
        return path
    }

    func chooseExportDirectory() {
        chooseDirectory(
            message: L("选择图片与下载默认保存目录", "Choose the default folder for images and downloads"),
            initialDirectory: ClipboardRecordExport.resolvedDirectory(
                configuredPath: appState.settings.exportDirectoryPath
            )
        ) { path in
            appState.updateSettings { $0.exportDirectoryPath = path }
        }
    }

    var markdownExportDirectoryDetail: String {
        let path = appState.settings.markdownExportDirectoryPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty {
            return L("默认（下载）", "Default (Downloads)")
        }
        return path
    }

    func chooseMarkdownExportDirectory() {
        chooseDirectory(
            message: L("选择收藏夹 Markdown 导出默认保存目录", "Choose the default folder for Markdown collection exports"),
            initialDirectory: ClipboardRecordExport.resolvedDirectory(
                configuredPath: appState.settings.markdownExportDirectoryPath
            )
        ) { path in
            appState.updateSettings { $0.markdownExportDirectoryPath = path }
        }
    }

    var recordPathDetail: String {
        let path = appState.settings.screenRecordSettings.outputDirectoryPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty {
            return L("默认：影片/\(AppIdentity.displayName)", "Default: Movies/\(AppIdentity.displayName)")
        }
        return path
    }

    func chooseRecordOutputDirectory() {
        let current = appState.settings.screenRecordSettings.outputDirectoryPath
        chooseDirectory(
            message: L("选择录屏文件默认保存目录", "Choose the default folder for screen recordings"),
            initialDirectory: current.isEmpty ? nil : URL(fileURLWithPath: current, isDirectory: true)
        ) { path in
            appState.updateSettings { $0.screenRecordSettings.outputDirectoryPath = path }
        }
    }

    var recordAskPathBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.askOutputPathEveryTime
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.askOutputPathEveryTime = value
            }
        }
    }
}
