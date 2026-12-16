import AppKit
import KeyLeapCore
import SwiftUI

struct HistoryPanelView: View {
    @ObservedObject var appState: AppState
    var onPaste: (ClipboardRecord, Bool) -> Void
    var onPasteDerived: (ClipboardRecord, Bool) -> Void
    var onViewTodos: () -> Void
    var onOpenCollage: () -> Void
    /// 打开设置。没有菜单栏图标的用户只能从这里进入设置。
    var onOpenSettings: () -> Void
    var onClose: () -> Void
    var onAutoHideSuspensionChange: (Bool) -> Void

    @ObservedObject private var theme = PanelThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isPanelVisible) private var isPanelVisible

    @StateObject private var model: HistoryPanelViewModel
    @State private var isRailSuspended = false
    @State private var idleReclaimTask: Task<Void, Never>?
    @State private var isSearchExpanded = false

    init(
        appState: AppState,
        onPaste: @escaping (ClipboardRecord, Bool) -> Void,
        onPasteDerived: @escaping (ClipboardRecord, Bool) -> Void,
        onViewTodos: @escaping () -> Void,
        onOpenCollage: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void = {},
        onClose: @escaping () -> Void,
        onAutoHideSuspensionChange: @escaping (Bool) -> Void
    ) {
        self.appState = appState
        self.onPaste = onPaste
        self.onPasteDerived = onPasteDerived
        self.onViewTodos = onViewTodos
        self.onOpenCollage = onOpenCollage
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose
        self.onAutoHideSuspensionChange = onAutoHideSuspensionChange
        _model = StateObject(wrappedValue: HistoryPanelViewModel(
            appState: appState,
            onPaste: onPaste,
            onPasteDerived: onPasteDerived,
            onViewTodos: onViewTodos,
            onClose: onClose,
            onAutoHideSuspensionChange: onAutoHideSuspensionChange
        ))
    }

    var body: some View {
        let _ = theme.revision
        panelDisappearance
    }

    // MARK: - body 分段
    //
    // 这个 body 原先是一个表达式里串联的三十多个修饰符。Swift 6.2 的约束求解器在这种
    // 规模下会报 `unable to type-check this expression in reasonable time`，因此按语义
    // 切成若干段（每段不超过十个修饰符）。修饰符的应用顺序与拆分前逐条一致，渲染结果不变。

    /// 收尾：调试注入与视图消失清理。
    private var panelDisappearance: some View {
        panelDataChanges
            #if KEYLEAP_DEBUG_TOOLS
            .onReceive(appState.debugUIControl.$historyCommand, perform: handleDebugHistoryCommand)
            .debugAutomationIdentifier(AccessibilityIdentifiers.historyPanel)
            #endif
            .onDisappear {
                model.cancelPendingSearch()
                model.commitPendingUndoDelete()
                onAutoHideSuspensionChange(false)
            }
    }

    /// 数据变更：删除确认、资料换代与自动收起挂起。
    private var panelDataChanges: some View {
        panelSelectionChanges
            .onChange(of: model.deleteConfirmation != nil) {
                updateAutoHideSuspension()
            }
            .onChange(of: appState.records) {
                model.rebuildDisplayedRecords(isPanelVisible: isPanelVisible)
                if isPanelVisible {
                    model.ensureValidSelection()
                }
            }
            .onChange(of: appState.todos) { model.sourceDataChanged(isPanelVisible: isPanelVisible) }
            .onChange(of: appState.qrCodes) { model.sourceDataChanged(isPanelVisible: isPanelVisible) }
            .onChange(of: appState.historyRevision) {
                if isPanelVisible {
                    model.reloadFolderMembers()
                } else {
                    model.deferFolderReload()
                }
            }
            .onChange(of: model.searchFocusRequestID) {
                isSearchExpanded = true
            }
            .onChange(of: model.openFolderID) { updateAutoHideSuspension() }
            .onChange(of: model.quickLookItem) { updateAutoHideSuspension() }
            .onChange(of: isPanelVisible) {
                // 面板收起时网格气泡跟着关掉，不留在屏幕上；打开时立即同步延迟的更新。
                if isPanelVisible {
                    idleReclaimTask?.cancel()
                    idleReclaimTask = nil
                    isRailSuspended = false
                    if model.searchText.isEmpty {
                        isSearchExpanded = false
                        model.isSearchFocused = false
                    }
                    model.flushDeferredUpdatesIfNeeded()
                } else {
                    model.closeFolder()
                    model.quickLookItem = nil
                    model.commitPendingUndoDelete()
                    if model.searchText.isEmpty {
                        isSearchExpanded = false
                    }
                    model.isSearchFocused = false
                    scheduleIdleMemoryReclaim()
                }
            }
            .onDisappear {
                idleReclaimTask?.cancel()
                idleReclaimTask = nil
            }
            .onChange(of: appState.groups) {
                model.rebuildDisplayedRecords(isPanelVisible: isPanelVisible)
                if isPanelVisible {
                    model.ensureValidSelection()
                }
            }
    }

    /// 查询与选中变化：筛选、搜索、结果换代与检查器。
    private var panelSelectionChanges: some View {
        panelLifecycle
            .onChange(of: model.selectedFilter) {
                appState.rememberHistoryTab(model.selectedFilter)
                model.closeFolder()
                model.exitMultiSelect()
                model.requestDatabasePage()
            }
            .onChange(of: model.displayedItems) {
                if model.openFolderID != nil,
                   let anchorID = model.folderAnchorID,
                   !model.displayedItems.contains(where: { $0.id == anchorID }) {
                    model.closeFolder()
                }
            }
            .onChange(of: model.searchText) {
                model.scheduleSearchDebounce()
            }
            .onChange(of: model.debouncedSearchText) {
                model.requestDatabasePage()
            }
            .onChange(of: appState.loadedHistoryQuery) {
                // 结果换代整体放进一个动画事务：留下的卡片滑到新位置，增删的卡片淡入淡出。
                withAnimation(reduceMotion ? nil : PanelDesign.panelAnimation) {
                    model.resetResults()
                }
            }
            .onChange(of: model.selectedItemID) {
                // Only refresh inspector fields when the side panel is open.
                if let mode = model.inspectorMode, !mode.isGroupEditor {
                    model.resetInspectorForms()
                }
            }
            .onChange(of: model.inspectorMode) {
                // Keep the drawer alive while its date picker, menu, or text editor is active.
                updateAutoHideSuspension()
            }
    }

    /// 首屏装载、展示换代与标签页切换。
    private var panelLifecycle: some View {
        panelAnimations
            .onAppear {
                if let pendingTab = appState.consumePendingHistoryTab() {
                    model.resetForPresentation(requestedTab: pendingTab)
                } else {
                    model.rebuildDisplayedRecords()
                    model.requestDatabasePage()
                    if model.selectedItemID == nil {
                        model.selectFirstRecord()
                    }
                }
                appState.rememberHistoryTab(model.selectedFilter)
            }
            .onChange(of: appState.historyPresentationID) {
                idleReclaimTask?.cancel()
                idleReclaimTask = nil
                isRailSuspended = false
                model.resetForPresentation(requestedTab: appState.consumePendingHistoryTab())
            }
            .onChange(of: appState.historyTabRequestID) {
                if let tab = appState.consumeRequestedHistoryTab() {
                    model.applyRequestedTab(tab)
                }
            }
            .onChange(of: appState.settings.historyTabs) {
                model.syncSelectedFilterWithSettings()
            }
    }

    /// 动画事务。
    private var panelAnimations: some View {
        panelChrome
            .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: model.deleteConfirmation != nil)
            .animation(reduceMotion ? nil : PanelDesign.panelAnimation, value: model.inspectorMode)
            .animation(reduceMotion ? nil : PanelDesign.panelAnimation, value: model.feedback)
            .animation(reduceMotion ? nil : PanelDesign.panelAnimation, value: appState.clipboardFeedback)
    }

    /// 面板底色、配色、键盘事件与两层浮层（横幅、删除确认）。
    private var panelChrome: some View {
        let usesNativeGlass = PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency)
        return panelLayout
            .background {
                if usesNativeGlass {
                    PanelBackdrop(level: .base)
                        .clipShape(PanelChromeShape(role: .panel))
                } else if reduceTransparency {
                    PanelChromeShape(role: .panel)
                        .fill(Color(nsColor: .windowBackgroundColor))
                } else {
                    PanelChromeShape(role: .panel)
                        .fill(PanelDesign.isDark ? Color.black.opacity(0.14) : Color.white.opacity(0.26))
                }
            }
            .contentShape(PanelChromeShape(role: .panel))
            .overlay {
                if !usesNativeGlass {
                    PanelChromeBorder(
                        role: .panel,
                        color: Color(nsColor: .separatorColor),
                        calibrationColor: PanelDesign.accent,
                        lineWidth: 0.5
                    )
                }
            }
            .shadow(
                color: usesNativeGlass ? .clear : PanelDesign.trayShadow,
                radius: PanelDesign.trayShadowRadius,
                x: 0,
                y: 12
            )
            .appColorScheme()
            .background(KeyboardHandlingView(onKeyDown: handleKey))
            .overlay(alignment: .bottom) {
                if let clipboardFeedback = appState.clipboardFeedback {
                    clipboardFeedbackBanner(clipboardFeedback)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let feedback = model.feedback {
                    feedbackBanner(feedback)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .overlay {
                if model.deleteConfirmation != nil {
                    HistoryDeleteConfirmationScrim {
                        HistoryDeleteConfirmationDialog(
                            state: Binding(
                                get: { model.deleteConfirmation ?? HistoryDeleteConfirmation(scope: .all, scopeTitle: "") },
                                set: { next in
                                    guard model.deleteConfirmation != nil else { return }
                                    model.deleteConfirmation = next
                                }
                            ),
                            countMatching: appState.historyDeletionCount,
                            onCancel: model.cancelDeleteConfirmation,
                            onConfirm: model.performDelete
                        )
                    }
                }
            }
    }

    /// 几何布局与背景铺底。
    private var panelLayout: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                header
                    .frame(height: HistoryPanelLayout.headerHeight)
                HStack(spacing: 0) {
                    if isPanelVisible || !isRailSuspended {
                        historyRail(height: HistoryPanelLayout.bodyHeight(totalHeight: geometry.size.height))
                    } else {
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if model.inspectorMode != nil {
                        Rectangle().fill(PanelDesign.divider).frame(width: 0.5)
                        inspector
                            .frame(width: model.inspectorMode?.isGroupEditor == true ? 380 : 480)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(
                    height: HistoryPanelLayout.bodyHeight(totalHeight: geometry.size.height),
                    alignment: .top
                )
                .clipped()
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
    }

    #if KEYLEAP_DEBUG_TOOLS
    private func handleDebugHistoryCommand(_ command: DebugUIControl.HistoryCommand?) {
        guard let command else { return }
        appState.debugUIControl.consumeHistoryCommand(command)
        if command.closeFolder {
            model.closeFolder()
        }
        if let filter = command.filter {
            model.selectedFilter = filter
        }
        if let enter = command.enterMultiSelect {
            if enter {
                model.enterMultiSelect()
                if let count = command.multiSelectCount, count > 0 {
                    let records = Array(appState.records.prefix(count))
                    for rec in records {
                        if !model.multiSelection.contains(rec.id) {
                            model.multiSelection.append(rec.id)
                            model.multiSelectedRecords[rec.id] = rec
                        }
                    }
                }
            } else {
                model.exitMultiSelect()
            }
        }
        if let folderName = command.openFolderName {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000)
                if let group = appState.groups.first(where: { $0.group.name == folderName })?.group {
                    model.openFolder(group.id, anchor: .group(group.id))
                }
            }
        }
    }
    #endif

    private var header: some View {
        Group {
            if model.isMultiSelecting {
                multiSelectBar
            } else {
                standardHeaderContent
            }
        }
        .padding(.horizontal, PanelUI.headerHorizontalPadding)
        // 顶栏高度由外层固定，背景要铺满整条，否则上下会露出面板底色。
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.panelCompactToolbar, true)
        .background {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                Color.clear
            }
        }
    }

    /// 多选模式的操作条。
    private var multiSelectBar: some View {
        HStack(spacing: 12) {
            Label(L("已选 \(model.multiSelection.count) 条", "\(model.multiSelection.count) selected"), appSymbol: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)
                .lineLimit(1)

            Text(L("单击勾选，⇧ 点击连选", "Click to select, ⇧-click for range"))
                .font(.system(size: 11))
                .foregroundStyle(PanelDesign.textMuted)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                HistoryMenuPopup.show(model.addToGroupEntries(for: model.multiSelection))
            } label: {
                Label(L("收藏到", "Add to…"), appSymbol: "folder")
            }
            .settingsActionButton()
            .disabled(model.multiSelection.isEmpty)

            Button {
                model.beginNewGroupFromSelection()
            } label: {
                Label(L("新建收藏夹", "New Collection"), appSymbol: "folder.badge.plus")
            }
            .settingsActionButton()
            .disabled(model.multiSelection.isEmpty)

            Button {
                HistoryMenuPopup.show(model.pasteQueueMenuEntriesFromMultiSelection())
            } label: {
                Label(L("顺序粘贴", "Paste Queue"), appSymbol: "list.number")
            }
            .settingsActionButton()
            .disabled(model.multiSelection.isEmpty)

            Button {
                model.favoriteMultiSelection()
            } label: {
                Label(model.multiSelectionFavoritesAll ? L("收藏", "Favorite") : L("取消收藏", "Unfavorite"), appSymbol: model.multiSelectionFavoritesAll ? "star" : "star.slash")
            }
            .settingsActionButton()
            .disabled(model.multiSelection.isEmpty)

            Button(role: .destructive) {
                model.deleteMultiSelection()
            } label: {
                Label(model.isConfirmingMultiDelete ? L("确认删除 \(model.multiSelection.count) 条", "Delete \(model.multiSelection.count)") : L("删除", "Delete"), appSymbol: "trash")
                    .foregroundStyle(PanelDesign.danger)
            }
            .settingsActionButton()
            .disabled(model.multiSelection.isEmpty)

            Button(L("完成", "Done")) {
                model.exitMultiSelect()
            }
            .settingsActionButton(prominent: true)
            .help(L("退出多选（Esc）", "Exit multi-select (Esc)"))
        }
    }

    private var standardHeaderContent: some View {
        let showsSearchField = isSearchExpanded || model.isSearchFocused || !model.searchText.isEmpty
        return HStack(spacing: 8) {
            // Must be a concrete HStack (never an empty `Group`) so `.frame(maxWidth: .infinity)`
            // always claims equal width opposite the right trailing controls, keeping the center bar dead-center.
            HStack(spacing: 4) {
                if let collecting = appState.collectingGroupID.flatMap(appState.group(id:)) {
                    GroupCollectingChip(group: collecting) {
                        appState.stopCollecting()
                        model.showFeedback(.groupCollectingStopped(collecting.name))
                    }
                    .fixedSize()
                } else {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                if showsSearchField {
                    PanelSearchField(
                        placeholder: L("搜索内容或来源应用", "Search"),
                        text: $model.searchText,
                        width: 196,
                        focusRequestID: model.searchFocusRequestID,
                        onSubmit: { model.pasteSelectedRecord() },
                        onFocusChange: { focused in
                            model.isSearchFocused = focused
                            if !focused && model.searchText.isEmpty {
                                isSearchExpanded = false
                            }
                        }
                    )
                } else {
                    PanelToolbarIconButton(systemName: "magnifyingglass", helpText: L("搜索（⌘F）", "Search (⌘F)")) {
                        isSearchExpanded = true
                        model.searchFocusRequestID &+= 1
                    }
                }

                HStack(spacing: 4) {
                    ForEach(model.visibleFilters) { filter in
                        PanelFilterButton(
                            title: filter.title,
                            tint: filter.tint,
                            isSelected: model.selectedFilter == filter
                        ) {
                            model.selectedFilter = filter
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: showsSearchField)
            .layoutPriority(1)

            HStack(spacing: 4) {
                if model.selectedFilter == .image {
                    Button {
                        onOpenCollage()
                    } label: {
                        Label(L("拼图", "Collage"), appSymbol: "rectangle.grid.2x2")
                    }
                    .settingsActionButton(prominent: true)
                    .help(L("打开拼图窗口", "Open Collage Window"))
                }

                PanelToolbarIconButton(systemName: "ellipsis", helpText: L("更多操作", "More Actions")) {
                    HistoryMenuPopup.show(moreActionsMenuEntries())
                }
            }
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func moreActionsMenuEntries() -> [HistoryMenuEntry] {
        var entries: [HistoryMenuEntry] = [
            .action(L("回到最新记录", "Back to Latest"), symbol: "arrow.clockwise") {
                model.returnToLatest()
            },
            .action(
                L("多选", "Multi-Select"),
                symbol: "checkmark.circle",
                isEnabled: model.canMultiSelect && !model.displayedItems.allSatisfy { $0.record == nil }
            ) {
                model.enterMultiSelect()
            }
        ]
        if let selectedItem = model.selectedItem {
            entries.append(.separator)
            entries.append(contentsOf: model.menuEntries(for: selectedItem))
        }
        if model.selectedFilter.showsHistoryRecords {
            entries.append(.separator)
            entries.append(
                .action(
                    L("删除当前分类的记录", "Delete Items in Current Filter"),
                    symbol: "trash",
                    isDestructive: true
                ) {
                    model.requestDeleteConfirmation()
                }
            )
        }
        entries.append(.separator)
        entries.append(
            .action(L("设置…", "Settings…"), symbol: "gearshape") {
                onOpenSettings()
            }
        )
        entries.append(
            .action(L("关闭面板", "Close Panel"), symbol: "xmark") {
                onClose()
            }
        )
        return entries
    }

    private func historyRail(height: CGFloat) -> some View {
        let empty = model.selectedFilter.emptyState(isSearching: !model.searchText.isEmpty)
        return HistoryRailView(
            items: model.displayedItems,
            selectedItemID: model.selectedItemID,
            groupColors: model.displayedGroupColors,
            isMultiSelecting: model.isMultiSelecting,
            multiSelectedRecordIDs: model.isMultiSelecting ? Set(model.multiSelection) : [],
            openFolderID: model.openFolderID,
            folderAnchorID: model.folderAnchorID,
            quickLookItemID: model.quickLookItem?.id,
            resultsRevision: model.resultsRevision,
            themeRevision: theme.revision,
            reduceTransparency: reduceTransparency,
            height: height,
            emptySymbol: empty.symbol,
            emptyTitle: empty.title,
            emptyDetail: empty.detail,
            folderArrowEdge: folderArrowEdge,
            quickPastePrefix: appState.settings.quickPasteModifier.symbolPrefix,
            onActivate: { item in
                model.selectedItemID = item.id
                let modActive = model.isPlainTextModifierActive(
                    NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
                )
                model.activate(item, plainTextOnly: model.effectivePlainText(modifierActive: modActive))
            },
            onClick: { item, modifiers in
                model.handleClick(item, modifiers: modifiers)
            },
            menuEntries: { item in model.menuEntries(for: item) },
            folderPopover: {
                if let summary = model.openFolderSummary {
                    AnyView(FolderGridPopover(grid: model.folderGrid, appState: appState, summary: summary))
                } else {
                    AnyView(EmptyView())
                }
            },
            onCloseFolder: { model.closeFolder() },
            quickLookPopover: { item in
                AnyView(HistoryQuickLookView(
                    item: item,
                    onPaste: { plainTextOnly in
                        model.activate(item, plainTextOnly: plainTextOnly)
                    },
                    onClose: { model.quickLookItem = nil }
                ))
            },
            onCloseQuickLook: { model.quickLookItem = nil },
            onLoadMore: { Task { await appState.loadMoreHistoryPage() } }
        )
        .equatable()
    }

    /// 转换浮层、删除确认、收藏夹网格打开期间不自动收起面板：
    /// 网格气泡是单独的窗口，它拿到焦点时面板会失去焦点。
    private func updateAutoHideSuspension() {
        onAutoHideSuspensionChange(
            model.inspectorMode != nil
                || model.deleteConfirmation != nil
                || model.openFolderID != nil
                || model.quickLookItem != nil
        )
    }

    private func scheduleIdleMemoryReclaim() {
        idleReclaimTask?.cancel()
        idleReclaimTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, !isPanelVisible else { return }
            isRailSuspended = true
            model.releaseMemoryWhileHidden()
            appState.requestIdleMemoryReclaim()
        }
    }

    @ViewBuilder
    private var inspector: some View {
        if model.inspectorMode?.isGroupEditor == true {
            GroupEditorPanel(model: model)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(PanelDesign.inspectorFill)
        } else {
            HistoryInspectorPanel(model: model)
        }
    }

    private func feedbackBanner(_ feedback: HistoryFeedback) -> some View {
        PanelFeedbackBanner(
            message: feedback.message,
            systemImage: feedback.systemImage,
            tint: feedback.tint,
            actionTitle: model.feedbackActionTitle(for: feedback),
            action: model.feedbackAction(for: feedback),
            dismiss: { model.feedback = nil }
        )
    }

    private func clipboardFeedbackBanner(_ feedback: ClipboardIngestionFeedback) -> some View {
        PanelFeedbackBanner(
            message: feedback.message,
            systemImage: "exclamationmark.triangle.fill",
            tint: PanelDesign.warning,
            dismiss: { appState.dismissClipboardFeedback(id: feedback.id) }
        )
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        model.handlePanelKey(event)
    }

    private var folderArrowEdge: Edge {
        appState.settings.historyPanelPlacement.edge == .top ? .bottom : .top
    }
}

private struct HistoryRailView: View, Equatable {
    let items: [HistoryPanelItem]
    let selectedItemID: HistoryPanelItemID?
    let groupColors: [UUID: [Int]]
    let isMultiSelecting: Bool
    let multiSelectedRecordIDs: Set<UUID>
    let openFolderID: UUID?
    let folderAnchorID: HistoryPanelItemID?
    let quickLookItemID: HistoryPanelItemID?
    let resultsRevision: Int
    let themeRevision: UInt
    let reduceTransparency: Bool
    let height: CGFloat
    let emptySymbol: String
    let emptyTitle: String
    let emptyDetail: String
    let folderArrowEdge: Edge
    let quickPastePrefix: String?
    let onActivate: (HistoryPanelItem) -> Void
    let onClick: (HistoryPanelItem, NSEvent.ModifierFlags) -> Void
    let menuEntries: (HistoryPanelItem) -> [HistoryMenuEntry]
    let folderPopover: () -> AnyView
    let onCloseFolder: () -> Void
    let quickLookPopover: (HistoryPanelItem) -> AnyView
    let onCloseQuickLook: () -> Void
    let onLoadMore: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated static func == (lhs: HistoryRailView, rhs: HistoryRailView) -> Bool {
        lhs.selectedItemID == rhs.selectedItemID
            && lhs.groupColors == rhs.groupColors
            && lhs.isMultiSelecting == rhs.isMultiSelecting
            && lhs.multiSelectedRecordIDs == rhs.multiSelectedRecordIDs
            && lhs.openFolderID == rhs.openFolderID
            && lhs.folderAnchorID == rhs.folderAnchorID
            && lhs.quickLookItemID == rhs.quickLookItemID
            && lhs.resultsRevision == rhs.resultsRevision
            && lhs.themeRevision == rhs.themeRevision
            && lhs.reduceTransparency == rhs.reduceTransparency
            && lhs.height == rhs.height
            && lhs.emptySymbol == rhs.emptySymbol
            && lhs.emptyTitle == rhs.emptyTitle
            && lhs.emptyDetail == rhs.emptyDetail
            && lhs.folderArrowEdge == rhs.folderArrowEdge
            && lhs.quickPastePrefix == rhs.quickPastePrefix
            && lhs.items == rhs.items
    }

    var body: some View {
        if items.isEmpty {
            PanelEmptyState(
                systemName: emptySymbol,
                title: emptyTitle,
                detail: emptyDetail,
                minHeight: HistoryPanelLayout.emptyCardHeight(bodyHeight: height)
            )
            .frame(maxWidth: 420)
            .padding(.horizontal, 20)
            .padding(.vertical, HistoryPanelLayout.railVerticalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    let lastID = items.last?.id
                    let prefetchThreshold = max(0, items.count - 8)
                    LazyHStack(spacing: PanelDesign.spacingM) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            let isAnchor = openFolderID != nil && folderAnchorID == item.id
                            let isQuickLookAnchor = !isAnchor && quickLookItemID == item.id
                            let checkState: Bool? = isMultiSelecting
                                ? item.record.map { multiSelectedRecordIDs.contains($0.id) }
                                : nil
                            let shortcutIndex: Int? = (!isMultiSelecting && quickPastePrefix != nil && index < 9) ? (index + 1) : nil
                            HistoryCard(
                                item: item,
                                isSelected: selectedItemID == item.id,
                                groupColors: item.record.flatMap { groupColors[$0.id] } ?? [],
                                checkState: checkState,
                                shortcutIndex: shortcutIndex,
                                shortcutPrefix: quickPastePrefix ?? "⌘",
                                isFolderOpen: openFolderID != nil && item.groupSummary?.id == openFolderID,
                                themeRevision: themeRevision,
                                reduceTransparency: reduceTransparency
                            )
                            .equatable()
                            .frame(
                                width: HistoryPanelLayout.cardWidth,
                                height: HistoryPanelLayout.cardHeight
                            )
                            .overlay(alignment: .bottomTrailing) {
                                if !isMultiSelecting {
                                    CardMoreMenuButton {
                                        HistoryMenuPopup.show(menuEntries(item))
                                    }
                                    .padding(8)
                                }
                            }
                            .background {
                                if isAnchor {
                                    Color.clear
                                        .popover(
                                            isPresented: Binding(
                                                get: { isAnchor },
                                                set: { presented in if !presented { onCloseFolder() } }
                                            ),
                                            arrowEdge: folderArrowEdge
                                        ) {
                                            folderPopover()
                                        }
                                } else if isQuickLookAnchor {
                                    Color.clear
                                        .popover(
                                            isPresented: Binding(
                                                get: { isQuickLookAnchor },
                                                set: { presented in if !presented { onCloseQuickLook() } }
                                            ),
                                            arrowEdge: folderArrowEdge
                                        ) {
                                            quickLookPopover(item)
                                        }
                                }
                            }
                            .id(item.id)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                onActivate(item)
                            }
                            .onTapGesture {
                                // ⌘ / ⇧ 点击进入多选，读取点击这一刻的修饰键。
                                onClick(item, NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask))
                            }
                            .onDrag {
                                Self.dragItemProvider(for: item)
                            }
                            .contextMenu {
                                if !isMultiSelecting {
                                    HistoryMenuContent(entries: menuEntries(item))
                                }
                            }
                            .onAppear {
                                if (items.count >= 12 && index >= prefetchThreshold) || item.id == lastID {
                                    onLoadMore()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, HistoryPanelLayout.railVerticalPadding)
                }
                .background(Color.clear)
                .onChange(of: resultsRevision) {
                    // 新结果从头开始看；首项没变时选中不会变化，也要回到起点。
                    guard let first = items.first?.id else { return }
                    withAnimation(reduceMotion ? nil : PanelDesign.panelAnimation) {
                        proxy.scrollTo(first, anchor: .center)
                    }
                }
                .onChange(of: selectedItemID) {
                    guard let selectedItemID else { return }
                    // Keyboard nav fires this often — keep scroll cheap (no spring animation).
                    if reduceMotion {
                        proxy.scrollTo(selectedItemID, anchor: .center)
                    } else {
                        withAnimation(.easeOut(duration: 0.12)) {
                            proxy.scrollTo(selectedItemID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private static func dragItemProvider(for item: HistoryPanelItem) -> NSItemProvider {
        switch item {
        case .record(let record), .member(_, let record):
            switch record.kind {
            case .file:
                if let url = FileRecordSupport.existingURLs(for: record).first {
                    return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: url as NSURL)
                }
                return NSItemProvider(object: (record.text ?? record.preview) as NSString)
            case .image:
                if let path = record.imagePath, FileManager.default.fileExists(atPath: path) {
                    let url = URL(fileURLWithPath: path)
                    return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: url as NSURL)
                }
                return NSItemProvider()
            case .link:
                if let urlString = record.urlString, let url = URL(string: urlString) {
                    return NSItemProvider(object: url as NSURL)
                }
                return NSItemProvider(object: (record.text ?? record.preview) as NSString)
            case .text:
                return NSItemProvider(object: (record.text ?? record.preview) as NSString)
            }
        case .todo(let todo):
            return NSItemProvider(object: todo.title as NSString)
        case .qrCode(let qrCode):
            if FileManager.default.fileExists(atPath: qrCode.imagePath) {
                let url = URL(fileURLWithPath: qrCode.imagePath)
                return NSItemProvider(contentsOf: url) ?? NSItemProvider(object: qrCode.content as NSString)
            }
            return NSItemProvider(object: qrCode.content as NSString)
        case .group:
            return NSItemProvider()
        }
    }
}

private struct HistoryQuickLookView: View {
    let item: HistoryPanelItem
    let onPaste: (_ plainTextOnly: Bool) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            contentBody
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 440, height: 340)
    }

    @ViewBuilder
    private var header: some View {
        HStack(spacing: 8) {
            Image(appSymbol: headerSymbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PanelDesign.accent)
            Text(headerTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(metadataText)
                .font(.system(size: 11))
                .foregroundStyle(PanelDesign.textMuted)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        switch item {
        case .record(let record), .member(_, let record):
            switch record.kind {
            case .image:
                VStack(alignment: .leading, spacing: 8) {
                    AsyncImagePreview(path: record.imagePath, maxPixelSize: 1024) { image, didLoad in
                        if let image {
                            Image(nsImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        } else {
                            Text(didLoad ? L("图片文件不可用", "Image unavailable") : L("图片加载中…", "Loading image…"))
                                .font(.system(size: 12))
                                .foregroundStyle(PanelDesign.textMuted)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    if let ocr = record.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
                        ScrollView {
                            Text(ocr)
                                .font(.system(size: 11.5))
                                .foregroundStyle(PanelDesign.textSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 74)
                        .padding(8)
                        .background(PanelDesign.fieldFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .file:
                let urls = FileRecordSupport.existingURLs(for: record)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if urls.isEmpty {
                            Text(record.text ?? record.preview)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(PanelDesign.textSecondary)
                                .textSelection(.enabled)
                        } else {
                            ForEach(urls, id: \.path) { url in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(PanelDesign.textPrimary)
                                    Text(url.path)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(PanelDesign.textMuted)
                                        .textSelection(.enabled)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .text, .link:
                ScrollView {
                    Text(record.text ?? record.urlString ?? record.preview)
                        .font(.system(size: 12.5))
                        .foregroundStyle(PanelDesign.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(2)
                }
            }
        case .todo(let todo):
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(todo.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(PanelDesign.textPrimary)
                        .textSelection(.enabled)
                    if !todo.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(todo.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(PanelDesign.textSecondary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .qrCode(let qrCode):
            VStack(spacing: 10) {
                AsyncImagePreview(path: qrCode.imagePath, maxPixelSize: 512) { image, _ in
                    if let image {
                        Image(nsImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 160)
                            .padding(8)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                ScrollView {
                    Text(qrCode.content)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(PanelDesign.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .group:
            EmptyView()
        }
    }

    @ViewBuilder
    private var footer: some View {
        HStack(spacing: 8) {
            Button(L("关闭 (Esc)", "Close (Esc)"), action: onClose)
                .settingsActionButton()
            Spacer()
            if supportsPlainTextPaste {
                Button(L("纯文本粘贴 (⇧↩)", "Plain Text (⇧↩)")) {
                    onPaste(true)
                }
                .settingsActionButton()
            }
            Button(L("粘贴 (↩)", "Paste (↩)")) {
                onPaste(false)
            }
            .settingsActionButton(prominent: true)
        }
    }

    private var supportsPlainTextPaste: Bool {
        guard let record = item.record else { return false }
        return record.kind != .image
            || !(record.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    private var headerSymbol: String {
        switch item {
        case .record(let r), .member(_, let r):
            switch r.kind {
            case .text: "text.alignleft"
            case .link: "link"
            case .image: "photo"
            case .file: "doc"
            }
        case .todo: "checklist"
        case .qrCode: "qrcode"
        case .group: "folder"
        }
    }

    private var headerTitle: String {
        switch item {
        case .record(let r), .member(_, let r):
            r.sourceApplicationName.map { "\(r.kind.panelTitle) · \($0)" } ?? r.kind.panelTitle
        case .todo: L("待办详情", "Todo Preview")
        case .qrCode: L("二维码详情", "QR Code Preview")
        case .group(let g): g.group.name
        }
    }

    private var metadataText: String {
        switch item {
        case .record(let r), .member(_, let r):
            if r.kind == .image {
                return r.panelRelativeAge
            }
            return "\(r.panelCharacterCountText) · \(r.panelRelativeAge)"
        case .todo(let t):
            return t.createdAt.panelRelativeAge
        case .qrCode(let q):
            return q.createdAt.panelRelativeAge
        case .group(let g):
            return g.group.updatedAt.panelRelativeAge
        }
    }
}




/// 应用定位和图标读取可能触发系统服务，统一在后台串行处理。

private struct HistoryCard: View, Equatable {
    var item: HistoryPanelItem
    var isSelected: Bool
    var groupColors: [Int] = []
    /// 多选模式下的勾选状态，不在多选模式时为空。
    var checkState: Bool?
    var shortcutIndex: Int? = nil
    var shortcutPrefix: String = "⌘"
    /// 收藏夹卡片的网格是否打开。
    var isFolderOpen = false
    var themeRevision: UInt
    var reduceTransparency: Bool

    @State private var isHovering = false

    nonisolated static func == (lhs: HistoryCard, rhs: HistoryCard) -> Bool {
        lhs.isSelected == rhs.isSelected
            && lhs.groupColors == rhs.groupColors
            && lhs.checkState == rhs.checkState
            && lhs.shortcutIndex == rhs.shortcutIndex
            && lhs.shortcutPrefix == rhs.shortcutPrefix
            && lhs.isFolderOpen == rhs.isFolderOpen
            && lhs.themeRevision == rhs.themeRevision
            && lhs.reduceTransparency == rhs.reduceTransparency
            && lhs.item == rhs.item
    }

    /// When the clipboard text is a color value, tint the card with that color.
    private var colorInfo: HistoryRecordColorInfo? {
        item.colorInfo
    }

    private var isColorCard: Bool { colorInfo != nil }
    private var isHighlighted: Bool { isSelected || checkState == true }

    var body: some View {
        let _ = themeRevision
        let resolvedColorInfo = colorInfo
        let corner: CGFloat = 12
        HistoryItemCardContent(
            item: item,
            colorInfo: resolvedColorInfo,
            shortcutIndex: shortcutIndex,
            shortcutPrefix: shortcutPrefix,
            groupColors: groupColors
        )
            .environment(\.historyGroupExpanded, isFolderOpen)
            .overlay(alignment: .topTrailing) {
                if let checkState {
                    MultiSelectCheckmark(isChecked: checkState)
                        .padding(8)
                }
            }
            .background(cardBackground(colorInfo: resolvedColorInfo))
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(
                        borderColor(colorInfo: resolvedColorInfo),
                        lineWidth: isHighlighted ? 2 : 0.5
                    )
            )
            .shadow(
                color: PanelDesign.cardShadow(isSelected: isHighlighted),
                radius: isHighlighted ? 10 : 5,
                x: 0,
                y: isHighlighted ? 4 : 2
            )
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityHint(item.accessibilityHint)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func cardBackground(colorInfo _: HistoryRecordColorInfo?) -> some View {
        PanelSurfaceFill(
            role: .card,
            color: PanelDesign.cardFill,
            glassLayer: .content
        )
    }

    private func borderColor(colorInfo _: HistoryRecordColorInfo?) -> Color {
        if isHighlighted {
            return Color.accentColor
        }
        if let summary = item.groupSummary {
            return ClipboardGroupColors.color(summary.group.colorIndex).opacity(isHovering ? 0.8 : 0.5)
        }
        return isHovering ? Color.primary.opacity(0.24) : Color(nsColor: .separatorColor)
    }
}

private struct CardMoreMenuButton: View {
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "ellipsis")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)
                .frame(width: 20, height: 20)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle()
                        .fill(isHovered ? Color.primary.opacity(0.08) : Color.clear)
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(L("更多操作", "More Actions"))
        .accessibilityLabel(L("更多操作", "More Actions"))
    }
}

private struct MultiSelectCheckmark: View {
    var isChecked: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isChecked ? PanelDesign.accent : PanelDesign.bgElevated.opacity(0.92))
            Circle()
                .strokeBorder(isChecked ? PanelDesign.accent : PanelDesign.textDim, lineWidth: 1.5)
            if isChecked {
                Image(appSymbol: "checkmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white)
            }
        }
        .frame(width: 20, height: 20)
        .shadow(color: Color.black.opacity(0.18), radius: 2, x: 0, y: 1)
        .accessibilityHidden(true)
    }
}
