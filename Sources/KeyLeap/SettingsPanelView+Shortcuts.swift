import KeyLeapCore
import SwiftUI

enum ShortcutSettingsTab: String, CaseIterable, Identifiable {
    case global
    case panelAndScreenshot
    case reference

    var id: String { rawValue }

    var title: String {
        switch self {
        case .global: L("全局快捷键", "Global")
        case .panelAndScreenshot: L("面板与截图", "Panel & Capture")
        case .reference: L("按键速查", "Reference")
        }
    }
}

extension SettingsPanelView {
    var shortcutSettings: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let hotKeyMessage = appState.hotKeyMessage {
                shortcutFeedbackBanner(hotKeyMessage)
            }

            Picker("", selection: $selectedShortcutTab) {
                ForEach(ShortcutSettingsTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch selectedShortcutTab {
            case .global:
                globalShortcutsTabContent
            case .panelAndScreenshot:
                panelAndScreenshotShortcutsTabContent
            case .reference:
                referenceShortcutsTabContent
            }
        }
    }

    @ViewBuilder
    private var globalShortcutsTabContent: some View {
        SettingsGroup(
            title: L("系统级全局热键", "Global Shortcuts"),
            footer: L("F1–F20 支持单键绑定，按 Delete 清空。", "F1–F20 work solo; press Delete to clear.")
        ) {
            SettingsRow(title: L("剪贴板历史", "Clipboard History")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .history))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("区域截图", "Region Screenshot")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .screenshot))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("截图文字识别（OCR）", "Screenshot OCR")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .ocrScreenshot))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(
                title: L("截图翻译（直接翻译）", "Screenshot Translate"),
                detail: L("打开截图选区框，框选后自动识别并翻译文字", "Opens selection and automatically recognizes & translates text")
            ) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .translateScreenshot))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(
                title: L("区域录屏（直接录屏）", "Screenshot Record"),
                detail: L("打开截图选区框，框选后自动开启区域录屏", "Opens selection and automatically starts region recording")
            ) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .recordScreenshot))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("待办面板", "Todos")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .todo))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("拼图工作台", "Collage")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .collage))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("切换贴图穿透", "Toggle Pin Click-Through")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .pinClickThroughToggle))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(
                title: L("顺序粘贴下一条", "Paste Next in Queue"),
                detail: L("顺序粘贴队列激活时，直接粘贴下一条并前进", "Pastes the next item and advances when Paste Queue is active")
            ) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .pasteQueueNext))
                    .frame(width: 132, height: 26)
            }
        }

        consolidatedQuickActionsGroup

        historyPanelModifiersGroup

        resetShortcutsBar
    }

    @ViewBuilder
    private var panelAndScreenshotShortcutsTabContent: some View {
        historyPanelModifiersGroup
        inPanelShortcutsGroup
        screenshotPanelShortcutsGroup
        resetShortcutsBar
    }

    private var historyPanelModifiersGroup: some View {
        SettingsGroup(title: L("历史面板修饰键", "History Panel Modifiers")) {
            SettingsRow(
                title: L("快速粘贴", "Quick Paste"),
                isHighlighted: highlightedTargetID == "quick_paste_modifier"
            ) {
                HStack(spacing: 6) {
                    Picker("", selection: Binding(
                        get: { appState.settings.quickPasteModifier },
                        set: { value in
                            appState.updateSettings { $0.quickPasteModifier = value }
                        }
                    )) {
                        ForEach(HistoryQuickPasteModifier.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()

                    if appState.settings.quickPasteModifier != .disabled {
                        Text("+ 1…9")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(PanelDesign.textSecondary)
                    }
                }
            }
            .id("quick_paste_modifier")

            SettingsDivider()

            SettingsRow(
                title: L("纯文本模式", "Plain Text Mode"),
                detail: L("按住该修饰键粘贴时切换纯文本 / 原格式", "Hold while pasting to toggle plain text vs. original formatting")
            ) {
                Picker("", selection: Binding(
                    get: { appState.settings.plainTextPasteModifier },
                    set: { value in
                        appState.updateSettings { $0.plainTextPasteModifier = value }
                    }
                )) {
                    ForEach(PlainTextPasteModifier.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var referenceShortcutsTabContent: some View {
        historyPanelFixedKeysCard
        screenshotFixedKeysCard
    }

    private var consolidatedQuickActionsGroup: some View {
        SettingsGroup(title: L("快速操作与预设", "Quick Actions & Presets")) {
            if !screenshotQuickPresets.isEmpty {
                ForEach(screenshotQuickPresets) { preset in
                    SettingsRow(
                        title: preset.displayTitle,
                        detail: preset.action.title
                    ) {
                        ShortcutRecorderView(hotKey: assignmentBinding(for: .screenshotQuickPreset(preset.id)))
                            .frame(width: 132, height: 26)
                    }
                    SettingsDivider()
                }
            }

            Button {
                navigateTo(section: .quickActions, highlightID: "quick_actions")
            } label: {
                SettingsRow(
                    title: L("管理快速操作与截图预设", "Manage Quick Actions & Presets"),
                    detail: L(
                        "已配置 \(quickActions.count) 条快速操作 · \(screenshotQuickPresets.count) 条截图预设",
                        "\(quickActions.count) quick actions · \(screenshotQuickPresets.count) presets configured"
                    )
                ) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PanelDesign.textDim)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var resetShortcutsBar: some View {
        HStack(spacing: 8) {
            Spacer()
            Button {
                confirmResetShortcutsToDefaults()
            } label: {
                Text(L("将快捷键重置为默认…", "Reset Shortcuts to Defaults…"))
            }
            .settingsActionButton()
        }
    }

    private func confirmResetShortcutsToDefaults() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("将所有快捷键重置为默认？", "Reset All Shortcuts to Defaults?")
        alert.informativeText = L(
            "这会恢复全局快捷键、面板修饰键、截图快捷键，并清空截图快速预设的快捷键绑定。",
            "This restores global shortcuts, panel modifiers, screenshot shortcuts, and clears quick preset hotkeys."
        )
        let resetButton = alert.addButton(withTitle: L("重置", "Reset"))
        resetButton.hasDestructiveAction = true
        alert.addButton(withTitle: L("取消", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        var reset = HotKeyAssignmentSet.from(settings: AppSettings())
        reset.screenshotQuickPresets = screenshotQuickPresets.map { preset in
            var cleared = preset
            cleared.hotKey = nil
            return cleared
        }
        applyDraftHotKeys(reset)
        appState.updateSettings {
            $0.quickPasteModifier = .command
            $0.plainTextPasteModifier = .shift
        }
    }

    private var inPanelShortcutsGroup: some View {
        SettingsGroup(
            title: L("面板内快捷键", "In-Panel Shortcuts"),
            footer: L("仅在历史面板或截图标注激活时生效。", "Active only while History or Screenshot annotation is open.")
        ) {
            SettingsRow(title: L("贴图到屏幕", "Pin to Screen")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .pin))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("收藏／取消收藏", "Toggle Favorite")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .favorite))
                    .frame(width: 132, height: 26)
            }
        }
    }

    private var screenshotPanelShortcutsGroup: some View {
        SettingsGroup(
            title: L("截图面板快捷键", "Screenshot Panel Shortcuts"),
            footer: L(
                "仅在截图遮罩打开时生效；输入文字标注期间单键快捷键自动暂停，避免误触。",
                "Active only during capture; single-key shortcuts pause automatically while typing text annotations."
            ),
            isNew: isFeatureNew(FeatureBadgeCatalog.screenshotPanelShortcuts)
        ) {
            SettingsRow(title: L("复制画面", "Copy Capture")) {
                ShortcutRecorderView(hotKey: assignmentBinding(for: .copy))
                    .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("保存图片", "Save Image")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .screenshotSave),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("滚动长截图", "Long Screenshot")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .screenshotLongCapture),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("文字识别（OCR）", "OCR Text")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .screenshotOCR),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("翻译选区文字", "Translate Text")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .screenshotTranslate),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("区域录屏", "Record Region")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .screenshotRecord),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("像素取色器", "Color Picker")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .screenshotColorPicker),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("上一截图区域", "Prev Region")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .previousScreenshotRegion),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }

            SettingsDivider()

            SettingsRow(title: L("下一截图区域", "Next Region")) {
                ShortcutRecorderView(
                    hotKey: assignmentBinding(for: .nextScreenshotRegion),
                    allowsSingleKey: true
                )
                .frame(width: 132, height: 26)
            }
        }
    }



    private var historyPanelFixedKeysCard: some View {
        let quickPrefix = appState.settings.quickPasteModifier.symbolPrefix
        let plainKey = appState.settings.plainTextPasteModifier.symbol
        var entries: [(key: String, desc: String)] = [
            ("⌘F", L("聚焦搜索框", "Focus Search"))
        ]
        if let quickPrefix {
            entries.append(("\(quickPrefix)1 – \(quickPrefix)9", L("快速粘贴前 9 条记录", "Quick Paste Items 1–9")))
        }
        if appState.settings.quickPasteModifier != .option {
            entries.append(("⌥1 – ⌥7", L("切换对应标签页", "Switch to Tab 1–7")))
        }
        entries.append(contentsOf: [
            ("Tab / ⇧Tab", L("循环切换标签页", "Cycle Tabs")),
            ("← / → / ↑ / ↓", L("移动选中项", "Move Selection")),
            ("Return / \(plainKey)Return", L("粘贴 / 纯文本粘贴", "Paste / Plain Text")),
            ("Space", L("展开收藏夹 / 多选勾选", "Toggle Folder / Check")),
            ("⌘N", L("将选中项转为待办", "Convert Selection to Todo")),
            ("⌘G", L("新建收藏夹", "New Collection")),
            ("⌘⌫", L("删除选中项", "Delete Selected")),
            ("Esc", L("清搜索 / 退多选 / 关闭", "Clear Search / Exit / Close"))
        ])
        return keyReferenceGridCard(
            title: L("历史面板固定按键速查", "History Panel Key Reference"),
            entries: entries
        )
    }

    private var screenshotFixedKeysCard: some View {
        keyReferenceGridCard(
            title: L("截图模式固定按键速查", "Screenshot Mode Key Reference"),
            entries: [
                (L("Return / 双击", "Return / Double-Click"), L("完成并复制截图", "Copy Capture")),
                (L("右键", "Right-Click"), L("撤销选区或退出截图", "Clear Selection / Exit")),
                ("Space", L("切换放大镜与取色详情", "Toggle Magnifier")),
                ("⌘Z / ⇧⌘Z", L("撤销 / 重做标注", "Undo / Redo")),
                ("Esc", L("取消并退出截图", "Cancel Capture"))
            ]
        )
    }

    private func keyReferenceGridCard(
        title: String,
        entries: [(key: String, desc: String)]
    ) -> some View {
        SettingsGroup(title: title) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(minimum: 180), spacing: 12),
                    GridItem(.flexible(minimum: 180), spacing: 12)
                ],
                spacing: 8
            ) {
                ForEach(entries, id: \.key) { entry in
                    HStack(spacing: 8) {
                        Text(entry.key)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(PanelDesign.textPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(PanelDesign.bgHighlight)
                            .clipShape(PanelChromeShape(role: .control, corner: 5))
                            .overlay(
                                PanelChromeBorder(
                                    role: .control,
                                    color: PanelDesign.borderSubtle,
                                    calibrationColor: PanelDesign.accent,
                                    corner: 5
                                )
                            )
                        Text(entry.desc)
                            .font(PanelDesign.captionFont)
                            .foregroundStyle(PanelDesign.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(14)
        }
    }

    func shortcutFeedbackBanner(_ hotKeyMessage: String) -> some View {
        let isSuccess = hotKeyMessage.hasPrefix(L("快捷键已应用", "Shortcuts applied"))
            || hotKeyMessage.hasPrefix("快捷键已应用")
            || hotKeyMessage.hasPrefix("Shortcuts applied")
        let isHardFailure = hotKeyMessage.contains(L("失败", "failed"))
            || hotKeyMessage.contains(L("其他应用", "another app"))
            || hotKeyMessage.contains("失败")
            || hotKeyMessage.contains("其他应用")
            || hotKeyMessage.localizedCaseInsensitiveContains("failed")
            || hotKeyMessage.localizedCaseInsensitiveContains("another app")
        let tint: Color = isSuccess
            ? PanelDesign.success
            : (isHardFailure ? PanelDesign.danger : PanelDesign.warning)
        return HStack(spacing: 8) {
            Image(appSymbol: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .medium))
            .foregroundStyle(tint)

            Text(hotKeyMessage)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(PanelDesign.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 6)

            Button {
                appState.hotKeyMessage = nil
            } label: {
                Image(appSymbol: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("关闭提示", "Dismiss"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(tint.opacity(0.11))
        .clipShape(PanelChromeShape(role: .card))
        .overlay(
            PanelChromeBorder(
                role: .card,
                color: tint.opacity(0.32),
                calibrationColor: PanelDesign.accentSecondary
            )
        )
    }

    // MARK: - Assignment Helpers

    func applyDraftHotKeys(_ set: HotKeyAssignmentSet) {
        _ = appState.applyHotKeys(set)
        applyDraftAssignment(HotKeyAssignmentSet.from(settings: appState.settings))
    }

    var draftAssignmentSet: HotKeyAssignmentSet {
        HotKeyAssignmentSet(
            history: historyHotKey,
            todo: todoHotKey,
            collage: collageHotKey,
            screenshot: screenshotHotKey,
            ocrScreenshot: ocrScreenshotHotKey,
            translateScreenshot: translateScreenshotHotKey,
            recordScreenshot: recordScreenshotHotKey,
            pin: pinHotKey,
            copy: copyHotKey,
            previousScreenshotRegion: previousScreenshotRegionHotKey,
            nextScreenshotRegion: nextScreenshotRegionHotKey,
            quickActions: quickActions,
            screenshotQuickPresets: screenshotQuickPresets,
            favorite: favoriteHotKey,
            screenshotSave: screenshotSaveHotKey,
            screenshotLongCapture: screenshotLongCaptureHotKey,
            screenshotOCR: screenshotOCRHotKey,
            screenshotTranslate: screenshotTranslateHotKey,
            screenshotRecord: screenshotRecordHotKey,
            screenshotColorPicker: screenshotColorPickerHotKey,
            pinClickThroughToggle: pinClickThroughToggleHotKey,
            pasteQueueNext: pasteQueueNextHotKey
        )
    }

    func assignmentBinding(for slot: HotKeySlot) -> Binding<HotKey> {
        Binding {
            draftAssignmentSet.hotKey(for: slot)
        } set: { hotKey in
            applyHotKeyAssignment(hotKey, to: slot)
        }
    }

    private func applyHotKeyAssignment(_ hotKey: HotKey, to slot: HotKeySlot) {
        guard !isApplyingHotKeyAssignment else { return }
        if draftAssignmentSet.hotKey(for: slot) == hotKey { return }
        isApplyingHotKeyAssignment = true
        defer { isApplyingHotKeyAssignment = false }

        let result = HotKeyAssignmentPolicy.assign(hotKey, to: slot, in: draftAssignmentSet)
        if result.rejected, let blockedBy = result.blockedBy {
            appState.hotKeyMessage = L(
                "该组合已被「\(blockedBy.settingsTitle)」占用，截图快捷键不会被替换。",
                "This shortcut is already used by \"\(blockedBy.settingsTitle)\". Screenshot shortcuts cannot be overwritten."
            )
            DiagnosticLogger.warn(.settings, "assign rejected slot=\(slot.settingsTitle) blockedBy=\(blockedBy.settingsTitle)")
            return
        }
        applyDraftAssignment(result.set)
        let applied = appState.applyHotKeys(result.set)
        applyDraftAssignment(HotKeyAssignmentSet.from(settings: appState.settings))
        if applied, !result.cleared.isEmpty {
            let names = result.cleared.map { result.set.settingsTitle(for: $0) }.joined(separator: L("、", ", "))
            appState.hotKeyMessage = L(
                "已与「\(names)」冲突，已清空该项并应用当前快捷键。",
                "Conflicted with \"\(names)\". Cleared the previous binding and applied the new shortcut."
            )
            DiagnosticLogger.info(.settings, "assign cleared \(names) for \(slot.settingsTitle)")
        }
    }

    func syncShortcutDraftsFromSettings() {
        applyDraftAssignment(HotKeyAssignmentSet.from(settings: appState.settings))
    }

    private func applyDraftAssignment(_ set: HotKeyAssignmentSet) {
        historyHotKey = set.history
        todoHotKey = set.todo
        collageHotKey = set.collage
        screenshotHotKey = set.screenshot
        ocrScreenshotHotKey = set.ocrScreenshot
        translateScreenshotHotKey = set.translateScreenshot
        recordScreenshotHotKey = set.recordScreenshot
        pinHotKey = set.pin
        copyHotKey = set.copy
        previousScreenshotRegionHotKey = set.previousScreenshotRegion
        nextScreenshotRegionHotKey = set.nextScreenshotRegion
        quickActions = set.quickActions
        screenshotQuickPresets = set.screenshotQuickPresets
        favoriteHotKey = set.favorite
        screenshotSaveHotKey = set.screenshotSave
        screenshotLongCaptureHotKey = set.screenshotLongCapture
        screenshotOCRHotKey = set.screenshotOCR
        screenshotTranslateHotKey = set.screenshotTranslate
        screenshotRecordHotKey = set.screenshotRecord
        screenshotColorPickerHotKey = set.screenshotColorPicker
        pinClickThroughToggleHotKey = set.pinClickThroughToggle
        pasteQueueNextHotKey = set.pasteQueueNext
    }
}
