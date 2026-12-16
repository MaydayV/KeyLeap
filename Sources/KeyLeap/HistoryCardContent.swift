import AppKit
import KeyLeapCore
import SwiftUI

/// 记录的颜色识别信息。颜色值记录在卡片里以实色色块呈现。
struct HistoryRecordColorInfo {
    let color: PickedColor
    let fill: Color
    let ink: Color
    let mutedInk: Color

    init?(record: ClipboardRecord) {
        guard record.kind == .text else { return nil }
        let candidate = record.text ?? record.preview
        // 颜色值（#RRGGBB、rgb()、hsl() 等）都很短。长文本不可能是颜色，
        // 直接跳过：这个初始化在每张卡片每次重绘时都会执行，
        // 对一大段复制来的文本做解析是纯粹的浪费。
        guard candidate.utf8.count <= 80,
              let color = PickedColorParsing.parse(candidate) else {
            return nil
        }
        self.color = color
        fill = Color(
            red: Double(color.r) / 255,
            green: Double(color.g) / 255,
            blue: Double(color.b) / 255
        )
        // Readable ink on the color fill (dark on light swatches, light on dark).
        ink = PickedColorParsing.prefersDarkForeground(color) ? Color.black.opacity(0.88) : Color.white.opacity(0.95)
        mutedInk = ink.opacity(0.72)
    }
}

/// 历史记录卡片的内容部分：类型、时间、预览、来源与长度。
///
/// 标准卡片栏与晾衣架的相纸外壳不同，但内容语义一致，因此共用这一份渲染。
struct HistoryCardContent: View {
    var record: ClipboardRecord
    var colorInfo: HistoryRecordColorInfo?
    var shortcutIndex: Int? = nil
    var shortcutPrefix: String = "⌘"
    var groupColors: [Int] = []

    @Environment(\.isPanelVisible) private var isPanelVisible
    @State private var fileSummary: FileRecordSummary?
    @State private var loadedBrandTint: Color?
    @State private var loadedBrandBundleID: String?
    @State private var imagePixelSize: CGSize?
    @State private var loadedImagePixelPath: String?

    private var isColorCard: Bool { colorInfo != nil }

    /// 顶栏背景色：统一优先用来源应用鲜活品牌色（对标 Paste），无主色时用苹果系统语义色兜底。
    private var headerFill: Color {
        if let bundleID = record.sourceApplicationBundleIdentifier {
            if loadedBrandBundleID == bundleID, let loadedBrandTint {
                return loadedBrandTint
            }
            if let cached = SourceApplicationIconCache.cachedHeaderColor(for: bundleID) {
                return cached
            }
        }
        return record.kind.appleHeaderTint
    }

    private var headerUsesDarkInk: Bool {
        if let bundleID = record.sourceApplicationBundleIdentifier,
           (loadedBrandTint != nil || SourceApplicationIconCache.cachedHeaderColor(for: bundleID) != nil) {
            return SourceApplicationIconCache.headerPrefersDarkInk(for: bundleID)
        }
        return false
    }

    private var headerPrimaryInk: Color {
        headerUsesDarkInk ? Color.black.opacity(0.84) : .white
    }

    private var headerSecondaryInk: Color {
        headerUsesDarkInk ? Color.black.opacity(0.60) : Color.white.opacity(0.88)
    }

    private var fallbackHeaderSymbol: String {
        if isColorCard { return "paintpalette.fill" }
        return switch record.kind {
        case .text: "doc.text.fill"
        case .link: "link"
        case .image: "photo.fill"
        case .file: "doc.fill"
        }
    }

    var body: some View {
        content
            .task(id: record.id) {
                guard record.kind == .file else { return }
                let paths = record.filePaths
                fileSummary = await Task.detached(priority: .utility) {
                    FileRecordSupport.summary(for: paths)
                }.value
            }
            .task(id: isPanelVisible ? record.sourceApplicationBundleIdentifier : nil) {
                guard !Task.isCancelled,
                      isPanelVisible,
                      let bundleID = record.sourceApplicationBundleIdentifier else {
                    return
                }
                if let cached = SourceApplicationIconCache.cachedHeaderColor(for: bundleID) {
                    loadedBrandTint = cached
                    loadedBrandBundleID = bundleID
                    return
                }
                let color = await SourceApplicationIconCache.shared.headerColor(for: bundleID)
                guard !Task.isCancelled else { return }
                loadedBrandTint = color
                loadedBrandBundleID = bundleID
            }
            .task(id: isPanelVisible && record.kind == .image ? record.imagePath : nil) {
                guard !Task.isCancelled, isPanelVisible, record.kind == .image,
                      let path = record.imagePath else { return }
                if let cached = ImagePreviewCache.cachedPixelSize(at: path) {
                    imagePixelSize = cached
                    loadedImagePixelPath = path
                    return
                }
                let size = await ImagePreviewCache.loadPixelSize(at: path)
                guard !Task.isCancelled else { return }
                imagePixelSize = size
                loadedImagePixelPath = path
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .frame(height: 44)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(headerFill)

            cardBody
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// File cards show the specific type (e.g. "PDF 文档") instead of the generic "文件".
    private var headerTitle: String {
        if isColorCard { return L("颜色", "Color") }
        if record.kind == .file { return fileSummary?.typeTitle ?? record.kind.panelTitle }
        return record.kind.panelTitle
    }

    private var isFile: Bool { record.kind == .file }

    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(headerTitle)
                    .font(.system(size: isFile ? 12.5 : 13, weight: .semibold))
                    .foregroundStyle(headerPrimaryInk)
                    .lineLimit(1)
                HStack(spacing: 3) {
                    if let size = fileSummary?.sizeText {
                        Text(size)
                            .lineLimit(1)
                        Text("·")
                    }
                    Text(record.panelRelativeAge)
                        .lineLimit(1)
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(headerSecondaryInk)
            }
            Spacer(minLength: 6)
            SourceApplicationIconView(
                bundleIdentifier: record.sourceApplicationBundleIdentifier,
                applicationName: record.sourceApplicationName,
                size: 36,
                fallbackSymbol: fallbackHeaderSymbol,
                fallbackOnDarkHeader: !headerUsesDarkInk
            )
            .padding(.trailing, 4)
        }
    }

    private var resolvedPixelSizeText: String? {
        guard let path = record.imagePath else { return nil }
        let size: CGSize?
        if loadedImagePixelPath == path, let imagePixelSize {
            size = imagePixelSize
        } else {
            size = ImagePreviewCache.cachedPixelSize(at: path)
        }
        guard let size, size.width > 0, size.height > 0 else { return nil }
        return "\(Int(size.width)) × \(Int(size.height))"
    }

    @ViewBuilder
    private var cardBody: some View {
        if let colorInfo {
            ZStack {
                colorInfo.fill
                Text(record.preview)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(colorInfo.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
            }
            .overlay(alignment: .bottomLeading) {
                cornerFavoriteAndGroupOverlay
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch record.kind {
            case .image:
                // 卡片图片区域在 2× Retina 下约 304×212 px，320px 既保持清晰又比 512px 省 2.5–4× 内存。
                ZStack(alignment: .bottom) {
                    TransparencyCheckerboard()
                    AsyncImagePreview(path: record.imagePath, maxPixelSize: 320) { image, didLoadPreview in
                        if let image {
                            Image(nsImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            Label(
                                didLoadPreview ? L("图片文件不可用", "Image unavailable") : L("图片加载中", "Loading image"),
                                appSymbol: didLoadPreview ? "photo.badge.exclamationmark" : "photo"
                            )
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(PanelDesign.textMuted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    if let dimText = resolvedPixelSizeText {
                        Text(dimText)
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
                            )
                            .padding(.bottom, 8)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    cornerFavoriteAndGroupOverlay
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .link:
                linkCardBody
            case .file:
                VStack(alignment: .leading, spacing: 0) {
                    FileRecordPreview(record: record, summary: fileSummary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                    compactFooter
                        .padding(.horizontal, 12)
                        .padding(.top, 6)
                        .padding(.bottom, 9)
                }
            case .text:
                VStack(alignment: .leading, spacing: 0) {
                    Text(record.preview)
                        .font(.system(size: 12.5))
                        .foregroundStyle(PanelDesign.textPrimary)
                        .lineSpacing(2)
                        .lineLimit(5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                    compactFooter
                        .padding(.horizontal, 12)
                        .padding(.top, 6)
                        .padding(.bottom, 9)
                }
            }
        }
    }

    private var linkCardBody: some View {
        let parsedURL = (record.urlString ?? record.preview).trimmingCharacters(in: .whitespacesAndNewlines)
        let host = URL(string: parsedURL)?.host() ?? parsedURL
        let rawTitle = record.preview.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = (rawTitle.isEmpty || rawTitle == parsedURL) ? host : rawTitle

        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                PanelDesign.isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.035)
                Image(systemName: "globe")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(PanelDesign.textDim.opacity(0.75))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 2) {
                Text(displayTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(PanelDesign.textPrimary)
                    .lineLimit(2)
                HStack(spacing: 4) {
                    if record.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(nsColor: .systemOrange))
                    }
                    if !groupColors.isEmpty {
                        HStack(spacing: 2.5) {
                            ForEach(Array(groupColors.prefix(3).enumerated()), id: \.offset) { _, index in
                                Circle()
                                    .fill(ClipboardGroupColors.color(index))
                                    .frame(width: 5.5, height: 5.5)
                            }
                        }
                    }
                    Text(host)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(PanelDesign.textMuted)
                        .lineLimit(1)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 32)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var cornerFavoriteAndGroupOverlay: some View {
        if record.isFavorite || !groupColors.isEmpty {
            HStack(spacing: 4) {
                if record.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemOrange))
                }
                ForEach(Array(groupColors.prefix(3).enumerated()), id: \.offset) { _, index in
                    Circle()
                        .fill(ClipboardGroupColors.color(index))
                        .frame(width: 5.5, height: 5.5)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
            )
            .padding(8)
        }
    }

    private var compactFooter: some View {
        ZStack {
            Text(record.panelCharacterCountText)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(PanelDesign.textMuted)
                .lineLimit(1)

            HStack(spacing: 4) {
                if let shortcutIndex, (1...9).contains(shortcutIndex) {
                    Text("\(shortcutPrefix)\(shortcutIndex)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(PanelDesign.textDim)
                }
                if record.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .systemOrange))
                }
                if !groupColors.isEmpty {
                    HStack(spacing: 2.5) {
                        ForEach(Array(groupColors.prefix(3).enumerated()), id: \.offset) { _, index in
                            Circle()
                                .fill(ClipboardGroupColors.color(index))
                                .frame(width: 5.5, height: 5.5)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.trailing, 22)
    }
}

private struct TransparencyCheckerboard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Image(nsImage: Self.tileImage(isDark: colorScheme == .dark))
            .resizable(resizingMode: .tile)
    }

    private static let lightTile = makeTile(isDark: false)
    private static let darkTile = makeTile(isDark: true)

    private static func tileImage(isDark: Bool) -> NSImage {
        isDark ? darkTile : lightTile
    }

    private static func makeTile(isDark: Bool) -> NSImage {
        let cell: CGFloat = 8
        let side = cell * 2
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let lightColor = isDark ? NSColor.white.withAlphaComponent(0.035) : NSColor.white
            let darkColor = isDark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.045)
            lightColor.setFill()
            rect.fill()
            darkColor.setFill()
            NSRect(x: 0, y: 0, width: cell, height: cell).fill()
            NSRect(x: cell, y: cell, width: cell, height: cell).fill()
            return true
        }
        return image
    }
}

private extension ClipboardKind {
    var appleHeaderTint: Color {
        switch self {
        case .text: Color(red: 0.16, green: 0.56, blue: 0.99)
        case .link: Color(red: 0.10, green: 0.67, blue: 0.92)
        case .image: Color(red: 0.16, green: 0.76, blue: 0.42)
        case .file: Color(red: 0.96, green: 0.58, blue: 0.14)
        }
    }
}
