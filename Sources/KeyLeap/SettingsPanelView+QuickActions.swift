import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    private static let quickActionRecorderWidth: CGFloat = 132

    var quickActionsSettings: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let hotKeyMessage = appState.hotKeyMessage {
                shortcutFeedbackBanner(hotKeyMessage)
            }

            clipboardQuickActionsGroup
                .id("quick_actions")

            screenshotQuickPresetsSection
                .id("screenshot_quick_presets")
        }
    }

    private var clipboardQuickActionsGroup: some View {
        VStack(alignment: .leading, spacing: 7) {
            SettingsGroupHeader(
                title: L("剪贴板快速操作", "Clipboard Quick Actions"),
                help: L(
                    "全局可用；文本含链接，按历史顺序取第 1–5 项（收藏按最近收藏），下载存至「截图与贴图 › 保存与导出」中的默认目录。",
                    "Global; Text includes links. Picks #1–5 from history (Favorites by newest). Downloads save to the folder configured in Screenshot & Pins."
                )
            ) {
                Button {
                    var next = draftAssignmentSet
                    next.quickActions.append(QuickActionBinding())
                    applyDraftHotKeys(next)
                } label: {
                    Label(L("添加规则", "Add Rule"), appSymbol: "plus")
                }
                .settingsActionButton()
            }

            SettingsGroup {
                if !quickActions.isEmpty {
                    quickActionHeaderRow
                }
                ForEach(Array(quickActions.enumerated()), id: \.element.id) { index, binding in
                    if index > 0 {
                        SettingsDivider()
                    }
                    quickActionRow(binding)
                }
                if quickActions.isEmpty {
                    Text(L("暂无规则，点击右上角添加。", "No rules yet. Click Add Rule to create one."))
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
        }
    }

    private var quickActionHeaderRow: some View {
        HStack(spacing: 8) {
            Text(L("动作 · 来源 · 序号", "Action · Source · Position"))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(L("快捷键", "Shortcut"))
                .frame(width: Self.quickActionRecorderWidth, alignment: .leading)
            Color.clear
                .frame(width: PanelDesign.toolbarIconSize, height: 1)
        }
        .font(PanelDesign.captionFont)
        .foregroundStyle(PanelDesign.textMuted)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func quickActionRow(_ binding: QuickActionBinding) -> some View {
        HStack(spacing: 8) {
            SettingsMenuChip(segments: [
                quickActionSegment(
                    binding, label: L("动作", "Action"), keyPath: \.action,
                    values: QuickAction.allCases, title: \.title
                ),
                quickActionSegment(
                    binding, label: L("来源", "Source"), keyPath: \.source,
                    values: QuickActionSource.allCases, title: \.title
                ),
                quickActionSegment(
                    binding, label: L("序号", "Position"), keyPath: \.position,
                    values: Array(1...5), title: { L("第 \($0) 项", "#\($0)") }
                )
            ])
            .frame(maxWidth: .infinity)

            ShortcutRecorderView(hotKey: assignmentBinding(for: .quickAction(binding.id)))
                .frame(width: Self.quickActionRecorderWidth, height: 26)

            Button {
                var next = draftAssignmentSet
                next.quickActions.removeAll { $0.id == binding.id }
                applyDraftHotKeys(next)
            } label: {
                Image(appSymbol: "trash")
            }
            .buttonStyle(IconOnlyButtonStyle())
            .help(L("删除规则", "Delete Rule"))
            .accessibilityLabel(L("删除规则：\(binding.title)", "Delete Rule: \(binding.title)"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func quickActionSegment<Value: Hashable>(
        _ binding: QuickActionBinding,
        label: String,
        keyPath: WritableKeyPath<QuickActionBinding, Value>,
        values: [Value],
        title: (Value) -> String
    ) -> SettingsMenuChip.Segment {
        let selection = quickActionBinding(for: binding.id, keyPath: keyPath, fallback: binding[keyPath: keyPath])
        let current = selection.wrappedValue
        return SettingsMenuChip.Segment(
            id: label,
            label: label,
            title: title(current),
            options: values.map { value in
                SettingsMenuChip.Option(
                    id: title(value),
                    title: title(value),
                    isSelected: value == current,
                    select: { selection.wrappedValue = value }
                )
            }
        )
    }

    private func quickActionBinding<Value>(
        for id: UUID,
        keyPath: WritableKeyPath<QuickActionBinding, Value>,
        fallback: Value
    ) -> Binding<Value> {
        Binding {
            quickActions.first { $0.id == id }?[keyPath: keyPath] ?? fallback
        } set: { value in
            var next = draftAssignmentSet
            guard let index = next.quickActions.firstIndex(where: { $0.id == id }) else { return }
            next.quickActions[index][keyPath: keyPath] = value
            applyDraftHotKeys(next)
        }
    }
}
