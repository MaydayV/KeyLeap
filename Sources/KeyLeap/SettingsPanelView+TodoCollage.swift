import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    var todoAndCollageSettings: some View {
        let hasTodosTab = appState.settings.historyTabs.containsTodos

        return VStack(alignment: .leading, spacing: 20) {
            if let hotKeyMessage = appState.hotKeyMessage {
                shortcutFeedbackBanner(hotKeyMessage)
            }

            SettingsGroup(title: L("待办边缘贴片", "Todo Edge Dock")) {
                SettingsRow(
                    title: L("显示屏幕边缘贴片", "Show Screen-Edge Tab"),
                    detail: L("在屏边常驻像素微光贴片；悬停、点击或直接拖入文字/链接/文件即可创建待办，按住贴片可上下拖动调高度", "Keep a minimalist pixel shimmer tab on the screen edge; hover, click, or drag text, links, or files onto it to add todos, and drag vertically to adjust height")
                ) {
                    Toggle("", isOn: Binding(
                        get: { appState.settings.todoEdgeDockEnabled },
                        set: { enabled in
                            appState.updateSettings { $0.todoEdgeDockEnabled = enabled }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("停靠位置", "Dock Position"),
                    detail: L("默认停靠右侧边缘，与顶部灵动岛和底部剪贴板互不冲突；也可切换左侧或顶部灵动岛", "Defaults to the right screen edge so it stays clear of top menu bar islands and the bottom clipboard bar")
                ) {
                    SettingsSegmentedPicker(
                        selection: todoPanelPlacementBinding,
                        options: [
                            .init(value: .right, title: L("右侧", "Right"), systemImage: "rectangle.rightthird.inset.filled"),
                            .init(value: .left, title: L("左侧", "Left"), systemImage: "rectangle.leftthird.inset.filled"),
                            .init(value: .top, title: L("顶部", "Top"), systemImage: "rectangle.topthird.inset.filled")
                        ]
                    )
                }

                SettingsDivider()

                SettingsRow(
                    title: L("待办打开方式", "Open Todos In"),
                    detail: hasTodosTab
                        ? L("按下待办快捷键时展开边缘贴片或打开历史面板内的待办标签", "Choose whether the Todos shortcut expands the edge dock or opens the History Todos tab")
                        : L("「待办」标签当前已在「剪贴板 › 历史面板标签栏」隐藏，将固定展开边缘贴片", "Todos tab is hidden in Clipboard › History Tabs; opens the edge dock"),
                    isEnabled: hasTodosTab,
                    isHighlighted: highlightedTargetID == "open_todo_in_history"
                ) {
                    SettingsSegmentedPicker(
                        selection: Binding(
                            get: { appState.settings.openTodoInHistoryPanel && hasTodosTab },
                            set: { openInHistory in
                                appState.updateSettings {
                                    $0.openTodoInHistoryPanel = openInHistory
                                    $0.normalizeHistoryTabs()
                                }
                            }
                        ),
                        options: [
                            .init(value: false, title: L("边缘贴片", "Edge Dock")),
                            .init(value: true, title: L("历史标签", "History Tab"))
                        ]
                    )
                    .disabled(!hasTodosTab)
                }
                .id("open_todo_in_history")

                SettingsDivider()

                SettingsRow(title: L("待办全局快捷键", "Todos Shortcut")) {
                    ShortcutRecorderView(hotKey: assignmentBinding(for: .todo))
                        .frame(width: 132, height: 26)
                }
            }

            SettingsGroup(title: L("拼图工作台", "Collage Studio")) {
                SettingsRow(title: L("拼图工作台快捷键", "Collage Shortcut")) {
                    ShortcutRecorderView(hotKey: assignmentBinding(for: .collage))
                        .frame(width: 132, height: 26)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("拼图与图片保存位置", "Collage & Image Save Location"),
                    detail: exportDirectoryDetail
                ) {
                    Button(L("前往「截图与贴图」修改 →", "Edit in Screenshot →")) {
                        navigateTo(section: .screenshot, highlightID: "image_export_dir")
                    }
                    .settingsActionButton()
                }
            }
        }
    }
}
