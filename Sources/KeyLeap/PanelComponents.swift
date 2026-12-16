import KeyLeapCore
import SwiftUI

/// KeyLeap's signature selection rail: contextual while idle, luminous when selected.
struct PanelAccentRail: View {
    var tint: Color
    var isSelected: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            PanelChromeShape(role: .capsule)
                .fill(tint.opacity(0.55))
                .opacity(isSelected ? 0 : 1)
            PanelChromeShape(role: .capsule)
                .fill(PanelDesign.selectionAccentStyle)
                .opacity(isSelected ? 1 : 0)
        }
        .frame(width: PanelDesign.accentBarWidth)
        .padding(.vertical, 10)
        .scaleEffect(y: isSelected ? 1 : 0.78)
        .animation(reduceMotion ? nil : PanelDesign.selectionAnimation, value: isSelected)
    }
}

struct PanelToolbarIconButton: View {
    var systemName: String
    var helpText: String
    var foreground: Color? = nil
    var action: () -> Void

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.panelCompactToolbar) private var isCompactToolbar
    var body: some View {
        let _ = themeRevision
        Button(action: action) {
            AppIcon(
                systemName: systemName,
                size: .custom(
                    pointSize: isCompactToolbar ? 13 : 14,
                    containerSize: PanelDesign.toolbarIconSize - (isCompactToolbar ? 4 : 0),
                    corner: PanelDesign.radius
                ),
                style: .plain,
                foregroundColor: foreground ?? PanelDesign.textMuted
            )
        }
        .buttonStyle(IconOnlyButtonStyle())
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

struct PanelFilterButton: View {
    var title: String
    var tint: Color
    var isSelected: Bool
    /// 窄面板使用更紧凑的文字按钮，避免筛选项横向溢出。
    var isCompact = false
    var action: () -> Void

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.panelCompactToolbar) private var isCompactToolbar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isHovering = false

    var body: some View {
        let _ = themeRevision
        Button {
            withAnimation(reduceMotion ? nil : PanelDesign.selectionAnimation) {
                action()
            }
        } label: {
            Text(title)
                .font(PanelDesign.labelFont)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isSelected ? PanelDesign.textPrimary : PanelDesign.textMuted)
                .padding(.horizontal, isCompact ? 8 : 10)
                .frame(height: isCompactToolbar ? 24 : 28)
                .fixedSize(horizontal: true, vertical: false)
                .background {
                    let shape = PanelChromeShape(role: .capsule)
                    if isSelected {
                        shape.fill(
                            PanelDesign.isDark
                                ? Color.white.opacity(0.16)
                                : Color.black.opacity(0.08)
                        )
                    } else if isHovering {
                        shape.fill(Color(nsColor: .quaternaryLabelColor).opacity(0.45))
                    }
                }
                .clipShape(PanelChromeShape(role: .capsule))
                .overlay(
                    PanelChromeBorder(
                        role: .capsule,
                        color: isSelected ? Color(nsColor: .separatorColor) : Color.clear,
                        lineWidth: 0.5
                    )
                )
                .contentShape(PanelChromeShape(role: .capsule))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                isHovering = hovering
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct PanelStatusChip: View {
    var text: String
    var systemImage: String?

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.panelCompactToolbar) private var isCompactToolbar

    var body: some View {
        let _ = themeRevision
        HStack(spacing: 6) {
            if let systemImage {
                AppIcon(
                    systemName: systemImage,
                    size: .xs,
                    style: .plain,
                    foregroundColor: PanelDesign.textSecondary
                )
            }
            Text(text)
                .lineLimit(1)
        }
        .font(PanelDesign.labelFont)
        .foregroundStyle(PanelDesign.textSecondary)
        .padding(.horizontal, 10)
        .frame(height: isCompactToolbar ? 24 : 28)
        .background {
            let shape = PanelChromeShape(role: .capsule)
            NativeLiquidGlassBackground(shape: Capsule(), layer: .control, tintBase: nil) {
                shape.fill(PanelDesign.bgHighlight)
            }
        }
        .clipShape(PanelChromeShape(role: .capsule))
        .overlay(
            PanelChromeBorder(
                role: .capsule,
                color: PanelDesign.hairline,
                calibrationColor: PanelDesign.accent
            )
        )
    }
}

struct PanelSearchField: View {
    var placeholder: String
    @Binding var text: String
    var width: CGFloat = 280
    var focusRequestID = 0
    var onSubmit: () -> Void = {}
    var onFocusChange: (Bool) -> Void = { _ in }

    @FocusState private var isFocused: Bool
    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.panelCompactToolbar) private var isCompactToolbar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeRevision
        HStack(spacing: 8) {
            AppIcon(
                systemName: "magnifyingglass",
                size: .xs,
                style: .plain,
                foregroundColor: isFocused ? PanelDesign.accent : PanelDesign.textMuted
            )
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(PanelDesign.bodyFont)
                .foregroundStyle(PanelDesign.textPrimary)
                .focused($isFocused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    AppIcon(
                        systemName: "xmark.circle.fill",
                        size: .xs,
                        style: .plain,
                        foregroundColor: PanelDesign.textMuted
                    )
                }
                .buttonStyle(.plain)
                .help(L("清空搜索", "Clear search"))
            }
        }
        .padding(.horizontal, 12)
        .frame(width: width, height: isCompactToolbar ? 28 : 32)
        .background(
            NativeLiquidGlass.recessedWellFill(
                for: PanelDesign.fieldFill,
                reduceTransparency: reduceTransparency
            )
        )
        .clipShape(PanelChromeShape(role: .capsule))
        .overlay(
            PanelChromeBorder(
                role: .capsule,
                color: isFocused ? PanelDesign.accent.opacity(0.75) : PanelDesign.borderSubtle,
                calibrationColor: PanelDesign.accentSecondary
            )
        )
        .onChange(of: focusRequestID) {
            isFocused = true
        }
        .onAppear {
            if focusRequestID > 0 {
                DispatchQueue.main.async {
                    isFocused = true
                }
            }
        }
        .onChange(of: isFocused) {
            onFocusChange(isFocused)
        }
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: isFocused)
        .accessibilityLabel(placeholder)
    }
}

struct PanelEmptyState: View {
    var systemName: String
    var title: String
    var detail: String
    var minHeight: CGFloat

    var body: some View {
        VStack(spacing: 10) {
            AppIcon(
                systemName: systemName,
                size: .xl,
                style: .badge(PanelDesign.accent)
            )
            Text(title)
                .font(PanelDesign.sectionTitleFont)
                .foregroundStyle(PanelDesign.textPrimary)
            Text(detail)
                .font(PanelDesign.captionFont)
                .foregroundStyle(PanelDesign.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: minHeight)
        .pasteCardSurface()
    }
}

struct PanelFeedbackBanner: View {
    var message: String
    var systemImage: String
    var tint: Color = PanelDesign.success
    var actionTitle: String?
    var action: (() -> Void)?
    var dismiss: () -> Void

    var body: some View {
        HStack(spacing: PanelDesign.spacingS) {
            AppIcon(
                systemName: systemImage,
                size: .sm,
                style: .badge(tint)
            )
            Text(message)
                .font(PanelDesign.labelFont)
                .foregroundStyle(PanelDesign.textPrimary)
                .lineLimit(1)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.link)
                    .tint(PanelDesign.accent)
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            Button(action: dismiss) {
                AppIcon(
                    systemName: "xmark",
                    size: .xs,
                    style: .plain,
                    foregroundColor: PanelDesign.textMuted
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("关闭提示", "Dismiss notification"))
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background {
            let shape = PanelChromeShape(role: .card)
            NativeLiquidGlassBackground(
                shape: RoundedRectangle(cornerRadius: PanelDesign.cardRadius, style: .continuous),
                layer: .toolbar
            ) {
                shape.fill(PanelDesign.bgElevated)
            }
            .shadow(
                color: PanelTheme.usesNativeLiquidGlass ? .clear : PanelDesign.elevatedShadow,
                radius: 12,
                x: 0,
                y: 4
            )
        }
        .overlay(
            PanelChromeBorder(
                role: .card,
                color: PanelDesign.hairline,
                calibrationColor: tint
            )
        )
        .accessibilityElement(children: .combine)
    }
}

struct OptionalDueDateControl: View {
    @Binding var dueDate: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: PanelDesign.spacingS) {
            Toggle(L("设置截止日期", "Set Due Date"), isOn: hasDueDate)
                .panelToggleStyle()
                .controlSize(.small)
                .tint(PanelDesign.accent)

            if let binding = optionalDateBinding {
                DatePicker(L("截止日期", "Due Date"), selection: binding, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .controlSize(.small)
            }
        }
    }

    private var hasDueDate: Binding<Bool> {
        Binding {
            dueDate != nil
        } set: { enabled in
            dueDate = enabled ? (dueDate ?? Calendar.current.startOfDay(for: Date())) : nil
        }
    }

    private var optionalDateBinding: Binding<Date>? {
        guard dueDate != nil else {
            return nil
        }
        return Binding(
            get: { dueDate ?? Date() },
            set: { dueDate = $0 }
        )
    }
}

extension View {
    @ViewBuilder
    func panelToggleStyle() -> some View {
        toggleStyle(.switch)
    }
}

/// 侧边栏左下角原生 `Menu` 帮助按钮：无多余方框底色与外链箭头字符。
struct SidebarHelpMenuButton: View {
    let onUserGuide: () -> Void
    let onChangelog: () -> Void
    let feedbackRecipient: String?
    let onSendFeedback: () -> Void
    let onCopyEmail: (String) -> Void

    @State private var isHovering = false

    var body: some View {
        Menu {
            Button(action: onUserGuide) {
                Label(L("使用指南", "User Guide"), systemImage: "book")
            }
            Button(action: onChangelog) {
                Label(L("更新日志", "Changelog"), systemImage: "clock.arrow.circlepath")
            }
            Divider()
            if let recipient = feedbackRecipient {
                Button(action: onSendFeedback) {
                    Label(L("发送邮件反馈…", "Send Feedback Email…"), systemImage: "envelope")
                }
                Button {
                    onCopyEmail(recipient)
                } label: {
                    Label(L("复制邮箱（\(recipient)）", "Copy Email (\(recipient))"), systemImage: "doc.on.doc")
                }
            } else {
                Button(action: onSendFeedback) {
                    Label(L("反馈问题 / 建议", "Send Feedback"), systemImage: "exclamationmark.bubble")
                }
            }
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(isHovering ? PanelDesign.textPrimary : PanelDesign.textMuted)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isHovering ? PanelDesign.bgHover : Color.clear)
                )
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHovering = $0 }
    }
}

/// 轻量问号帮助图标：点击弹出无箭头磨砂说明浮窗，避免系统气泡的突出三角箭头。
struct SettingsHelpButton: View {
    let text: String

    @ObservedObject private var themeController = PanelThemeController.shared
    @StateObject private var ownerToken = HelpOwnerToken()
    @State private var isHovering = false
    @State private var anchorBox = HelpAnchorBox()

    private var isActive: Bool {
        ArrowlessHelpPanelController.shared.activeOwnerID == ownerToken.id
    }

    var body: some View {
        let _ = themeController.revision
        Button {
            ArrowlessHelpPanelController.shared.toggle(
                ownerID: ownerToken.id,
                text: text,
                anchorView: anchorBox.view
            )
        } label: {
            Image(appSymbol: "questionmark.circle")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(
                    isActive
                        ? PanelDesign.accent
                        : (isHovering ? PanelDesign.textSecondary : PanelDesign.textDim)
                )
                .frame(width: 18, height: 18)
                .background(
                    Circle()
                        .fill(isHovering || isActive ? PanelDesign.bgHover : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .background(HelpAnchorRepresentable(box: anchorBox))
        .onHover { isHovering = $0 }
        .onDisappear {
            ArrowlessHelpPanelController.shared.closeIfOwned(by: ownerToken.id)
        }
        .help(text)
        .accessibilityLabel(L("说明", "Help"))
        .accessibilityHint(text)
    }
}

private final class HelpOwnerToken: ObservableObject {
    let id = UUID()
}

private final class HelpAnchorBox {
    weak var view: NSView?
}

private struct HelpAnchorRepresentable: NSViewRepresentable {
    let box: HelpAnchorBox

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        box.view = nsView
    }
}

@MainActor
private final class ArrowlessHelpPanelController: ObservableObject {
    static let shared = ArrowlessHelpPanelController()

    @Published private(set) var activeOwnerID: UUID?
    private var panel: NSPanel?
    nonisolated(unsafe) private var globalMonitor: Any?
    nonisolated(unsafe) private var localMonitor: Any?

    deinit {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
    }

    func toggle(ownerID: UUID, text: String, anchorView: NSView?) {
        if activeOwnerID == ownerID {
            close()
            return
        }
        show(ownerID: ownerID, text: text, anchorView: anchorView)
    }

    func closeIfOwned(by ownerID: UUID) {
        if activeOwnerID == ownerID {
            close()
        }
    }

    func close() {
        removeMonitors()
        activeOwnerID = nil
        panel?.orderOut(nil)
        panel?.contentViewController = nil
    }

    private func show(ownerID: UUID, text: String, anchorView: NSView?) {
        removeMonitors()
        let contentView = Text(text)
            .font(PanelDesign.captionFont)
            .foregroundStyle(PanelDesign.textPrimary)
            .lineSpacing(2.5)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 244, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(helpSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
            )
            .appColorScheme()

        let hosting = NSHostingController(rootView: contentView)
        hosting.sizingOptions = [.preferredContentSize]
        let fittingSize = hosting.view.fittingSize

        let window: NSPanel
        if let existing = panel {
            window = existing
        } else {
            let created = NSPanel(
                contentRect: NSRect(origin: .zero, size: fittingSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.level = .popUpMenu
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.hidesOnDeactivate = true
            panel = created
            window = created
        }

        window.appearance = PanelTheme.nsAppearance
        window.contentViewController = hosting

        let origin = panelOrigin(for: fittingSize, anchorView: anchorView)
        window.setFrame(NSRect(origin: origin, size: fittingSize), display: true)
        window.orderFrontRegardless()
        activeOwnerID = ownerID
        installMonitors()
    }

    @ViewBuilder
    private var helpSurface: some View {
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        if reduceTransparency {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
        } else if #available(macOS 26.0, *), PanelTheme.prefersNativeLiquidGlass {
            Color.clear
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            NativeVisualEffectBackground(
                material: .popover,
                blendingMode: .behindWindow,
                appearance: PanelTheme.nsAppearance
            )
        }
    }

    private func panelOrigin(for size: NSSize, anchorView: NSView?) -> NSPoint {
        let anchorScreenRect: NSRect
        if let anchorView, let parentWindow = anchorView.window {
            let rectInWindow = anchorView.convert(anchorView.bounds, to: nil)
            anchorScreenRect = parentWindow.convertToScreen(rectInWindow)
        } else {
            let mouse = NSEvent.mouseLocation
            anchorScreenRect = NSRect(origin: mouse, size: CGSize(width: 18, height: 18))
        }
        let visible = (anchorView?.window?.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        var x = anchorScreenRect.midX - size.width * 0.5
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)

        var y = anchorScreenRect.minY - size.height - 6
        if y < visible.minY + 8 {
            y = anchorScreenRect.maxY + 6
        }
        return NSPoint(x: round(x), y: round(y))
    }

    private func installMonitors() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.close()
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown && event.keyCode == 53 {
                self.close()
                return nil
            }
            if event.type != .keyDown, let window = self.panel, event.window !== window {
                self.close()
            }
            return event
        }
    }

    private func removeMonitors() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }
}

/// 设置分组：可选的分组标题在卡片外上方，补充说明在卡片外下方，
/// 与系统设置的分组表单保持同一阅读节奏。
struct SettingsGroup<Content: View>: View {
    var title: String?
    var help: String? = nil
    var footer: String? = nil
    var isNew: Bool = false
    private let content: Content

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        title: String? = nil,
        help: String? = nil,
        footer: String? = nil,
        isNew: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.help = help
        self.footer = footer
        self.isNew = isNew
        self.content = content()
    }

    var body: some View {
        let _ = themeController.revision
        let corner: CGFloat = 10
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                SettingsGroupHeader(title: title, help: help, isNew: isNew)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(PanelDesign.isDark ? Color.white.opacity(0.055) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.5)
            )
            if let footer, !footer.isEmpty {
                SettingsFootnote(footer)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 分组标题，可在右侧放置与该分组相关的操作。
struct SettingsGroupHeader<Accessory: View>: View {
    var title: String
    var help: String? = nil
    var isNew: Bool = false
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .center, spacing: 5) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelDesign.textSecondary)
                if isNew {
                    SettingsNewBadge()
                }
                if let help, !help.isEmpty {
                    SettingsHelpButton(text: help)
                }
            }
            Spacer(minLength: 8)
            accessory()
        }
        .padding(.horizontal, 4)
    }
}

extension SettingsGroupHeader where Accessory == EmptyView {
    init(title: String, help: String? = nil, isNew: Bool = false) {
        self.init(title: title, help: help, isNew: isNew) { EmptyView() }
    }
}

/// 分组下方的补充说明文字。
struct SettingsFootnote: View {
    var text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(PanelDesign.captionFont)
            .foregroundStyle(PanelDesign.textMuted)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

struct SettingsRow<Trailing: View>: View {
    var title: String
    var detail: String? = nil
    var help: String? = nil
    var isEnabled = true
    var isNew = false
    var isHighlighted = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 5) {
                    Text(title)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(PanelDesign.textPrimary)
                    if isNew {
                        SettingsNewBadge()
                    }
                    if let help, !help.isEmpty {
                        SettingsHelpButton(text: help)
                    }
                }
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(PanelDesign.textMuted)
                        .lineSpacing(1.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        // 统一行高：开关、菜单、数字框混排时保持系统设置紧凑比例。
        .frame(minHeight: 36)
        .background {
            if isHighlighted {
                Color.accentColor.opacity(0.10)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
                    .padding(2)
            }
        }
        .opacity(isEnabled ? 1 : 0.50)
    }
}

/// 符合 macOS 系统设置的右侧旋转展开行：取代系统 DisclosureGroup 生硬的左边缘小三角。
struct SettingsExpandableRow<Content: View>: View {
    @Binding var isExpanded: Bool
    var title: String
    var detail: String? = nil
    var badgeText: String? = nil
    @ViewBuilder var content: () -> Content

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    isExpanded.toggle()
                }
            } label: {
                SettingsRow(title: title, detail: detail) {
                    HStack(spacing: 8) {
                        if let badgeText, !badgeText.isEmpty {
                            Text(badgeText)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(PanelDesign.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(PanelDesign.accent.opacity(0.12), in: Capsule())
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isHovered ? PanelDesign.textSecondary : PanelDesign.textMuted)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                }
                .background(isHovered ? Color.primary.opacity(0.03) : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }

            if isExpanded {
                SettingsDivider()
                content()
            }
        }
    }
}

struct SettingsDivider: View {
    @ObservedObject private var themeController = PanelThemeController.shared

    var body: some View {
        let _ = themeController.revision
        Rectangle()
            .fill(PanelDesign.divider)
            .frame(height: 0.5)
            .padding(.leading, 12)
    }
}

/// 设置页统一的滑块控件：固定轨道宽度、等宽右对齐数值列与恒定槽位的重置按钮，
/// 保证同一页内多行滑块的右边缘严丝合缝对齐在同一条基准线上。
struct SettingsSliderControl: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double? = nil
    var valueText: String
    var accessibilityLabel: String
    var accessibilityValue: String? = nil
    var onEditingChanged: ((Bool) -> Void)? = nil
    var canReset: Bool = false
    var resetHelp: String = L("恢复默认", "Reset")
    var onReset: (() -> Void)? = nil

    @ObservedObject private var themeController = PanelThemeController.shared

    var body: some View {
        let _ = themeController.revision
        HStack(spacing: 8) {
            Group {
                if let step {
                    Slider(
                        value: $value,
                        in: range,
                        step: step,
                        onEditingChanged: { onEditingChanged?($0) }
                    )
                } else {
                    Slider(
                        value: $value,
                        in: range,
                        onEditingChanged: { onEditingChanged?($0) }
                    )
                }
            }
            .tint(PanelDesign.accent)
            .frame(width: 162)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(accessibilityValue ?? valueText)

            Text(valueText)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(PanelDesign.textSecondary)
                .frame(width: 44, alignment: .trailing)

            if let onReset {
                Button(action: onReset) {
                    Image(appSymbol: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(IconOnlyButtonStyle())
                .frame(width: 24, height: 24)
                .opacity(canReset ? 1 : 0)
                .disabled(!canReset)
                .help(resetHelp)
                .accessibilityLabel(resetHelp)
            } else {
                Color.clear
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// 设置页统一的开关样式。
struct SettingsToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .panelToggleStyle()
            .tint(PanelDesign.accent)
    }
}

/// 设置页统一的下拉菜单宽度与尺寸，以及原生动作按钮样式。
extension View {
    func settingsMenuPicker(width: CGFloat? = nil) -> some View {
        labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.regular)
            .fixedSize()
    }

    @ViewBuilder
    func settingsActionButton(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.borderedProminent)
                .controlSize(.regular)
        } else {
            buttonStyle(.bordered)
                .controlSize(.regular)
        }
    }
}

/// 把几个下拉选项并成一个控件：每格显示当前值，点击弹出菜单。
/// 用在需要一行放下多个选择项的紧凑列表里。
struct SettingsMenuChip: View {
    struct Segment: Identifiable {
        var id: String
        /// 辅助功能与菜单标题，例如「动作」。
        var label: String
        var title: String
        var options: [Option]
    }

    struct Option: Identifiable {
        var id: String
        var title: String
        var isSelected: Bool
        var select: () -> Void
    }

    var segments: [Segment]

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeRevision
        HStack(spacing: 0) {
            ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                if index > 0 {
                    Rectangle()
                        .fill(PanelDesign.divider)
                        .frame(width: 1, height: 14)
                }
                Menu {
                    ForEach(segment.options) { option in
                        Toggle(option.title, isOn: Binding(
                            get: { option.isSelected },
                            set: { if $0 { option.select() } }
                        ))
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(segment.title)
                            .font(PanelDesign.captionFont.weight(.medium))
                            .foregroundStyle(PanelDesign.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(PanelDesign.textMuted)
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityLabel("\(segment.label)\(L("：", ": "))\(segment.title)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(PanelDesign.isDark ? Color.white.opacity(0.08) : Color(nsColor: .controlBackgroundColor))
        )
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.75), lineWidth: 0.5)
        )
    }
}

/// macOS 原生分段选择器，用于两到四个互斥选项。
struct SettingsSegmentedPicker<Value: Hashable>: View {
    struct Option: Identifiable {
        var value: Value
        var title: String
        var systemImage: String? = nil
        var id: String { title }
    }

    @Binding var selection: Value
    var options: [Option]

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(options) { option in
                Text(option.title).tag(option.value)
            }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .fixedSize()
    }
}

/// Compact numeric control: native editable field + Stepper.
struct SettingsNumericControl: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var unit: String
    var step: Int = 1

    @State private var draft: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            TextField("", text: $draft)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5, weight: .medium))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: 56)
                .focused($isFocused)
                .onSubmit { commitDraft() }
                .onChange(of: isFocused) { _, focused in
                    if !focused {
                        commitDraft()
                    }
                }

            Text(unit)
                .font(PanelDesign.captionFont)
                .foregroundStyle(PanelDesign.textMuted)

            Stepper(
                "",
                value: Binding(
                    get: { value },
                    set: { next in
                        let clamped = min(max(next, range.lowerBound), range.upperBound)
                        value = clamped
                        draft = "\(clamped)"
                    }
                ),
                in: range,
                step: step
            )
            .labelsHidden()
            .controlSize(.small)
        }
        .onAppear {
            draft = "\(value)"
        }
        .onChange(of: value) { _, newValue in
            if !isFocused {
                draft = "\(newValue)"
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(value) \(unit)")
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(range.upperBound, value + step)
            case .decrement:
                value = max(range.lowerBound, value - step)
            @unknown default:
                break
            }
            draft = "\(value)"
        }
    }

    private func commitDraft() {
        let digits = draft.filter(\.isNumber)
        guard let parsed = Int(digits) else {
            draft = "\(value)"
            return
        }
        let clamped = min(max(parsed, range.lowerBound), range.upperBound)
        value = clamped
        draft = "\(clamped)"
    }
}

/// Numeric editor used for user-controlled resource budgets. It never silently clamps an
/// out-of-range draft; invalid text remains visible with a field-local error.
struct SettingsBudgetField: View {
    @Binding var text: String
    var range: ClosedRange<Int>
    var unit: String
    var onCommit: (() -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 6) {
                TextField("", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 72)
                    .focused($isFocused)
                    .onSubmit { commit() }
                    .onChange(of: isFocused) { _, focused in
                        if !focused, parsed != nil { commit() }
                    }
                Text(unit)
                    .font(PanelDesign.captionFont)
                    .foregroundStyle(PanelDesign.textMuted)
                Stepper(
                    "",
                    value: Binding(
                        get: { parsed ?? range.lowerBound },
                        set: { next in
                            let clamped = min(max(next, range.lowerBound), range.upperBound)
                            text = "\(clamped)"
                            onCommit?()
                        }
                    ),
                    in: range,
                    step: 1
                )
                .labelsHidden()
                .controlSize(.small)
            }
            if invalidDraft {
                Text(L("请输入 \(range.lowerBound)–\(range.upperBound) 的整数", "Enter an integer between \(range.lowerBound) and \(range.upperBound)"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelDesign.danger)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .onAppear {
            if parsed == nil { text = "\(range.lowerBound)" }
        }
    }

    private var parsed: Int? {
        guard let value = try? HistoryBudgetInputParser.parseUnsignedInteger(
            text,
            range: Int64(range.lowerBound)...Int64(range.upperBound)
        ) else { return nil }
        return Int(value)
    }

    private var invalidDraft: Bool {
        parsed == nil
    }

    private func commit() {
        guard let value = parsed else { return }
        text = "\(value)"
        onCommit?()
    }
}
