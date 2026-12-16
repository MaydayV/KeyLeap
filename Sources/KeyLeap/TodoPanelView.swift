import AppKit
import KeyLeapCore
import SwiftUI

struct TodoPanelView: View {
    @ObservedObject var appState: AppState
    var placement: TodoPanelPlacement
    var isPinned: Bool
    var isDragTargeted: Bool
    var pendingQuickAddFocus: Bool
    var dropFeedbackToken: UInt64
    var dropFeedbackTitle: String?
    var onConsumeQuickAddFocus: () -> Void
    var onTogglePinned: (Bool) -> Void
    var onClose: () -> Void
    var onAutoHideSuspensionChange: (Bool) -> Void
    var onTodoCreated: () -> Void

    @ObservedObject private var theme = PanelThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var quickTitle = ""
    @State private var quickDueToday = false
    @State private var quickHighPriority = false
    @FocusState private var isQuickAddFocused: Bool

    @State private var searchText = ""
    @State private var isSearchExpanded = false
    @FocusState private var isSearchFocused: Bool
    @State private var activeFilter: QuickTodoFilter = .all

    @State private var selectedTodoID: UUID?
    @State private var expandedEditorID: UUID?
    @State private var isCompletedExpanded = false

    @State private var feedback: TodoFeedback?
    @State private var feedbackDismissTask: Task<Void, Never>?

    var body: some View {
        let _ = theme.revision
        let openTodos = filteredOpenTodos
        let completedTodos = filteredCompletedTodos

        VStack(spacing: 0) {
            header(openCount: allOpenTodoCount, completedCount: allCompletedTodoCount)

            if isSearchExpanded || !searchText.isEmpty {
                searchBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            quickAddBar
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            if shouldShowFilterStrip {
                filterStrip
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            Rectangle()
                .fill(PanelDesign.divider.opacity(0.75))
                .frame(height: 0.5)
                .padding(.horizontal, 12)

            todoScrollList(openTodos: openTodos, completedTodos: completedTodos)

            if !completedTodos.isEmpty {
                completedFooterDrawer(todos: completedTodos)
            }
        }
        .background(KeyboardHandlingView(onKeyDown: handleKey))
        .overlay {
            if isDragTargeted {
                dragDropOverlay
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if let feedback {
                feedbackBanner(feedback)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: isSearchExpanded)
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: expandedEditorID)
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: isCompletedExpanded)
        .animation(reduceMotion ? nil : PanelDesign.panelAnimation, value: feedback)
        .onChange(of: pendingQuickAddFocus) { _, shouldFocus in
            if shouldFocus {
                onConsumeQuickAddFocus()
                focusQuickAddSoon()
            }
        }
        .onChange(of: appState.todos) {
            validateActiveFilter()
        }
        .onChange(of: dropFeedbackToken) {
            guard let title = dropFeedbackTitle, !title.isEmpty else { return }
            showFeedback(.droppedCreated(title))
        }
        .onChange(of: hasActiveEditingInteraction) {
            onAutoHideSuspensionChange(hasActiveEditingInteraction)
        }
        .onAppear {
            validateActiveFilter()
            if pendingQuickAddFocus {
                onConsumeQuickAddFocus()
                focusQuickAddSoon()
            }
        }
        .onDisappear {
            feedbackDismissTask?.cancel()
            feedbackDismissTask = nil
            onAutoHideSuspensionChange(false)
        }
        #if KEYLEAP_DEBUG_TOOLS
        .debugAutomationIdentifier(AccessibilityIdentifiers.todoPanel)
        #endif
    }

    // MARK: - Header

    private func header(openCount: Int, completedCount: Int) -> some View {
        HStack(spacing: 8) {
            Text(L("待办", "Todos"))
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)

            if openCount > 0 {
                Text(L("\(openCount) 项", "\(openCount)"))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(PanelDesign.textMuted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(PanelDesign.bgHighlight, in: Capsule())
            } else if completedCount > 0 {
                Text(L("已清空", "All clear"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelDesign.success)
            }

            Spacer(minLength: 4)

            PanelToolbarIconButton(
                systemName: "magnifyingglass",
                helpText: L("搜索待办（⌘F）", "Search Todos (⌘F)"),
                foreground: isSearchExpanded || !searchText.isEmpty ? PanelDesign.accent : PanelDesign.textMuted
            ) {
                toggleSearch()
            }

            PanelToolbarIconButton(
                systemName: isPinned ? "pin.fill" : "pin",
                helpText: isPinned ? L("取消钉住", "Unpin") : L("钉住待办面板", "Pin Todo Panel"),
                foreground: isPinned ? PanelDesign.accent : PanelDesign.textMuted
            ) {
                onTogglePinned(!isPinned)
            }

            PanelToolbarIconButton(
                systemName: collapseChevronSymbol,
                helpText: L("收起到屏幕边缘（Esc）", "Collapse to Screen Edge (Esc)"),
                foreground: PanelDesign.textMuted,
                action: onClose
            )
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var collapseChevronSymbol: String {
        switch placement {
        case .right: "chevron.right"
        case .left: "chevron.left"
        case .top: "chevron.up"
        }
    }

    // MARK: - Search & Instant Quick-Add

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(appSymbol: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(PanelDesign.textMuted)

            TextField(L("搜索待办…", "Search todos…"), text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(PanelDesign.textPrimary)
                .focused($isSearchFocused)
                .onChange(of: isSearchFocused) { _, focused in
                    if !focused && searchText.isEmpty {
                        isSearchExpanded = false
                    }
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(appSymbol: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(PanelDesign.textMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(PanelDesign.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isSearchFocused ? PanelDesign.accent.opacity(0.6) : PanelDesign.hairline,
                    lineWidth: 0.5
                )
        )
    }

    private var quickAddBar: some View {
        HStack(spacing: 6) {
            Image(appSymbol: "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isQuickAddFocused ? PanelDesign.accent : PanelDesign.textMuted)
                .frame(width: 16)

            TextField(L("添加待办，回车创建…", "Add a todo, press Return…"), text: $quickTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(PanelDesign.textPrimary)
                .focused($isQuickAddFocused)
                .onSubmit(submitQuickTodo)

            HStack(spacing: 3) {
                quickOptionButton(
                    systemName: "calendar",
                    isActive: quickDueToday,
                    activeColor: PanelDesign.warning,
                    helpText: quickDueToday ? L("已设为今天截止", "Due today enabled") : L("设为今天截止", "Set due today")
                ) {
                    quickDueToday.toggle()
                }

                quickOptionButton(
                    systemName: quickHighPriority ? "flag.fill" : "flag",
                    isActive: quickHighPriority,
                    activeColor: PanelDesign.danger,
                    helpText: quickHighPriority ? L("已设为高优先级", "High priority enabled") : L("设为高优先级", "Set high priority")
                ) {
                    quickHighPriority.toggle()
                }

                quickOptionButton(
                    systemName: "doc.on.clipboard",
                    isActive: false,
                    activeColor: PanelDesign.accent,
                    helpText: L("从最新剪贴板创建待办", "Create todo from latest clipboard")
                ) {
                    createTodoFromClipboard()
                }

                if canSubmitQuickTitle {
                    Button(action: submitQuickTodo) {
                        Image(appSymbol: "arrow.up.circle.fill")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(PanelDesign.accent)
                    }
                    .buttonStyle(.plain)
                    .help(L("创建待办（Return）", "Create Todo (Return)"))
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(PanelDesign.isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isQuickAddFocused
                        ? PanelDesign.accent.opacity(0.68)
                        : (PanelDesign.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.09)),
                    lineWidth: isQuickAddFocused ? 1.0 : 0.5
                )
        )
    }

    private func quickOptionButton(
        systemName: String,
        isActive: Bool,
        activeColor: Color,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(appSymbol: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isActive ? activeColor : PanelDesign.textMuted)
                .frame(width: 22, height: 22)
                .background(
                    isActive ? activeColor.opacity(0.14) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    // MARK: - Adaptive Lightweight Filter Strip

    private var customCategories: [String] {
        appState.categoryPaths.filter { $0 != TodoFactory.defaultCategoryPath }
    }

    private var hasDueTodayOpenTodos: Bool {
        appState.todos.contains { !$0.isCompleted && ($0.dueState() == .today || $0.dueState() == .overdue) }
    }

    private var shouldShowFilterStrip: Bool {
        hasDueTodayOpenTodos || !customCategories.isEmpty
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                filterChip(.all, title: L("全部", "All"), tint: PanelDesign.accent)
                if hasDueTodayOpenTodos {
                    filterChip(.today, title: L("今日", "Today"), tint: PanelDesign.warning)
                }
                ForEach(customCategories, id: \.self) { category in
                    filterChip(
                        .category(category),
                        title: TodoFactory.displayCategoryPath(category),
                        tint: PanelDesign.accent
                    )
                }
            }
        }
    }

    private func filterChip(_ filter: QuickTodoFilter, title: String, tint: Color) -> some View {
        let selected = activeFilter == filter
        let foreground: Color = if selected {
            PanelDesign.isDark ? Color.white : tint
        } else {
            PanelDesign.textMuted
        }
        let background: Color = if selected {
            PanelDesign.isDark ? tint.opacity(0.84) : tint.opacity(0.14)
        } else {
            PanelDesign.bgHighlight.opacity(0.65)
        }
        return Button {
            withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                activeFilter = filter
            }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                .foregroundStyle(foreground)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(background, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Single-Column List & Collapsible Completed Section

    private func todoScrollList(openTodos: [TodoItem], completedTodos: [TodoItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if openTodos.isEmpty && completedTodos.isEmpty {
                        emptyState
                    } else {
                        if openTodos.isEmpty && !completedTodos.isEmpty {
                            allDoneBanner
                                .padding(.vertical, 12)
                        }

                        ForEach(openTodos) { todo in
                            TodoCompactRow(
                                todo: todo,
                                isSelected: selectedTodoID == todo.id,
                                isEditingInline: expandedEditorID == todo.id,
                                onToggleComplete: {
                                    toggleComplete(todo)
                                },
                                onSelectOrToggleEdit: {
                                    selectedTodoID = todo.id
                                    withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                                        expandedEditorID = expandedEditorID == todo.id ? nil : todo.id
                                    }
                                },
                                onSaveInline: { draft in
                                    if appState.updateTodo(
                                        todo,
                                        title: draft.title,
                                        detail: draft.detail,
                                        categoryPath: draft.categoryPath,
                                        externalLinkString: draft.externalLinkString,
                                        dueDate: draft.dueDate,
                                        priority: draft.priority
                                    ) {
                                        expandedEditorID = nil
                                        showFeedback(.todoUpdated)
                                    } else {
                                        showFeedback(.persistenceFailed)
                                    }
                                },
                                onCancelInline: {
                                    expandedEditorID = nil
                                },
                                onOpenLink: {
                                    openExternalLink(todo.externalLinkString)
                                },
                                onDelete: {
                                    deleteTodo(todo)
                                }
                            )
                            .id(todo.id)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .background(Color.clear)
            .onChange(of: selectedTodoID) {
                guard let selectedTodoID else { return }
                withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                    proxy.scrollTo(selectedTodoID, anchor: .center)
                }
            }
        }
    }

    private func completedFooterDrawer(todos: [TodoItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(PanelDesign.divider.opacity(0.75))
                .frame(height: 0.5)
                .padding(.horizontal, 12)

            HStack(spacing: 6) {
                Button {
                    withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                        isCompletedExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(appSymbol: isCompletedExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(PanelDesign.textMuted)
                            .frame(width: 12)
                        Text(L("已完成 (\(todos.count))", "Completed (\(todos.count))"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(PanelDesign.textMuted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    clearCompletedTodos()
                } label: {
                    Text(L("清空", "Clear"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelDesign.textMuted)
                }
                .buttonStyle(.plain)
                .help(L("清空当前筛选下的已完成待办", "Clear completed todos in current view"))
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, isCompletedExpanded ? 4 : 10)

            if isCompletedExpanded {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(todos) { todo in
                            TodoCompletedRow(
                                todo: todo,
                                onToggleComplete: { toggleComplete(todo) },
                                onDelete: { deleteTodo(todo) }
                            )
                            .id(todo.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
                .frame(maxHeight: 136)
                .transition(.opacity)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(appSymbol: searchText.isEmpty ? "checklist" : "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(PanelDesign.textMuted.opacity(0.75))
            Text(searchText.isEmpty ? L("暂无待办", "No todos yet") : L("没有匹配的待办", "No matching todos"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PanelDesign.textSecondary)
            if searchText.isEmpty {
                Text(L("在上方输入后回车即可创建，或把文字、链接、文件直接拖到屏边贴片。", "Type above and press Return, or drag text, links, or files onto the edge tab."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(PanelDesign.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private var allDoneBanner: some View {
        HStack(spacing: 6) {
            Image(appSymbol: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PanelDesign.success)
            Text(L("所有进行中待办已完成", "All active todos completed"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(PanelDesign.textMuted)
        }
        .frame(maxWidth: .infinity)
    }

    private var dragDropOverlay: some View {
        VStack(spacing: 8) {
            Image(appSymbol: "tray.and.arrow.down.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(PanelDesign.accent)
            Text(L("松手创建待办", "Drop to Create Todo"))
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(PanelDesign.textPrimary)
            Text(L("支持文字、链接与文件", "Supports text, links, and files"))
                .font(.system(size: 11.5))
                .foregroundStyle(PanelDesign.textMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(PanelDesign.bgElevated.opacity(0.88))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            PanelDesign.accent.opacity(0.65),
                            style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                        )
                )
        )
        .padding(10)
    }

    // MARK: - Derived Data

    private var allOpenTodoCount: Int {
        appState.todos.reduce(0) { $0 + ($1.isCompleted ? 0 : 1) }
    }

    private var allCompletedTodoCount: Int {
        appState.todos.count - allOpenTodoCount
    }

    private var effectiveActiveFilter: QuickTodoFilter {
        switch activeFilter {
        case .all:
            return .all
        case .today:
            return hasDueTodayOpenTodos ? .today : .all
        case .category(let path):
            return customCategories.contains(path) ? .category(path) : .all
        }
    }

    private func validateActiveFilter() {
        let resolved = effectiveActiveFilter
        if resolved != activeFilter {
            activeFilter = resolved
        }
    }

    private var filteredBaseTodos: [TodoItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date()
        let calendar = Calendar.current
        let resolvedFilter = effectiveActiveFilter

        return appState.todos.filter { todo in
            switch resolvedFilter {
            case .all:
                break
            case .today:
                let state = todo.dueState(now: now, calendar: calendar)
                guard state == .today || state == .overdue else { return false }
            case .category(let path):
                guard todo.categoryPath == path else { return false }
            }
            guard !query.isEmpty else { return true }
            return todo.title.localizedCaseInsensitiveContains(query)
                || todo.detail.localizedCaseInsensitiveContains(query)
                || TodoFactory.displayCategoryPath(todo.categoryPath).localizedCaseInsensitiveContains(query)
                || (todo.externalLinkString?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var filteredOpenTodos: [TodoItem] {
        let now = Date()
        let calendar = Calendar.current
        return filteredBaseTodos
            .filter { !$0.isCompleted }
            .sorted { lhs, rhs in
                let lDue = lhs.dueState(now: now, calendar: calendar)
                let rDue = rhs.dueState(now: now, calendar: calendar)
                let lRank = sortUrgencyRank(todo: lhs, dueState: lDue)
                let rRank = sortUrgencyRank(todo: rhs, dueState: rDue)
                if lRank != rRank { return lRank < rRank }
                if let ld = lhs.dueDate, let rd = rhs.dueDate, ld != rd {
                    return ld < rd
                }
                return lhs.createdAt > rhs.createdAt
            }
    }

    private var filteredCompletedTodos: [TodoItem] {
        filteredBaseTodos
            .filter(\.isCompleted)
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func sortUrgencyRank(todo: TodoItem, dueState: TodoDueState) -> Int {
        if dueState == .overdue { return 0 }
        if dueState == .today { return 1 }
        if todo.priority == .high { return 2 }
        if dueState == .future { return 3 }
        return 4
    }

    private var canSubmitQuickTitle: Bool {
        !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasActiveEditingInteraction: Bool {
        expandedEditorID != nil || !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Actions

    private func focusQuickAddSoon() {
        Task { @MainActor in
            await Task.yield()
            isQuickAddFocused = true
        }
    }

    private func toggleSearch() {
        if isSearchExpanded && searchText.isEmpty {
            isSearchExpanded = false
            isSearchFocused = false
        } else {
            isSearchExpanded = true
            Task { @MainActor in
                await Task.yield()
                isSearchFocused = true
            }
        }
    }

    private func submitQuickTodo() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let parsed = TodoDragPayloadParser.parse(text: trimmed)
        let resolvedFilter = effectiveActiveFilter
        let category: String = switch resolvedFilter {
        case .category(let path): path
        case .all, .today: TodoFactory.defaultCategoryPath
        }
        let dueDate: Date? = (quickDueToday || resolvedFilter == .today)
            ? Calendar.current.startOfDay(for: Date())
            : nil
        let priority: TodoPriority = quickHighPriority ? .high : .normal

        guard let created = appState.createTodo(
            title: parsed?.title ?? trimmed,
            detail: parsed?.detail ?? "",
            categoryPath: category,
            externalLinkString: parsed?.externalLinkString,
            dueDate: dueDate,
            priority: priority
        ) else {
            showFeedback(.persistenceFailed)
            return
        }

        quickTitle = ""
        quickDueToday = false
        quickHighPriority = false
        selectedTodoID = created.id
        onTodoCreated()
        SoundFeedbackManager.shared.play(.clipboardCopy)
    }

    private func createTodoFromClipboard() {
        let pasteboard = NSPasteboard.general
        let rawText = pasteboard.string(forType: .string)
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL]) ?? []
        let fileURLs = urls.filter(\.isFileURL)
        let webURLs = urls.filter { !$0.isFileURL }

        let fallbackRecordText: String? = {
            guard let first = appState.records.first, first.kind != .image else { return nil }
            return first.text ?? first.urlString
        }()
        let draft = TodoDragPayloadParser.parse(
            fileURLs: fileURLs,
            urls: webURLs,
            text: rawText ?? fallbackRecordText
        )
        guard let draft else {
            showFeedback(.clipboardEmpty)
            return
        }

        let resolvedFilter = effectiveActiveFilter
        let category: String = switch resolvedFilter {
        case .category(let path): path
        case .all, .today: TodoFactory.defaultCategoryPath
        }
        let dueDate: Date? = (quickDueToday || resolvedFilter == .today)
            ? Calendar.current.startOfDay(for: Date())
            : nil

        guard let created = appState.createTodo(
            title: draft.title,
            detail: draft.detail,
            categoryPath: category,
            externalLinkString: draft.externalLinkString,
            dueDate: dueDate,
            priority: quickHighPriority ? .high : .normal
        ) else {
            showFeedback(.persistenceFailed)
            return
        }

        quickDueToday = false
        quickHighPriority = false
        selectedTodoID = created.id
        onTodoCreated()
        showFeedback(.clipboardImported)
        SoundFeedbackManager.shared.play(.clipboardCopy)
    }

    private func toggleComplete(_ todo: TodoItem) {
        if expandedEditorID == todo.id {
            expandedEditorID = nil
        }
        withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
            appState.toggleTodo(todo)
        }
    }

    private func deleteTodo(_ todo: TodoItem) {
        if expandedEditorID == todo.id {
            expandedEditorID = nil
        }
        guard appState.deleteTodo(todo) else {
            showFeedback(.persistenceFailed)
            return
        }
        showFeedback(.todoDeleted)
    }

    private func clearCompletedTodos() {
        let displayedIDs = filteredCompletedTodos.map(\.id)
        guard !displayedIDs.isEmpty else { return }
        guard let removed = appState.clearCompletedTodos(ids: displayedIDs) else {
            showFeedback(.persistenceFailed)
            return
        }
        guard removed > 0 else { return }
        isCompletedExpanded = false
        showFeedback(.completedCleared(removed))
    }

    private func openExternalLink(_ raw: String?) {
        guard let raw, let url = URL(string: raw) else { return }
        if TodoDragPayloadParser.isSafeLocalFileURL(url) {
            // 本地文件一律在访达中显示，绝不直接执行拖入的脚本或安装包。
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else if TodoDragPayloadParser.isAllowedWebOrMailURL(url) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Keyboard Navigation

    private func handleKey(_ event: NSEvent) -> Bool {
        if PanelEventRouting.hasMarkedText(in: event.window) {
            return false
        }
        let flags = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        if flags == .command, event.keyCode == 3 { // ⌘F
            toggleSearch()
            return true
        }
        if flags == .command, event.keyCode == 45 || event.keyCode == 37 { // ⌘N / ⌘L
            focusQuickAddSoon()
            return true
        }
        if flags.isEmpty, event.keyCode == 53 { // Esc
            if expandedEditorID != nil {
                expandedEditorID = nil
            } else if !searchText.isEmpty {
                searchText = ""
                isSearchExpanded = false
            } else if isSearchExpanded {
                isSearchExpanded = false
            } else {
                onClose()
            }
            return true
        }
        guard !event.isEditingText, flags.isEmpty else { return false }

        let openTodos = filteredOpenTodos
        switch event.keyCode {
        case 125: // ↓
            moveSelection(in: openTodos, by: 1)
            return true
        case 126: // ↑
            moveSelection(in: openTodos, by: -1)
            return true
        case 49: // Space
            if let todo = explicitlySelectedTodo(in: openTodos) {
                toggleComplete(todo)
                return true
            }
            return false
        case 36: // Return
            if let todo = explicitlySelectedTodo(in: openTodos) {
                expandedEditorID = expandedEditorID == todo.id ? nil : todo.id
                return true
            }
            return false
        case 51: // Backspace
            if let todo = explicitlySelectedTodo(in: openTodos) {
                deleteTodo(todo)
                return true
            }
            return false
        default:
            return false
        }
    }

    private func explicitlySelectedTodo(in todos: [TodoItem]) -> TodoItem? {
        guard let selectedTodoID else { return nil }
        return todos.first(where: { $0.id == selectedTodoID })
    }

    private func moveSelection(in todos: [TodoItem], by offset: Int) {
        guard !todos.isEmpty else { return }
        let current = selectedTodoID.flatMap { id in
            todos.firstIndex(where: { $0.id == id })
        } ?? (offset > 0 ? -1 : todos.count)
        let next = min(max(current + offset, 0), todos.count - 1)
        selectedTodoID = todos[next].id
    }

    // MARK: - Feedback Banner

    private func feedbackBanner(_ feedback: TodoFeedback) -> some View {
        PanelFeedbackBanner(
            message: feedback.message,
            systemImage: feedback.systemImage,
            tint: feedback.tint,
            actionTitle: feedback == .todoDeleted ? L("撤销", "Undo") : nil,
            action: feedback == .todoDeleted ? {
                if appState.undoLastTodoDeletion() {
                    self.feedback = nil
                } else {
                    showFeedback(.persistenceFailed)
                }
            } : nil,
            dismiss: { self.feedback = nil }
        )
    }

    private func showFeedback(_ value: TodoFeedback) {
        feedback = value
        feedbackDismissTask?.cancel()
        let delay: Duration = .seconds(value == .todoDeleted ? 5 : 3)
        feedbackDismissTask = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            if feedback == value {
                feedback = nil
            }
        }
    }
}

// MARK: - Compact Single-Column Todo Row & Inline Editor

private enum QuickTodoFilter: Equatable {
    case all
    case today
    case category(String)
}

private struct InlineTodoDraft {
    var title: String
    var detail: String
    var categoryPath: String
    var externalLinkString: String?
    var dueDate: Date?
    var priority: TodoPriority
}

private struct TodoCompactRow: View {
    var todo: TodoItem
    var isSelected: Bool
    var isEditingInline: Bool
    var onToggleComplete: () -> Void
    var onSelectOrToggleEdit: () -> Void
    var onSaveInline: (InlineTodoDraft) -> Void
    var onCancelInline: () -> Void
    var onOpenLink: () -> Void
    var onDelete: () -> Void

    @State private var isHovering = false
    @ObservedObject private var theme = PanelThemeController.shared

    private var dueState: TodoDueState {
        todo.dueState()
    }

    private var checkboxColor: Color {
        if dueState == .overdue { return PanelDesign.danger }
        if dueState == .today || todo.priority == .high { return PanelDesign.warning }
        return PanelDesign.textMuted
    }

    var body: some View {
        let _ = theme.revision
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Button(action: onToggleComplete) {
                    Image(appSymbol: "circle")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(checkboxColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("标记为完成", "Mark Complete"))

                VStack(alignment: .leading, spacing: 3) {
                    Text(todo.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(PanelDesign.textPrimary)
                        .lineLimit(isEditingInline ? 1 : 2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !isEditingInline {
                        if !todo.detail.isEmpty {
                            Text(todo.detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(PanelDesign.textMuted)
                                .lineLimit(1)
                        }

                        if hasMetadataTags {
                            metadataTags
                        }
                    }
                }
                .padding(.top, 2)
                .contentShape(Rectangle())
                .onTapGesture(perform: onSelectOrToggleEdit)

                if !isEditingInline && (isHovering || isSelected) {
                    HStack(spacing: 2) {
                        if todo.externalLinkString != nil {
                            Button(action: onOpenLink) {
                                Image(appSymbol: "arrow.up.right")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(PanelDesign.textSecondary)
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .help(L("打开链接", "Open Link"))
                        }

                        Button(action: onDelete) {
                            Image(appSymbol: "trash")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(PanelDesign.danger.opacity(0.85))
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help(L("删除待办", "Delete Todo"))
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)

            if isEditingInline {
                InlineTodoEditor(
                    todo: todo,
                    onSave: onSaveInline,
                    onCancel: onCancelInline
                )
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(rowBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isEditingInline ? PanelDesign.accent.opacity(0.40) : Color.clear,
                    lineWidth: 0.75
                )
        )
        .onHover { isHovering = $0 }
    }

    private var rowBackground: Color {
        if isEditingInline {
            return PanelDesign.fieldFill.opacity(0.95)
        }
        if isHovering || isSelected {
            return PanelDesign.bgHighlight.opacity(0.75)
        }
        return Color.clear
    }

    private var hasMetadataTags: Bool {
        dueState != .none
            || todo.priority == .high
            || todo.externalLinkString != nil
            || todo.categoryPath != TodoFactory.defaultCategoryPath
    }

    private var metadataTags: some View {
        HStack(spacing: 6) {
            if dueState == .overdue {
                metaBadge(L("已逾期", "Overdue"), icon: "exclamationmark.triangle.fill", color: PanelDesign.danger)
            } else if dueState == .today {
                metaBadge(L("今天", "Today"), icon: "calendar", color: PanelDesign.warning)
            } else if dueState == .future, let dueDate = todo.dueDate {
                metaBadge(
                    dueDate.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: AppLocalization.locale)),
                    icon: "calendar",
                    color: PanelDesign.textMuted
                )
            }

            if todo.priority == .high {
                metaBadge(L("高优", "High"), icon: "flag.fill", color: PanelDesign.danger)
            }

            if let link = todo.externalLinkString {
                Button(action: onOpenLink) {
                    metaBadge(shortLinkLabel(link), icon: "link", color: Color(nsColor: .linkColor))
                }
                .buttonStyle(.plain)
            }

            if todo.categoryPath != TodoFactory.defaultCategoryPath {
                metaBadge(TodoFactory.displayCategoryPath(todo.categoryPath), icon: "folder", color: PanelDesign.textMuted)
            }
        }
        .padding(.top, 1)
    }

    private func metaBadge(_ text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(appSymbol: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(color)
    }

    private func shortLinkLabel(_ raw: String) -> String {
        guard let url = URL(string: raw) else { return raw }
        if url.isFileURL {
            return url.lastPathComponent
        }
        return url.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? raw
    }
}

private struct InlineTodoEditor: View {
    var todo: TodoItem
    var onSave: (InlineTodoDraft) -> Void
    var onCancel: () -> Void

    @State private var title: String
    @State private var detail: String
    @State private var categoryPath: String
    @State private var externalLinkString: String
    @State private var dueDate: Date?
    @State private var priority: TodoPriority

    init(
        todo: TodoItem,
        onSave: @escaping (InlineTodoDraft) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.todo = todo
        self.onSave = onSave
        self.onCancel = onCancel
        _title = State(initialValue: todo.title)
        _detail = State(initialValue: todo.detail)
        _categoryPath = State(initialValue: todo.categoryPath == TodoFactory.defaultCategoryPath ? "" : TodoFactory.displayCategoryPath(todo.categoryPath))
        _externalLinkString = State(initialValue: todo.externalLinkString ?? "")
        _dueDate = State(initialValue: todo.dueDate)
        _priority = State(initialValue: todo.priority)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(L("待办标题", "Title"), text: $title)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5))
                .onSubmit(save)

            TextField(L("备注（可选）", "Notes (optional)"), text: $detail, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .lineLimit(2...4)

            HStack(spacing: 6) {
                duePresetChip(L("无日期", "None"), isSelected: dueDate == nil) {
                    dueDate = nil
                }
                duePresetChip(L("今天", "Today"), isSelected: isDueToday) {
                    dueDate = Calendar.current.startOfDay(for: Date())
                }
                duePresetChip(L("明天", "Tomorrow"), isSelected: isDueTomorrow) {
                    dueDate = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))
                }
                Spacer(minLength: 2)
                Button {
                    priority = priority == .high ? .normal : .high
                } label: {
                    Label(
                        priority == .high ? L("高优", "High") : L("普通", "Normal"),
                        appSymbol: priority == .high ? "flag.fill" : "flag"
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(priority == .high ? PanelDesign.danger : PanelDesign.textMuted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        priority == .high ? PanelDesign.danger.opacity(0.12) : PanelDesign.bgHighlight,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                TextField(L("链接（可选）", "Link (optional)"), text: $externalLinkString)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5))

                TextField(L("分组（可选）", "Group"), text: $categoryPath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5))
                    .frame(width: 96)
            }

            HStack {
                Spacer()
                Button(L("取消", "Cancel"), action: onCancel)
                    .buttonStyle(CapsuleActionButtonStyle())
                    .controlSize(.small)
                Button(L("保存", "Save"), action: save)
                    .buttonStyle(CapsuleActionButtonStyle(isProminent: true))
                    .controlSize(.small)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.top, 4)
    }

    private var isDueToday: Bool {
        guard let dueDate else { return false }
        return Calendar.current.isDateInToday(dueDate)
    }

    private var isDueTomorrow: Bool {
        guard let dueDate else { return false }
        return Calendar.current.isDateInTomorrow(dueDate)
    }

    private func duePresetChip(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? (PanelDesign.isDark ? Color.white : PanelDesign.accent) : PanelDesign.textMuted)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    isSelected
                        ? (PanelDesign.isDark ? PanelDesign.accent.opacity(0.84) : PanelDesign.accent.opacity(0.14))
                        : PanelDesign.bgHighlight,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSave(InlineTodoDraft(
            title: trimmed,
            detail: detail,
            categoryPath: categoryPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? TodoFactory.defaultCategoryPath
                : categoryPath,
            externalLinkString: externalLinkString,
            dueDate: dueDate,
            priority: priority
        ))
    }
}

private struct TodoCompletedRow: View {
    var todo: TodoItem
    var onToggleComplete: () -> Void
    var onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleComplete) {
                Image(appSymbol: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(PanelDesign.success.opacity(0.75))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(L("恢复为未完成", "Mark Incomplete"))

            Text(todo.title)
                .font(.system(size: 12.5))
                .foregroundStyle(PanelDesign.textMuted)
                .strikethrough(true, color: PanelDesign.textMuted.opacity(0.7))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isHovering {
                Button(action: onDelete) {
                    Image(appSymbol: "trash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelDesign.danger.opacity(0.8))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help(L("删除待办", "Delete Todo"))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovering ? PanelDesign.bgHighlight.opacity(0.55) : Color.clear)
        )
        .onHover { isHovering = $0 }
    }
}

// MARK: - Feedback Model

private enum TodoFeedback: Equatable {
    case todoUpdated
    case todoDeleted
    case droppedCreated(String)
    case clipboardImported
    case clipboardEmpty
    case completedCleared(Int)
    case persistenceFailed

    var message: String {
        switch self {
        case .todoUpdated: L("待办已更新", "Todo updated")
        case .todoDeleted: L("待办已删除", "Todo deleted")
        case .droppedCreated(let title): L("已添加：\(title)", "Added: \(title)")
        case .clipboardImported: L("已从剪贴板创建待办", "Created todo from clipboard")
        case .clipboardEmpty: L("剪贴板暂无可用文本或链接", "No text or link in clipboard")
        case .completedCleared(let count): L("已清空 \(count) 项已完成待办", "Cleared \(count) completed")
        case .persistenceFailed: L("保存失败，更改已回滚", "Save failed; changes reverted")
        }
    }

    var systemImage: String {
        switch self {
        case .todoUpdated, .droppedCreated, .clipboardImported, .completedCleared: "checkmark.circle.fill"
        case .todoDeleted: "trash.fill"
        case .clipboardEmpty, .persistenceFailed: "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .todoDeleted, .persistenceFailed: PanelDesign.danger
        case .clipboardEmpty: PanelDesign.warning
        case .todoUpdated, .droppedCreated, .clipboardImported, .completedCleared: PanelDesign.success
        }
    }
}
