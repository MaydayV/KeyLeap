import AppKit
import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    var screenshotSettings: some View {
        let elementSnapDelayMs = ScreenshotStyle.clampedElementSnapDelayMilliseconds(
            appState.settings.screenshotStyle.elementSnapDelayMilliseconds
        )
        let snapEnabled = appState.settings.screenshotStyle.selectionSnapEnabled
        return VStack(alignment: .leading, spacing: 20) {
            SettingsGroup(
                title: L("选区与捕捉", "Selection & Capture"),
                footer: L(
                    "直出模式下松手前按住 ⌥ 可临时进入标注。",
                    "Hold ⌥ before releasing to annotate instead."
                )
            ) {
                SettingsRow(
                    title: L("选区方式", "Selection Mode"),
                    detail: snapEnabled
                        ? L("悬停自动高亮窗口与界面元素，单击选中或拖拽拉框", "Highlights windows and UI elements on hover; click or drag to select")
                        : L("进入截图后直接自由拖拽框选区域，不自动吸附窗口", "Pure freehand drag selection without automatic window snapping"),
                    isHighlighted: highlightedTargetID == "selection_snap_mode"
                ) {
                    SettingsSegmentedPicker(
                        selection: selectionSnapEnabledBinding,
                        options: [
                            .init(value: false, title: L("自定义自由框选", "Freehand")),
                            .init(value: true, title: L("智能吸附", "Smart Snap"))
                        ]
                    )
                }
                .id("selection_snap_mode")

                if snapEnabled {
                    SettingsDivider()

                    SettingsRow(
                        title: L("元素吸附延迟", "Element Snap Delay"),
                        help: L("0 ms 为即时吸附界面元素，调大需悬停更久。", "0 ms snaps immediately to UI elements; higher waits longer.")
                    ) {
                        SettingsSliderControl(
                            value: screenshotElementSnapDelayBinding,
                            range: Double(ScreenshotStyle.elementSnapDelayRange.lowerBound)...Double(ScreenshotStyle.elementSnapDelayRange.upperBound),
                            step: Double(ScreenshotStyle.elementSnapDelayStep),
                            valueText: "\(elementSnapDelayMs) ms",
                            accessibilityLabel: L("元素吸附延迟", "Element Snap Delay"),
                            canReset: elementSnapDelayMs != ScreenshotStyle.defaultElementSnapDelayMilliseconds,
                            resetHelp: L("恢复默认延迟", "Reset delay")
                        ) {
                            appState.updateSettings {
                                $0.screenshotStyle.elementSnapDelayMilliseconds = ScreenshotStyle.defaultElementSnapDelayMilliseconds
                            }
                        }
                    }

                    SettingsDivider()

                    SettingsRow(
                        title: L("穿透截取被遮挡窗口", "Capture Occluded Windows"),
                        help: L(
                            "自动吸附到下方窗口或其元素时，悬停透视预览并截取该窗口无遮挡的实际画面（不改变系统窗口顺序，手动框选仍截视觉合成画面）。",
                            "When snapping to a lower window or its elements, preview and capture the window's unoccluded content without reordering system windows (manual marquee drag still captures the visual composite)."
                        )
                    ) {
                        SettingsToggle(isOn: captureOccludedWindowsBinding)
                    }
                }

                SettingsDivider()

                SettingsRow(title: L("选区后默认动作", "After Selection")) {
                    Picker(L("选区后动作", "After Selection"), selection: postSelectionActionBinding) {
                        ForEach(ScreenshotPostSelectionAction.allCases) { action in
                            Text(action.title).tag(action)
                        }
                    }
                    .settingsMenuPicker()
                }

                SettingsDivider()

                SettingsRow(
                    title: L("截图后显示悬浮缩略图", "Show Floating Thumbnail"),
                    help: L(
                        "复制或保存截图后在屏幕右下角显示可拖拽的快捷缩略图，支持拖入应用、贴图或保存。",
                        "Shows a draggable quick-action thumbnail at the bottom-right after copying or saving."
                    )
                ) {
                    SettingsToggle(isOn: showPostCaptureThumbnailBinding)
                }
            }

            screenshotToolbarAndPresetSummaryGroup

            SettingsGroup(
                title: L("输出样式", "Output Style"),
                help: L("应用于复制与导出截图；屏幕贴图仅保留圆角，不保留外边距。", "Applies when copying or exporting; screen pins keep corner radius without padding.")
            ) {
                SettingsRow(title: L("截图圆角", "Corner Radius")) {
                    SettingsNumericControl(value: screenshotCornerBinding, range: 0...200, unit: "pt")
                }

                SettingsDivider()

                SettingsRow(title: L("截图间距", "Padding")) {
                    SettingsNumericControl(value: screenshotPaddingBinding, range: 0...120, unit: "pt")
                }

                SettingsDivider()

                SettingsRow(
                    title: L("截图阴影", "Shadow"),
                    help: L("随间距缩放，间距为 0 时自动隐藏。", "Scales with padding; hidden at 0 pt.")
                ) {
                    SettingsToggle(isOn: screenshotShadowBinding)
                }

                SettingsDivider()

                SettingsRow(title: L("画布背景", "Canvas Background")) {
                    Picker(L("画布背景", "Canvas Background"), selection: screenshotCanvasBackgroundBinding) {
                        ForEach(ScreenshotCanvasBackground.allCases) { bg in
                            Text(bg.displayName).tag(bg)
                        }
                    }
                    .settingsMenuPicker()
                }
            }

            SettingsGroup(
                title: L("保存与导出", "Saving & Export"),
                help: L("应用于截图保存、贴图保存、历史图片下载与拼图导出；不影响剪贴板复制粘贴。", "Applies to saved screenshots, pins, downloads, and collages; clipboard copy & paste are unaffected.")
            ) {
                SettingsRow(
                    title: L("图片保存位置", "Image Save Location"),
                    detail: exportDirectoryDetail,
                    isHighlighted: highlightedTargetID == "image_export_dir"
                ) {
                    HStack(spacing: 8) {
                        if !appState.settings.exportDirectoryPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button(L("恢复默认", "Reset")) {
                                appState.updateSettings {
                                    $0.exportDirectoryPath = ""
                                }
                            }
                            .settingsActionButton()
                        }
                        Button {
                            chooseExportDirectory()
                        } label: {
                            Label(L("选择…", "Choose…"), appSymbol: "folder")
                        }
                        .settingsActionButton()
                    }
                }
                .id("image_export_dir")

                SettingsDivider()

                SettingsRow(
                    title: L("图片保存格式", "Image Save Format"),
                    isNew: isFeatureNew(FeatureBadgeCatalog.imageExportFormat),
                    isHighlighted: highlightedTargetID == "image_export_format"
                ) {
                    SettingsSegmentedPicker(
                        selection: imageExportFormatBinding,
                        options: ImageExportFormat.allCases.map {
                            .init(value: $0, title: $0.displayName)
                        }
                    )
                }
                .id("image_export_format")
            }

            SettingsGroup(title: L("标注习惯与色彩", "Annotations & Color")) {
                SettingsRow(title: L("记住上次工具", "Remember Last Tool")) {
                    SettingsToggle(isOn: screenshotRememberToolBinding)
                }

                if !appState.settings.screenshotStyle.rememberLastAnnotationTool {
                    SettingsDivider()

                    SettingsRow(title: L("默认标注工具", "Default Tool")) {
                        Picker(L("默认标注工具", "Default Tool"), selection: screenshotDefaultToolBinding) {
                            ForEach(ScreenshotAnnotationKind.allCases, id: \.self) { kind in
                                Text(kind.displayName).tag(kind)
                            }
                        }
                        .settingsMenuPicker()
                    }
                }

                SettingsDivider()

                SettingsRow(
                    title: L("编号自动重排", "Auto-Renumber"),
                    help: L("删除带编号标注后自动顺延补齐序号。", "Closes numbering gaps after deleting a numbered item.")
                ) {
                    SettingsToggle(isOn: screenshotRenumberBinding)
                }

                SettingsDivider()

                SettingsRow(title: L("荧光笔默认模式", "Highlighter Mode")) {
                    Picker(L("荧光笔默认模式", "Highlighter Mode"), selection: screenshotHighlighterStyleBinding) {
                        ForEach(ScreenshotHighlighterStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .settingsMenuPicker()
                }

                SettingsDivider()

                SettingsRow(title: L("橡皮擦默认模式", "Eraser Mode")) {
                    Picker(L("橡皮擦默认模式", "Eraser Mode"), selection: screenshotEraserModeBinding) {
                        ForEach(ScreenshotEraserMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .settingsMenuPicker()
                }

                SettingsDivider()

                SettingsRow(
                    title: L("HDR 显示器色彩校准", "HDR Color Calibration"),
                    help: L("画面里有 HDR 视频或照片时平滑压缩高光，避免过曝，整张图会略暗；其他画面按原始像素截取。", "Compresses highlights when HDR video or photos are on screen, slightly darkening the shot; other screens are captured pixel-exact.")
                ) {
                    SettingsToggle(isOn: hdrToneMappingEnabledBinding)
                }
            }

            SettingsGroup(title: L("贴图与记忆", "Pins & Memory")) {
                SettingsRow(
                    title: L("记住最近截图", "Remember Recent Captures"),
                    detail: L("保留最近 5 次截图与标注", "Keeps last 5 captures and annotations")
                ) {
                    SettingsToggle(isOn: rememberScreenshotScreenBinding)
                }

                SettingsDivider()

                SettingsRow(title: L("启动时恢复贴图", "Restore Pins on Launch")) {
                    SettingsToggle(isOn: restorePinsOnLaunchBinding)
                }
            }
        }
        .sheet(isPresented: $isToolbarCustomizationSheetPresented) {
            screenshotToolbarCustomizationSheet
        }
    }

    private var screenshotToolbarAndPresetSummaryGroup: some View {
        let config = appState.settings.screenshotToolbar
        let allItems = ScreenshotToolbarConfiguration.ToolbarGroup.allCases.flatMap { config.orderedItems(in: $0) }
        let visibleCount = allItems.filter { config.isVisible($0) }.count

        return SettingsGroup(title: L("工具栏与预设", "Toolbar & Presets")) {
            SettingsRow(
                title: L("自定义截图工具栏", "Customize Screenshot Toolbar"),
                detail: L(
                    "已显示 \(visibleCount) / \(allItems.count) 个按钮 · 隐藏项可在工具栏「⋯」中访问",
                    "\(visibleCount) of \(allItems.count) buttons shown · hidden items remain in “⋯”"
                ),
                isHighlighted: highlightedTargetID == "screenshot_toolbar_custom"
            ) {
                HStack(spacing: 8) {
                    if config != .default {
                        Button(L("恢复默认", "Reset")) {
                            appState.updateSettings {
                                $0.screenshotToolbar = .default
                            }
                        }
                        .settingsActionButton()
                    }
                    Button(L("自定义…", "Customize…")) {
                        isToolbarCustomizationSheetPresented = true
                    }
                    .settingsActionButton()
                }
            }
            .id("screenshot_toolbar_custom")

            SettingsDivider()

            SettingsRow(
                title: L("快速截图预设", "Quick Capture Presets"),
                detail: screenshotQuickPresets.isEmpty
                    ? L("未配置预设 · 可为常用截图输出绑定一键快捷键", "No presets yet · bind global shortcuts for one-step capture outputs")
                    : L("已配置 \(screenshotQuickPresets.count) 个快速预设", "\(screenshotQuickPresets.count) presets configured")
            ) {
                Button(L("前往管理 →", "Manage →")) {
                    navigateTo(section: .quickActions, highlightID: "screenshot_quick_presets")
                }
                .settingsActionButton()
            }
        }
    }

    private var screenshotToolbarCustomizationSheet: some View {
        let config = appState.settings.screenshotToolbar
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("自定义截图工具栏", "Customize Screenshot Toolbar"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PanelDesign.textPrimary)
                    Text(L("隐藏的项目仍可从工具栏右侧「⋯」快速访问；关闭「取消」可避免误点，右键或按 Esc 仍可退出。", "Hidden items remain in the “⋯” menu. Hiding Cancel avoids misclicks; right-click or Esc cancels anytime."))
                        .font(.system(size: 11.5))
                        .foregroundStyle(PanelDesign.textMuted)
                }
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.55))
                .frame(height: 0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(ScreenshotToolbarConfiguration.ToolbarGroup.allCases) { group in
                        let items = config.orderedItems(in: group)
                        let visibleInGroup = config.visibleItems(in: group)
                        SettingsGroup(title: group.title) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                let isVisible = config.isVisible(item)
                                if index > 0 {
                                    SettingsDivider()
                                }
                                HStack(spacing: 10) {
                                    Image(appSymbol: item.systemImage)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(isVisible ? PanelDesign.textPrimary : PanelDesign.textMuted)
                                        .frame(width: 20)

                                    Text(item.displayTitle)
                                        .font(PanelDesign.bodyFont)
                                        .foregroundStyle(isVisible ? PanelDesign.textPrimary : PanelDesign.textMuted)

                                    Spacer()

                                    if isVisible, !item.isTailAction,
                                       let visibleIndex = visibleInGroup.firstIndex(of: item) {
                                        HStack(spacing: 4) {
                                            Button {
                                                appState.updateSettings {
                                                    $0.screenshotToolbar.move(item, by: -1)
                                                }
                                            } label: {
                                                Image(appSymbol: "chevron.up")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .frame(width: 22, height: 22)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(visibleIndex == 0)
                                            .opacity(visibleIndex == 0 ? 0.3 : 0.85)
                                            .help(L("左移", "Move Earlier"))

                                            Button {
                                                appState.updateSettings {
                                                    $0.screenshotToolbar.move(item, by: 1)
                                                }
                                            } label: {
                                                Image(appSymbol: "chevron.down")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .frame(width: 22, height: 22)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(visibleIndex >= visibleInGroup.count - 1)
                                            .opacity(visibleIndex >= visibleInGroup.count - 1 ? 0.3 : 0.85)
                                            .help(L("右移", "Move Later"))
                                        }
                                    }

                                    if item.isRequired {
                                        Image(appSymbol: "lock")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(PanelDesign.textDim)
                                            .help(L("核心按钮不可隐藏", "Required action"))
                                    }

                                    SettingsToggle(
                                        isOn: Binding(
                                            get: { isVisible },
                                            set: { next in
                                                appState.updateSettings {
                                                    $0.screenshotToolbar.setVisible(item, next)
                                                }
                                            }
                                        )
                                    )
                                    .disabled(item.isRequired)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                            }
                        }
                    }
                }
                .padding(20)
            }

            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.55))
                .frame(height: 0.5)

            HStack {
                Button(L("恢复默认", "Reset Defaults")) {
                    appState.updateSettings {
                        $0.screenshotToolbar = .default
                    }
                }
                .settingsActionButton()
                .disabled(config == .default)

                Spacer()

                Button(L("完成", "Done")) {
                    isToolbarCustomizationSheetPresented = false
                }
                .settingsActionButton(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 520, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    var screenshotQuickPresetsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            SettingsGroupHeader(
                title: L("快速截图预设", "Quick Capture Presets"),
                help: L(
                    "为常用动作绑定独立全局快捷键，框选后跳过标注直接输出；按住 ⌥ 松开可回退标注。",
                    "Bind global shortcuts to skip annotation and run actions directly; hold ⌥ on release to annotate."
                )
            ) {
                Button {
                    var next = draftAssignmentSet
                    let nextNumber = next.screenshotQuickPresets.count + 1
                    next.screenshotQuickPresets.append(
                        ScreenshotQuickPreset(
                            name: L("快速预设 \(nextNumber)", "Preset \(nextNumber)"),
                            action: .copy,
                            applyStyle: true
                        )
                    )
                    applyDraftHotKeys(next)
                } label: {
                    Label(L("添加预设", "Add Preset"), appSymbol: "plus")
                }
                .settingsActionButton()
            }

            SettingsGroup {
                if screenshotQuickPresets.isEmpty {
                    Text(L("暂无预设", "No presets yet"))
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                } else {
                    ForEach(Array(screenshotQuickPresets.enumerated()), id: \.element.id) { index, preset in
                        if index > 0 {
                            SettingsDivider()
                        }
                        screenshotQuickPresetRow(preset)
                    }
                }
            }
        }
    }

    private func screenshotQuickPresetRow(_ preset: ScreenshotQuickPreset) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField(
                    L("预设名称", "Preset Name"),
                    text: presetNameBinding(for: preset.id)
                )
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 100, maxWidth: 160)

                Picker("", selection: presetActionBinding(for: preset.id)) {
                    ForEach(ScreenshotQuickPresetAction.allCases) { action in
                        Text(action.title).tag(action)
                    }
                }
                .labelsHidden()
                .settingsMenuPicker()

                Toggle(isOn: presetApplyStyleBinding(for: preset.id)) {
                    Text(L("样式", "Style"))
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textSecondary)
                }
                .toggleStyle(.checkbox)
                .help(L("应用圆角、间距和阴影样式（贴图仅圆角）", "Apply corner radius, padding, and shadow style"))

                Spacer(minLength: 4)

                ShortcutRecorderView(hotKey: assignmentBinding(for: .screenshotQuickPreset(preset.id)))
                    .frame(width: 140, height: 26)

                Button {
                    var next = draftAssignmentSet
                    next.screenshotQuickPresets.removeAll { $0.id == preset.id }
                    applyDraftHotKeys(next)
                } label: {
                    Image(appSymbol: "trash")
                }
                .buttonStyle(IconOnlyButtonStyle())
                .help(L("删除预设", "Delete Preset"))
                .accessibilityLabel(L("删除预设：\(preset.displayTitle)", "Delete Preset: \(preset.displayTitle)"))
            }

            if preset.action == .save {
                HStack(spacing: 8) {
                    Text(L("保存目录：", "Folder:"))
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textMuted)
                    Text(
                        preset.saveDirectoryPath?.isEmpty == false
                            ? preset.saveDirectoryPath!
                            : L("跟随默认导出目录", "Default export directory")
                    )
                    .font(PanelDesign.captionFont)
                    .foregroundStyle(PanelDesign.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    Spacer(minLength: 4)
                    if preset.saveDirectoryPath?.isEmpty == false {
                        Button(L("恢复默认", "Reset")) {
                            updatePreset(id: preset.id) { $0.saveDirectoryPath = nil }
                        }
                        .settingsActionButton()
                    }
                    Button {
                        choosePresetSaveDirectory(for: preset.id, currentPath: preset.saveDirectoryPath)
                    } label: {
                        Label(L("选择…", "Choose…"), appSymbol: "folder")
                    }
                    .settingsActionButton()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func presetNameBinding(for id: UUID) -> Binding<String> {
        Binding {
            screenshotQuickPresets.first { $0.id == id }?.name ?? ""
        } set: { value in
            updatePreset(id: id) { $0.name = value }
        }
    }

    private func presetActionBinding(for id: UUID) -> Binding<ScreenshotQuickPresetAction> {
        Binding {
            screenshotQuickPresets.first { $0.id == id }?.action ?? .copy
        } set: { value in
            updatePreset(id: id) { $0.action = value }
        }
    }

    private func presetApplyStyleBinding(for id: UUID) -> Binding<Bool> {
        Binding {
            screenshotQuickPresets.first { $0.id == id }?.applyStyle ?? true
        } set: { value in
            updatePreset(id: id) { $0.applyStyle = value }
        }
    }

    private func updatePreset(id: UUID, _ mutate: (inout ScreenshotQuickPreset) -> Void) {
        var next = draftAssignmentSet
        guard let index = next.screenshotQuickPresets.firstIndex(where: { $0.id == id }) else { return }
        mutate(&next.screenshotQuickPresets[index])
        applyDraftHotKeys(next)
    }

    private func choosePresetSaveDirectory(for id: UUID, currentPath: String?) {
        chooseDirectory(
            message: L("选择该预设截图的默认保存目录", "Choose save directory for this screenshot preset"),
            initialDirectory: ClipboardRecordExport.resolvedDirectory(
                configuredPath: currentPath ?? appState.settings.exportDirectoryPath
            )
        ) { path in
            updatePreset(id: id) { $0.saveDirectoryPath = path }
        }
    }

    private var selectionSnapEnabledBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.selectionSnapEnabled
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.selectionSnapEnabled = value
            }
        }
    }

    private var postSelectionActionBinding: Binding<ScreenshotPostSelectionAction> {
        Binding {
            appState.settings.screenshotStyle.postSelectionAction
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.postSelectionAction = value
            }
        }
    }

    private var screenshotHighlighterStyleBinding: Binding<ScreenshotHighlighterStyle> {
        Binding {
            appState.settings.screenshotStyle.highlighterStyle
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.highlighterStyle = value
            }
        }
    }

    private var screenshotEraserModeBinding: Binding<ScreenshotEraserMode> {
        Binding {
            appState.settings.screenshotStyle.eraserMode
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.eraserMode = value
            }
        }
    }

    private var screenshotCornerBinding: Binding<Int> {
        Binding {
            Int(appState.settings.screenshotStyle.cornerRadius.rounded())
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.cornerRadius = Double(value)
            }
        }
    }

    private var screenshotPaddingBinding: Binding<Int> {
        Binding {
            Int(appState.settings.screenshotStyle.contentPadding.rounded())
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.contentPadding = Double(value)
            }
        }
    }

    private var screenshotShadowBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.shadowEnabled
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.shadowEnabled = value
            }
        }
    }

    private var screenshotCanvasBackgroundBinding: Binding<ScreenshotCanvasBackground> {
        Binding {
            appState.settings.screenshotStyle.canvasBackground
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.canvasBackground = value
            }
        }
    }

    private var showPostCaptureThumbnailBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.showPostCaptureThumbnail
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.showPostCaptureThumbnail = value
            }
        }
    }

    private var screenshotElementSnapDelayBinding: Binding<Double> {
        Binding {
            Double(ScreenshotStyle.clampedElementSnapDelayMilliseconds(
                appState.settings.screenshotStyle.elementSnapDelayMilliseconds
            ))
        } set: { value in
            let snapped = ScreenshotStyle.clampedElementSnapDelayMilliseconds(Int(value.rounded()))
            appState.updateSettings {
                $0.screenshotStyle.elementSnapDelayMilliseconds = snapped
            }
        }
    }

    private var screenshotRememberToolBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.rememberLastAnnotationTool
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.rememberLastAnnotationTool = value
            }
        }
    }

    private var screenshotDefaultToolBinding: Binding<ScreenshotAnnotationKind> {
        Binding {
            appState.settings.screenshotStyle.defaultAnnotationTool
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.defaultAnnotationTool = value
            }
        }
    }

    private var screenshotRenumberBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.renumberNumberedTextOnDelete
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.renumberNumberedTextOnDelete = value
            }
        }
    }

    private var rememberScreenshotScreenBinding: Binding<Bool> {
        Binding {
            appState.settings.rememberScreenshotScreen
        } set: { value in
            appState.setRememberScreenshotScreen(value)
        }
    }

    private var restorePinsOnLaunchBinding: Binding<Bool> {
        Binding {
            appState.settings.restorePinsOnLaunch
        } set: { value in
            appState.updateSettings {
                $0.restorePinsOnLaunch = value
            }
        }
    }

    private var hdrToneMappingEnabledBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.hdrToneMappingEnabled
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.hdrToneMappingEnabled = value
            }
        }
    }

    private var captureOccludedWindowsBinding: Binding<Bool> {
        Binding {
            appState.settings.screenshotStyle.captureOccludedWindows
        } set: { value in
            appState.updateSettings {
                $0.screenshotStyle.captureOccludedWindows = value
            }
        }
    }
}
