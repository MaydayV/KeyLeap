import AppKit
import KeyLeapCore
import SwiftUI

/// 历史面板任意一张卡片的内容部分。标准卡片栏与晾衣架的外壳不同，内容共用这一份。
struct HistoryItemCardContent: View {
    var item: HistoryPanelItem
    var colorInfo: HistoryRecordColorInfo?
    var shortcutIndex: Int? = nil
    var shortcutPrefix: String = "⌘"
    var groupColors: [Int] = []

    var body: some View {
        switch item {
        case .record(let record), .member(_, let record):
            HistoryCardContent(
                record: record,
                colorInfo: colorInfo,
                shortcutIndex: shortcutIndex,
                shortcutPrefix: shortcutPrefix,
                groupColors: groupColors
            )
        case .todo(let todo):
            TodoCardContent(todo: todo)
        case .qrCode(let qrCode):
            QRCodeCardContent(qrCode: qrCode)
        case .group(let summary):
            GroupCardContent(summary: summary)
        }
    }
}

extension HistoryPanelItem {
    /// 卡片的识别色：标准卡片栏左侧的色条、晾衣架的类型标题都用它。
    var panelTint: Color {
        switch self {
        case .record(let record), .member(_, let record): record.kind.panelTint
        case .todo: PanelDesign.success
        case .qrCode: PanelDesign.qrTint
        case .group(let summary): ClipboardGroupColors.color(summary.group.colorIndex)
        }
    }

    /// 颜色值记录以实色色块呈现，其余卡片没有。
    var colorInfo: HistoryRecordColorInfo? {
        record.flatMap(HistoryRecordColorInfo.init(record:))
    }

    var accessibilityLabel: String {
        switch self {
        case .record(let record), .member(_, let record):
            let favPrefix = record.isFavorite ? L("已收藏，", "Favorited, ") : ""
            return "\(favPrefix)\(record.kind.panelTitle)\(L("，", ", "))\(record.preview)"
        case .todo(let todo):
            return L("待办，\(todo.isCompleted ? "已完成" : "未完成")，\(todo.title)", "Todo, \(todo.isCompleted ? "completed" : "open"), \(todo.title)")
        case .qrCode(let qrCode):
            return L("二维码，\(qrCode.content)", "QR code, \(qrCode.content)")
        case .group(let summary):
            return L("收藏夹，\(summary.group.name)，\(summary.memberCount) 条", "Collection, \(summary.group.name), \(summary.memberCount) items")
        }
    }

    var accessibilityHint: String {
        switch self {
        case .group: L("单击或回车打开收藏夹", "Click or press Return to open collection")
        case .record, .member, .todo, .qrCode: L("双击粘贴，拖动到其他应用", "Double-click to paste, or drag to another app")
        }
    }
}

// MARK: - 待办

/// 待办卡片：分类与时间、标题、详情、截止状态。已完成的卡片变淡、标题划线。
struct TodoCardContent: View {
    var todo: TodoItem

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }

    var body: some View {
        let _ = themeRevision
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.16, green: 0.56, blue: 0.30))

            VStack(alignment: .leading, spacing: 5) {
                Text(todo.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(todo.isCompleted ? PanelDesign.textDim : PanelDesign.textPrimary)
                    .strikethrough(todo.isCompleted, color: PanelDesign.textDim)
                    .lineLimit(3)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(PanelDesign.textMuted)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.top, 9)

            footer
                .padding(.leading, 12)
                .padding(.trailing, 34)
                .padding(.top, 6)
                .padding(.bottom, 9)
        }
        .opacity(todo.isCompleted ? 0.62 : 1)
    }

    private var detail: String {
        todo.detail.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("待办", "Todo"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(todo.createdAt.panelRelativeAge)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.84))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "checklist")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.92))
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Label(TodoFactory.displayCategoryPath(todo.categoryPath), appSymbol: "folder")
                .lineLimit(1)
                .foregroundStyle(PanelDesign.textMuted)
            Spacer(minLength: 4)
            dueStatus
                .lineLimit(1)
                .foregroundStyle(dueAccent)
        }
        .font(.system(size: 10, weight: .medium))
    }

    @ViewBuilder
    private var dueStatus: some View {
        if todo.isCompleted {
            Text(L("已完成", "Done"))
        } else {
            switch todo.dueState() {
            case .overdue:
                Label(L("已逾期", "Overdue"), appSymbol: "exclamationmark.triangle.fill")
            case .today:
                Label(L("今天", "Today"), appSymbol: "calendar.badge.clock")
            case .future:
                if let dueDate = todo.dueDate {
                    Label(Self.shortDateText(dueDate), appSymbol: "calendar")
                }
            case .none:
                if todo.priority == .high {
                    Label(L("高优先级", "High Priority"), appSymbol: "exclamationmark.circle.fill")
                }
            }
        }
    }

    private var dueAccent: Color {
        if todo.isCompleted { return PanelDesign.success }
        return switch todo.dueState() {
        case .overdue: PanelDesign.danger
        case .today: PanelDesign.warning
        case .future: PanelDesign.textMuted
        case .none: todo.priority == .high ? PanelDesign.danger : PanelDesign.textMuted
        }
    }

    private static let zhMonthDayStyle = Date.FormatStyle(locale: Locale(identifier: "zh-Hans")).month().day()
    private static let zhHantMonthDayStyle = Date.FormatStyle(locale: Locale(identifier: "zh-Hant")).month().day()
    private static let enMonthDayStyle = Date.FormatStyle(locale: Locale(identifier: "en")).month().day()

    private static func shortDateText(_ date: Date) -> String {
        let locale = AppLocalization.locale
        if locale.identifier == "zh-Hans" { return date.formatted(zhMonthDayStyle) }
        if locale.identifier == "zh-Hant" { return date.formatted(zhHantMonthDayStyle) }
        if locale.identifier == "en" { return date.formatted(enMonthDayStyle) }
        return date.formatted(Date.FormatStyle(locale: locale).month().day())
    }
}

// MARK: - 二维码

/// 二维码卡片：二维码图片居中，底部一行内容摘要。
struct QRCodeCardContent: View {
    var qrCode: QRCodeRecord

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }

    var body: some View {
        let _ = themeRevision
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("二维码", "QR Code"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.white)
                    Text(qrCode.createdAt.panelRelativeAge)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "qrcode")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.30, green: 0.32, blue: 0.78))

            AsyncImagePreview(path: qrCode.imagePath, maxPixelSize: 256) { image, didLoad in
                if let image {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(6)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Label(
                        didLoad ? L("二维码图片不可用", "QR image unavailable") : L("二维码加载中", "Loading QR code"),
                        appSymbol: didLoad ? "exclamationmark.triangle" : "qrcode"
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 12)
            .padding(.top, 8)

            Text(qrCode.content)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(PanelDesign.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.leading, 12)
                .padding(.trailing, 34)
                .padding(.top, 6)
                .padding(.bottom, 9)
        }
    }
}

// MARK: - 收藏夹

/// 收藏夹的预设颜色。顺序与 `ClipboardGroupPalette` 的序号对应。
enum ClipboardGroupColors {
    static let all: [Color] = [
        Color(red: 0.26, green: 0.52, blue: 0.96), // 蓝
        Color(red: 0.95, green: 0.42, blue: 0.27), // 橙
        Color(red: 0.20, green: 0.70, blue: 0.45), // 绿
        Color(red: 0.62, green: 0.40, blue: 0.92), // 紫
        Color(red: 0.93, green: 0.30, blue: 0.52), // 粉
        Color(red: 0.13, green: 0.66, blue: 0.72), // 青
        Color(red: 0.90, green: 0.68, blue: 0.13), // 黄
        Color(red: 0.55, green: 0.58, blue: 0.64)  // 灰
    ]

    static var names: [String] {
        [
            L("蓝", "Blue"),
            L("橙", "Orange"),
            L("绿", "Green"),
            L("紫", "Purple"),
            L("粉", "Pink"),
            L("青", "Teal"),
            L("黄", "Yellow"),
            L("灰", "Gray")
        ]
    }

    static func color(_ index: Int) -> Color {
        all[ClipboardGroupPalette.normalized(index)]
    }
}

/// 收藏夹卡片：颜色点、名称、条数，加上前几个成员的缩略拼贴。
struct GroupCardContent: View {
    var summary: ClipboardGroupSummary

    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.historyGroupExpanded) private var isExpanded

    private var tint: Color { ClipboardGroupColors.color(summary.group.colorIndex) }

    var body: some View {
        let _ = themeRevision
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(summary.group.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Text(L("\(summary.memberCount) 条", "\(summary.memberCount) items"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.84))
                }
                Spacer(minLength: 4)
                Image(systemName: "folder.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint)

            mosaic
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 12)
                .padding(.top, 8)

            HStack(spacing: 6) {
                Text(summary.group.updatedAt.panelRelativeAge)
                    .foregroundStyle(PanelDesign.textMuted)
                Spacer(minLength: 4)
                Label(isExpanded ? L("已打开", "Open") : L("点击查看", "View"), appSymbol: "square.grid.2x2")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(tint)
            }
            .font(.system(size: 10.5, weight: .medium))
            .padding(.leading, 12)
            .padding(.trailing, 34)
            .padding(.top, 6)
            .padding(.bottom, 9)
        }
    }

    @ViewBuilder
    private var mosaic: some View {
        let records = Array(summary.previewRecords.prefix(ClipboardGroupSummary.previewLimit))
        if records.isEmpty {
            VStack(spacing: 6) {
                Image(appSymbol: "folder")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(PanelDesign.textDim)
                Text(L("空收藏夹", "Empty Collection"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
            }
        } else {
            let columns = [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)]
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(records) { record in
                    GroupMosaicTile(record: record)
                        .frame(height: records.count <= 2 ? 72 : 42)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

/// 收藏夹拼贴里的一格：图片显示缩略图，文本显示开头，链接显示域名，文件显示图标。
private struct GroupMosaicTile: View {
    var record: ClipboardRecord

    var body: some View {
        // 先铺满格子再叠内容并裁切：大图按填充模式显示时不会把拼贴撑开。
        PanelDesign.bgHighlight
            .overlay { content }
            .clipShape(PanelChromeShape(role: .card, corner: 5))
    }

    @ViewBuilder
    private var content: some View {
        switch record.kind {
        case .image:
            AsyncImagePreview(path: record.imagePath, maxPixelSize: 160) { image, _ in
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(appSymbol: "photo").font(.system(size: 12, weight: .medium)).foregroundStyle(PanelDesign.textDim)
                }
            }
        case .link:
            VStack(spacing: 2) {
                Image(appSymbol: "globe").font(.system(size: 10, weight: .medium)).foregroundStyle(PanelDesign.accentSecondary)
                Text(record.urlString.flatMap(URL.init(string:))?.host() ?? record.preview)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        case .file:
            VStack(spacing: 2) {
                Image(appSymbol: "doc").font(.system(size: 11, weight: .medium)).foregroundStyle(PanelDesign.textDim)
                Text(URL(fileURLWithPath: record.filePaths.first ?? record.preview).lastPathComponent)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        case .text:
            Text(record.preview)
                .font(.system(size: 9))
                .foregroundStyle(PanelDesign.textPrimary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(4)
        }
    }
}

private struct HistoryGroupExpandedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 收藏夹卡片的网格是否打开，卡片底部据此显示「点击查看 / 已打开」。
    var historyGroupExpanded: Bool {
        get { self[HistoryGroupExpandedKey.self] }
        set { self[HistoryGroupExpandedKey.self] = newValue }
    }
}
