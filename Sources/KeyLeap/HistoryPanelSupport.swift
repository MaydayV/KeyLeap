import AppKit
import KeyLeapCore
import SwiftUI

/// 悬浮表单的用途，标准卡片栏与晾衣架共用。
enum HistoryInspectorMode: Hashable {
    case todo
    case qrCode
    case imageOCR
    /// 新建收藏夹。
    case newGroup
    /// 改收藏夹的名称和颜色。
    case editGroup(UUID)

    var isGroupEditor: Bool {
        switch self {
        case .newGroup, .editGroup: true
        case .todo, .qrCode, .imageOCR: false
        }
    }
}

extension HistoryFilter {
    /// 右上角删除按钮默认删除的范围。待办、二维码不显示这个按钮。
    var deleteScope: HistoryDeleteConfirmation.Scope {
        switch self {
        case .all, .todos, .qrCodes: .all
        case .favorites: .favorites
        case .text, .link, .image: .kind(queryKind)
        }
    }

    /// 空列表时的提示。
    func emptyState(isSearching: Bool) -> (symbol: String, title: String, detail: String) {
        if isSearching {
            return (
                "magnifyingglass",
                L("没有匹配的\(itemNoun)", "No matching \(itemNoun)"),
                L("清空搜索或切换筛选再试。", "Clear your search or try another filter.")
            )
        }
        switch self {
        case .favorites:
            return ("star", L("还没有收藏", "No favorites yet"), L("点星标或按收藏快捷键收藏；右键「收藏到」可以放进收藏夹。", "Click the star or press the favorite shortcut; right-click \"Add to Collection\" to organize."))
        case .todos:
            return ("checklist", L("还没有待办", "No todos yet"), L("选中记录后点「转为待办」，或在待办面板里新建。", "Select an item and click \"Convert to Todo\", or create one in the Todo panel."))
        case .qrCodes:
            return ("qrcode", L("还没有二维码", "No QR codes yet"), L("选中文本或链接后点「转为二维码」。", "Select text or a link and click \"Convert to QR Code\"."))
        case .all, .text, .link, .image:
            return ("doc.on.clipboard", L("当前筛选没有记录", "No items in this filter"), L("复制新的内容后会显示在这里。", "Items you copy will appear here."))
        }
    }

    private var itemNoun: String {
        switch self {
        case .todos: L("待办", "todos")
        case .qrCodes: L("二维码", "QR codes")
        case .all, .favorites, .text, .link, .image: L("记录", "items")
        }
    }

    var tint: Color {
        switch self {
        case .all: PanelDesign.accent
        case .favorites: PanelDesign.warning
        case .text: PanelDesign.kindText
        case .link: PanelDesign.kindLink
        case .image: PanelDesign.kindImage
        case .todos: PanelDesign.success
        case .qrCodes: PanelDesign.qrTint
        }
    }
}

/// 面板内的操作反馈，两种形态共用同一套文案与配色。
enum HistoryFeedback: Equatable {
    case todoCreated
    case qrCodeCreated
    case qrCodeCreatedAndCopied
    case recordDeleted
    case recordDeletedUndoable
    case todoDeleted
    case qrCodeCopied
    case qrCodeDeleted
    case historyDeleted(count: Int)
    case groupCreated(count: Int)
    case groupCollecting(String)
    case groupCollectingStopped(String)
    case groupDeleted(String)
    case groupExportStarted(String)
    case groupExported(name: String, directoryPath: String, markdownPath: String, count: Int, missingImages: Int)
    case groupExportEmpty(String)
    case groupExportFailed(String, String)
    case addedToGroup(String, count: Int)
    case removedFromGroup(String)
    case favoritedRecords(Int)
    case unfavoritedRecords(Int)
    case pinFailed
    case recordDownloaded(url: URL)
    case recordDownloadFailed
    case persistenceFailed
    /// 目标 App 原生接收了拖放的内容。
    case dragAcceptedNatively
    /// 已通过合成 ⌘V 粘贴到目标 App。
    case dragPastedToTarget
    /// 找不到可用目标，内容只留在了剪贴板里。
    case dragCopiedToClipboardOnly
    /// 拖拽被取消，没有写入剪贴板也没有粘贴。
    case dragCancelled
    /// 降级粘贴需要辅助功能权限。
    case dragNeedsPermission
    case copiedImageOCRText
    case textTransformed(String)
    case pasteQueueStarted(count: Int, order: PasteQueueOrder)

    var message: String {
        switch self {
        case .todoCreated: L("待办已创建", "Todo created")
        case .qrCodeCreated: L("二维码已生成", "QR code generated")
        case .qrCodeCreatedAndCopied: L("二维码已生成并复制", "QR code generated and copied")
        case .recordDeleted, .recordDeletedUndoable: L("复制记录已删除", "History item deleted")
        case .todoDeleted: L("待办已删除", "Todo deleted")
        case .qrCodeCopied: L("二维码图片已复制", "QR image copied")
        case .qrCodeDeleted: L("二维码已删除", "QR code deleted")
        case .historyDeleted(let count): count > 0 ? L("已删除 \(count) 条记录", "Deleted \(count) items") : L("没有可删除的记录", "No items to delete")
        case .groupCreated(let count): count > 0 ? L("已新建收藏夹，放入 \(count) 条记录", "Created collection with \(count) items") : L("已新建收藏夹", "Collection created")
        case .groupCollecting(let name): L("正在收集到「\(name)」，之后复制的内容会自动放进去", "Collecting into \"\(name)\". New copies will be added automatically.")
        case .groupCollectingStopped(let name): L("已停止收集到「\(name)」", "Stopped collecting into \"\(name)\"")
        case .groupDeleted(let name): L("已删除收藏夹「\(name)」，里面的记录仍是收藏", "Deleted collection \"\(name)\". Its items remain favorited.")
        case .groupExportStarted(let name): L("正在后台导出「\(name)」…", "Exporting \"\(name)\" in background…")
        case .groupExported(let name, _, _, let count, let missingImages):
            missingImages > 0
                ? L("已导出「\(name)」（\(count) 条，\(missingImages) 张图片缺失）", "Exported \"\(name)\" (\(count) items, \(missingImages) missing images)")
                : L("已导出「\(name)」（\(count) 条）", "Exported \"\(name)\" (\(count) items)")
        case .groupExportEmpty(let name): L("收藏夹「\(name)」是空的，没有可导出的内容", "Collection \"\(name)\" is empty")
        case .groupExportFailed(let name, let reason): L("导出「\(name)」失败：\(reason)", "Failed to export \"\(name)\": \(reason)")
        case .addedToGroup(let name, let count): count > 1 ? L("已把 \(count) 条记录收藏到「\(name)」", "Added \(count) items to \"\(name)\"") : L("已收藏到「\(name)」", "Added to \"\(name)\"")
        case .removedFromGroup(let name): L("已移出「\(name)」", "Removed from \"\(name)\"")
        case .favoritedRecords(let count): L("已收藏 \(count) 条记录", "Favorited \(count) items")
        case .unfavoritedRecords(let count): L("已取消收藏 \(count) 条记录", "Unfavorited \(count) items")
        case .pinFailed: L("无法贴图，请选择有效的记录", "Cannot pin; select a valid item")
        case .recordDownloaded(let url): L("已下载到「\(url.deletingLastPathComponent().lastPathComponent)」", "Saved to \(url.deletingLastPathComponent().lastPathComponent)")
        case .recordDownloadFailed: L("下载失败，请检查文件或保存目录", "Download failed. Check the file and export folder.")
        case .persistenceFailed: L("数据库保存失败，操作已回滚", "Failed to save database; changes reverted")
        case .dragAcceptedNatively: L("已拖放到目标应用", "Dropped into target app")
        case .dragPastedToTarget: L("已粘贴到目标应用", "Pasted into target app")
        case .dragCopiedToClipboardOnly: L("已复制到剪贴板", "Copied to clipboard")
        case .dragCancelled: L("已取消拖放", "Drag cancelled")
        case .dragNeedsPermission: L("需要辅助功能权限才能粘贴到其他应用", "Accessibility permission is required to paste into other apps")
        case .copiedImageOCRText: L("已复制图中文字", "Copied text from image")
        case .textTransformed(let summary): summary
        case .pasteQueueStarted(let count, let order):
            L("已加入\(order.shortLabel)顺序粘贴队列（\(count) 条）", "Started \(order.shortLabel) paste queue (\(count) items)")
        }
    }

    var systemImage: String {
        switch self {
        case .todoCreated, .groupExported: "checkmark.circle.fill"
        case .recordDownloaded: "arrow.down.circle.fill"
        case .qrCodeCreated, .qrCodeCreatedAndCopied, .qrCodeCopied: "qrcode"
        case .recordDeleted, .recordDeletedUndoable, .historyDeleted, .todoDeleted, .qrCodeDeleted, .groupDeleted: "trash.fill"
        case .groupCreated, .addedToGroup, .removedFromGroup: "folder.fill"
        case .groupCollecting, .groupCollectingStopped: "tray.and.arrow.down.fill"
        case .groupExportStarted: "square.and.arrow.up"
        case .groupExportEmpty: "folder"
        case .favoritedRecords, .unfavoritedRecords: "star.fill"
        case .pinFailed, .recordDownloadFailed, .persistenceFailed, .groupExportFailed: "exclamationmark.triangle.fill"
        case .dragAcceptedNatively, .dragPastedToTarget: "arrow.down.doc.fill"
        case .dragCopiedToClipboardOnly: "doc.on.clipboard"
        case .dragCancelled: "xmark.circle"
        case .dragNeedsPermission: "lock.shield"
        case .copiedImageOCRText: "text.viewfinder"
        case .textTransformed: "wand.and.stars"
        case .pasteQueueStarted: "list.number"
        }
    }

    var tint: Color {
        switch self {
        case .recordDeleted, .recordDeletedUndoable, .historyDeleted, .todoDeleted, .qrCodeDeleted, .pinFailed, .recordDownloadFailed, .persistenceFailed, .groupExportFailed: PanelDesign.danger
        case .todoCreated, .qrCodeCreated, .qrCodeCreatedAndCopied, .qrCodeCopied, .groupExported, .recordDownloaded: PanelDesign.success
        case .groupCreated, .addedToGroup, .groupCollecting, .groupExportStarted: PanelDesign.accent
        case .removedFromGroup, .groupCollectingStopped, .groupDeleted, .groupExportEmpty: PanelDesign.textMuted
        case .favoritedRecords, .unfavoritedRecords: PanelDesign.warning
        case .dragAcceptedNatively, .dragPastedToTarget: PanelDesign.accent
        case .dragCopiedToClipboardOnly, .dragCancelled: PanelDesign.textMuted
        case .dragNeedsPermission: PanelDesign.warning
        case .copiedImageOCRText, .textTransformed: PanelDesign.success
        case .pasteQueueStarted: PanelDesign.accent
        }
    }
}

/// 应用定位和图标读取可能触发系统服务，统一在后台串行处理。
actor SourceApplicationIconCache {
    static let shared = SourceApplicationIconCache()
    /// NSCache 本身线程安全；视图构建时同步查它，命中就不用先显示占位图再换。
    nonisolated(unsafe) private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 64
        return cache
    }()
    /// 缓存提取自来源应用图标的主色；灰色/纯黑白图标存为 `.clear` 作为已分析标记。
    nonisolated(unsafe) private static let headerColorCache: NSCache<NSString, NSColor> = {
        let cache = NSCache<NSString, NSColor>()
        cache.countLimit = 64
        return cache
    }()
    private var missingBundleIdentifiers = Set<String>()

    /// 只查内存，不读系统服务。
    nonisolated static func cachedIcon(for bundleIdentifier: String) -> NSImage? {
        cache.object(forKey: bundleIdentifier as NSString)
    }

    /// 只查内存缓存的来源应用头部主色；单色图标或未加载时返回 nil。
    nonisolated static func cachedHeaderColor(for bundleIdentifier: String) -> Color? {
        guard let nsColor = headerColorCache.object(forKey: bundleIdentifier as NSString),
              nsColor.alphaComponent > 0.01 else {
            return nil
        }
        return Color(nsColor: nsColor)
    }

    /// 明亮浅底色（如备忘录亮黄）使用深色文字，其余品牌色使用白色文字。
    nonisolated static func headerPrefersDarkInk(for bundleIdentifier: String) -> Bool {
        guard let nsColor = headerColorCache.object(forKey: bundleIdentifier as NSString),
              nsColor.alphaComponent > 0.01,
              let rgb = nsColor.usingColorSpace(.sRGB) else {
            return false
        }
        let lum = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
        return lum > 0.66
    }

    /// 将 `NSWorkspace` 返回的多分辨率图标降采样为 64×64px 独立位图（32×32pt 2× Retina 清晰），
    /// 并同步提取来源应用的代表性品牌色，零额外解码开销。
    private static func makeCompactBadgeIconAndTint(
        from source: NSImage,
        pixelSize: Int = 64
    ) -> (image: NSImage, headerColor: NSColor?) {
        let pointSize = NSSize(width: 32, height: 32)
        var proposedRect = NSRect(origin: .zero, size: pointSize)
        let scale = CGFloat(pixelSize) / pointSize.width
        let hints: [NSImageRep.HintKey: Any] = [
            .ctm: AffineTransform(scale: scale)
        ]
        guard let cgImage = source.cgImage(forProposedRect: &proposedRect, context: nil, hints: hints) else {
            return (source, nil)
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: pixelSize * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return (NSImage(cgImage: cgImage, size: pointSize), nil)
        }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        let tint = extractHeaderTint(from: context, width: pixelSize, height: pixelSize)
        guard let baked = context.makeImage() else {
            return (NSImage(cgImage: cgImage, size: pointSize), tint)
        }
        return (NSImage(cgImage: baked, size: pointSize), tint)
    }

    /// 从 32-bit little-endian BGRA 位图提取适合 Paste 卡片顶栏（白字高对比度）的品牌主色。
    private static func extractHeaderTint(from context: CGContext, width: Int, height: Int) -> NSColor? {
        guard let rawData = context.data else { return nil }
        let pixels = rawData.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let bucketCount = 24
        var sumR = [Double](repeating: 0, count: bucketCount)
        var sumG = [Double](repeating: 0, count: bucketCount)
        var sumB = [Double](repeating: 0, count: bucketCount)
        var weights = [Double](repeating: 0, count: bucketCount)

        for offset in stride(from: 0, to: width * height * 4, by: 4) {
            let a = pixels[offset + 3]
            guard a >= 180 else { continue }
            let alpha = Double(a) / 255.0
            let b = min(1.0, (Double(pixels[offset]) / 255.0) / alpha)
            let g = min(1.0, (Double(pixels[offset + 1]) / 255.0) / alpha)
            let r = min(1.0, (Double(pixels[offset + 2]) / 255.0) / alpha)

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let delta = maxC - minC
            let v = maxC
            let s = maxC > 0 ? delta / maxC : 0
            // 排除白色、浅灰与纯黑底像素，只统计有色彩倾向的品牌像素。
            guard s >= 0.18, v >= 0.18, delta > 0.001 else { continue }

            var hue: Double
            if maxC == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            } else if maxC == g {
                hue = (b - r) / delta + 2
            } else {
                hue = (r - g) / delta + 4
            }
            hue /= 6.0
            if hue < 0 { hue += 1.0 }

            let bucket = min(bucketCount - 1, max(0, Int(hue * Double(bucketCount))))
            var weight = s * (0.35 + 0.65 * v)
            // 纯黄色压暗后极易发棕发泥；多色图标优先落入蓝/红/绿等通透色桶。
            if hue >= 0.10 && hue <= 0.24 {
                weight *= 0.25
            }
            sumR[bucket] += r * weight
            sumG[bucket] += g * weight
            sumB[bucket] += b * weight
            weights[bucket] += weight
        }

        guard let bestBucket = weights.indices.max(by: { weights[$0] < weights[$1] }),
              weights[bestBucket] >= 10 else {
            return nil
        }

        let w = weights[bestBucket]
        let baseColor = NSColor(
            srgbRed: CGFloat(sumR[bestBucket] / w),
            green: CGFloat(sumG[bestBucket] / w),
            blue: CGFloat(sumB[bestBucket] / w),
            alpha: 1.0
        )
        guard let rgbColor = baseColor.usingColorSpace(.sRGB) else { return baseColor }

        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        rgbColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a)

        let targetSat = min(max(s, 0.60), 0.90)
        var targetBri = min(max(b, 0.68), 0.94)

        // 保持清新明亮的品牌色质感（如微信绿、Safari 晴空蓝、备忘录亮黄）。
        while targetBri > 0.58 {
            let candidate = NSColor(hue: h, saturation: targetSat, brightness: targetBri, alpha: 1.0)
            if let resolved = candidate.usingColorSpace(.sRGB) {
                let lum = 0.2126 * resolved.redComponent
                    + 0.7152 * resolved.greenComponent
                    + 0.0722 * resolved.blueComponent
                if lum <= 0.78 {
                    return resolved
                }
            }
            targetBri -= 0.04
        }
        return NSColor(hue: h, saturation: targetSat, brightness: targetBri, alpha: 1.0).usingColorSpace(.sRGB) ?? rgbColor
    }

    func icon(for bundleIdentifier: String) -> NSImage? {
        guard !Task.isCancelled else { return nil }
        let key = bundleIdentifier as NSString
        if let image = Self.cache.object(forKey: key) {
            return image
        }
        if missingBundleIdentifiers.contains(bundleIdentifier) {
            return nil
        }
        let rawIcon: NSImage
        if bundleIdentifier == AppIdentity.bundleIdentifier || bundleIdentifier == AppIdentity.debugBundleIdentifier {
            rawIcon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            rawIcon = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            if missingBundleIdentifiers.count >= 256 {
                missingBundleIdentifiers.removeAll(keepingCapacity: true)
            }
            missingBundleIdentifiers.insert(bundleIdentifier)
            return nil
        }
        let (image, headerTint) = Self.makeCompactBadgeIconAndTint(from: rawIcon)
        Self.cache.setObject(image, forKey: key)
        Self.headerColorCache.setObject(headerTint ?? .clear, forKey: key)
        return image
    }

    func headerColor(for bundleIdentifier: String) -> Color? {
        if let cached = Self.headerColorCache.object(forKey: bundleIdentifier as NSString) {
            return cached.alphaComponent > 0.01 ? Color(nsColor: cached) : nil
        }
        _ = icon(for: bundleIdentifier)
        return Self.cachedHeaderColor(for: bundleIdentifier)
    }
}

/// 独立来源应用大图标，用于 Paste 风格卡片头部一眼识别来源 App。
struct SourceApplicationIconView: View {
    var bundleIdentifier: String?
    var applicationName: String?
    var size: CGFloat = 26
    var fallbackSymbol: String = "doc.on.clipboard"
    var fallbackOnDarkHeader: Bool = true

    @Environment(\.isPanelVisible) private var isPanelVisible
    @State private var icon: NSImage?
    @State private var loadedBundleIdentifier: String?

    private var resolvedIcon: NSImage? {
        guard let bundleIdentifier else { return nil }
        if loadedBundleIdentifier == bundleIdentifier, let icon { return icon }
        return SourceApplicationIconCache.cachedIcon(for: bundleIdentifier)
    }

    var body: some View {
        Group {
            if isPanelVisible, let icon = resolvedIcon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(fallbackOnDarkHeader ? Color.white.opacity(0.22) : Color.black.opacity(0.10))
                    .frame(width: size - 4, height: size - 4)
                    .overlay(
                        Image(systemName: fallbackSymbol)
                            .font(.system(size: size * 0.44, weight: .semibold))
                            .foregroundStyle(fallbackOnDarkHeader ? Color.white.opacity(0.95) : Color.black.opacity(0.76))
                    )
                    .frame(width: size, height: size)
            }
        }
        .help(applicationName ?? L("未记录来源应用", "Source app not recorded"))
        .task(id: isPanelVisible ? bundleIdentifier : nil) {
            guard !Task.isCancelled else { return }
            if icon != nil {
                icon = nil
                loadedBundleIdentifier = nil
            }
            guard isPanelVisible, let bundleIdentifier else { return }
            guard SourceApplicationIconCache.cachedIcon(for: bundleIdentifier) == nil else { return }
            let image = await SourceApplicationIconCache.shared.icon(for: bundleIdentifier)
            guard !Task.isCancelled else { return }
            icon = image
            loadedBundleIdentifier = bundleIdentifier
        }
        .onDisappear {
            if icon != nil {
                icon = nil
                loadedBundleIdentifier = nil
            }
        }
    }
}

/// 记录来源应用徽标，两种形态共用。
struct SourceApplicationBadge: View {
    var record: ClipboardRecord
    @Environment(\.isPanelVisible) private var isPanelVisible
    /// 异步加载来源图标，绘制时只读取已完成的结果。
    @State private var icon: NSImage?
    /// 图标归属用于屏蔽路径切换后尚未取消的旧结果。
    @State private var loadedBundleIdentifier: String?

    /// 异步结果，或者内存缓存里已有的图标。
    private var resolvedIcon: NSImage? {
        guard let bundleIdentifier = record.sourceApplicationBundleIdentifier else { return nil }
        if loadedBundleIdentifier == bundleIdentifier, let icon { return icon }
        return SourceApplicationIconCache.cachedIcon(for: bundleIdentifier)
    }

    var body: some View {
        HStack(spacing: 4) {
            if isPanelVisible, let icon = resolvedIcon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 13, height: 13)
            } else {
                Image(appSymbol: "app")
                    .frame(width: 13, height: 13)
            }
            Text(record.sourceApplicationName ?? L("未知来源", "Unknown"))
                .lineLimit(1)
        }
        .help(record.sourceApplicationName ?? L("未记录来源应用", "Source app not recorded"))
        .task(id: isPanelVisible ? record.sourceApplicationBundleIdentifier : nil) {
            guard !Task.isCancelled else { return }
            if icon != nil {
                icon = nil
                loadedBundleIdentifier = nil
            }
            guard isPanelVisible, let bundleIdentifier = record.sourceApplicationBundleIdentifier else { return }
            // 内存里已有就不必再走一趟 actor。
            guard SourceApplicationIconCache.cachedIcon(for: bundleIdentifier) == nil else { return }
            let image = await SourceApplicationIconCache.shared.icon(for: bundleIdentifier)
            guard !Task.isCancelled else { return }
            icon = image
            loadedBundleIdentifier = bundleIdentifier
        }
        .onDisappear {
            if icon != nil {
                icon = nil
                loadedBundleIdentifier = nil
            }
        }
    }
}
