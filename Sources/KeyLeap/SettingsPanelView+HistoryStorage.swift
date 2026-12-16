import AppKit
import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    private enum RetentionTick: Int, CaseIterable {
        case day = 0
        case week = 1
        case month = 2
        case year = 3
        case forever = 4

        var days: Int {
            switch self {
            case .day: 1
            case .week: 7
            case .month: 30
            case .year: 365
            case .forever: 0
            }
        }

        var label: String {
            switch self {
            case .day: L("天", "Day")
            case .week: L("周", "Week")
            case .month: L("月", "Month")
            case .year: L("年", "Year")
            case .forever: L("永久", "Forever")
            }
        }

        static func nearest(forDays days: Int) -> RetentionTick {
            switch days {
            case 0: return .forever
            case ...3: return .day
            case ...18: return .week
            case ...180: return .month
            default: return .year
            }
        }
    }

    private var retentionTickSliderBinding: Binding<Double> {
        Binding(
            get: {
                let parsed = Int(historyRetentionText.trimmingCharacters(in: .whitespacesAndNewlines))
                    ?? appState.settings.historyLimits.retentionDays
                return Double(RetentionTick.nearest(forDays: parsed).rawValue)
            },
            set: { newValue in
                let idx = min(max(Int(newValue.rounded()), 0), RetentionTick.allCases.count - 1)
                let tick = RetentionTick(rawValue: idx) ?? .month
                isCustomRetentionSelected = false
                historyRetentionText = String(tick.days)
                scheduleAutoApplyHistoryDraft(immediate: true)
            }
        )
    }

    var historyStorageSettings: some View {
        let hasNonDefaultBudgets = appState.settings.historyLimits != .default
        let usage = appState.historyUsage
        let usedBytes = usage.textBytes + usage.imageBytes
        let usedSize = ByteCountFormatter.string(fromByteCount: usedBytes, countStyle: .binary)

        return VStack(alignment: .leading, spacing: 18) {
            historyUsageSummaryCard

            UsageHeatmapCardView(records: appState.dailyUsageRecords)

            VStack(alignment: .leading, spacing: 7) {
                SettingsGroupHeader(title: L("保留历史", "Keep History")) {
                    if hasNonDefaultBudgets {
                        Button(L("恢复默认配额", "Reset Defaults")) {
                            historyDraft = .default
                            loadHistoryDraftFields()
                            historyDraftError = nil
                            historyRiskMessage = nil
                            scheduleAutoApplyHistoryDraft(immediate: true)
                        }
                        .settingsActionButton()
                    }
                }

                SettingsGroup(
                    footer: L(
                        "收藏项长期保留，不计入上限；选「永久」时仍受总条数与磁盘配额保护。",
                        "Favorites are kept indefinitely; \"Forever\" remains bounded by item count and storage caps."
                    )
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Slider(value: retentionTickSliderBinding, in: 0...4, step: 1)
                            .controlSize(.regular)

                        HStack {
                            ForEach(RetentionTick.allCases, id: \.rawValue) { tick in
                                Text(tick.label)
                                    .font(.system(size: 11))
                                    .foregroundStyle(PanelDesign.textSecondary)
                                if tick != .forever {
                                    Spacer(minLength: 0)
                                }
                            }
                        }

                        if shouldShowCustomRetentionField {
                            HStack {
                                Text(L("自定义保留天数", "Custom Retention"))
                                    .font(PanelDesign.captionFont)
                                    .foregroundStyle(PanelDesign.textMuted)
                                Spacer()
                                SettingsBudgetField(
                                    text: $historyRetentionText,
                                    range: 0...ClipboardHistoryLimits.maximumRetentionDays,
                                    unit: L("天", "days"),
                                    onCommit: { scheduleAutoApplyHistoryDraft() }
                                )
                            }
                        }

                        HStack(alignment: .center, spacing: 8) {
                            Text(
                                L(
                                    "您有 \(usage.recordCount) 个项目（\(usedSize)）",
                                    "\(usage.recordCount) items (\(usedSize))"
                                )
                            )
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textSecondary)

                            Spacer(minLength: 8)

                            Button(L("删除历史…", "Clear History…")) {
                                confirmClearHistory()
                            }
                            .settingsActionButton()
                            .disabled(isClearingHistory)
                        }
                        .padding(.top, 2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    SettingsDivider()

                    budgetRow(
                        title: L("历史记录上限", "Max History Items"),
                        text: $historyCountText,
                        unit: L("条", "items"),
                        range: ClipboardHistoryLimits.minimumRecordCount...ClipboardHistoryLimits.maximumRecordCount
                    )
                }
            }

            if let pendingHistoryPreview, let pendingHistoryLimits {
                inlineHistoryCleanupConfirmationBanner(
                    preview: pendingHistoryPreview,
                    limits: pendingHistoryLimits
                )
            }

            if let historyDraftError {
                Label(historyDraftError, appSymbol: "xmark.octagon.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelDesign.danger)
            }
            if let historyRiskMessage {
                Label(historyRiskMessage, appSymbol: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelDesign.warning)
            }

            if let clearHistoryMessage {
                Label(
                    clearHistoryMessage,
                    appSymbol: clearHistorySucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(clearHistorySucceeded ? PanelDesign.success : PanelDesign.danger)
            }

            SettingsGroup(title: L("高级容量配额", "Advanced Storage Quotas")) {
                SettingsExpandableRow(
                    isExpanded: $isAdvancedHistoryQuotasExpanded,
                    title: L("调整细分容量配额", "Configure Granular Quotas"),
                    detail: L("单条文本/图片上限与磁盘配额（默认已优化）", "Per-item text/image caps and disk limits")
                ) {
                    budgetRow(
                        title: L("单条文本上限", "Max Text Item Size"),
                        text: $historyTextItemText,
                        unit: "MB",
                        range: 1...64
                    )
                    SettingsDivider()
                    budgetRow(
                        title: L("文本总量上限", "Total Text Budget"),
                        text: $historyTotalText,
                        unit: "MB",
                        range: 16...16_384
                    )
                    SettingsDivider()
                    budgetRow(
                        title: L("单张图片上限", "Max Image Size"),
                        text: $historyImageText,
                        unit: "MB",
                        range: 1...512
                    )
                    SettingsDivider()
                    budgetRow(
                        title: L("单张图片像素上限", "Max Image Pixels"),
                        text: $historyPixelsText,
                        unit: "MP",
                        range: 1...250
                    )
                    SettingsDivider()
                    budgetRow(
                        title: L("图片磁盘总量", "Total Image Disk Budget"),
                        text: $historyDiskText,
                        unit: "GB",
                        range: 1...1_024,
                        isHighlighted: highlightedTargetID == "history_disk_budget"
                    )
                    .id("history_disk_budget")
                }
            }
        }
        .onAppear {
            loadHistoryDraftFields()
            appState.refreshDailyUsageStats()
            if highlightedTargetID == "history_disk_budget" {
                isAdvancedHistoryQuotasExpanded = true
            }
        }
    }

    private func inlineHistoryCleanupConfirmationBanner(
        preview: HistoryCleanupPreview,
        limits: ClipboardHistoryLimits
    ) -> some View {
        let textSize = ByteCountFormatter.string(fromByteCount: preview.textBytes, countStyle: .binary)
        let imageSize = ByteCountFormatter.string(fromByteCount: preview.imageBytes, countStyle: .binary)

        return HStack(alignment: .center, spacing: 12) {
            Image(appSymbol: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PanelDesign.warning)

            VStack(alignment: .leading, spacing: 2) {
                Text(L("新配额将清理 \(preview.recordCount) 条旧记录", "New limits will remove \(preview.recordCount) old items"))
                    .font(PanelDesign.labelFont)
                    .foregroundStyle(PanelDesign.textPrimary)
                Text(L("预计释放文本 \(textSize)、图片 \(imageSize)（收藏项不受影响）", "Frees \(textSize) text and \(imageSize) images (favorites preserved)"))
                    .font(PanelDesign.captionFont)
                    .foregroundStyle(PanelDesign.textMuted)
            }

            Spacer(minLength: 8)

            Button(L("恢复原值", "Revert")) {
                historyApplyTask?.cancel()
                pendingHistoryLimits = nil
                pendingHistoryPreview = nil
                historyDraft = appState.settings.historyLimits
                loadHistoryDraftFields()
                historyDraftError = nil
            }
            .settingsActionButton()

            Button(L("确认应用", "Clean & Apply")) {
                let expectedRevision = preview.revision
                Task { @MainActor in
                    if await appState.applyHistoryLimits(limits, expectedRevision: expectedRevision) {
                        historyDraft = limits
                        loadHistoryDraftFields()
                        historyDraftError = nil
                        pendingHistoryLimits = nil
                        pendingHistoryPreview = nil
                    } else {
                        historyDraftError = appState.persistenceMessage ?? L("历史数据已变化，请重新调整。", "History data changed; try again.")
                        pendingHistoryLimits = nil
                        pendingHistoryPreview = nil
                    }
                }
            }
            .settingsActionButton(prominent: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(PanelDesign.warning.opacity(0.11))
        .clipShape(PanelChromeShape(role: .card))
        .overlay(
            PanelChromeBorder(
                role: .card,
                color: PanelDesign.warning.opacity(0.38),
                calibrationColor: PanelDesign.accentSecondary
            )
        )
    }

    private var historyUsageSummaryCard: some View {
        let usage = appState.historyUsage
        let limits = appState.settings.historyLimits
        let totalBytes = usage.textBytes + usage.imageBytes
        let totalBudgetBytes = max(1, limits.maximumTotalTextBytes + limits.maximumImageDiskBytes)
        let totalSize = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .binary)
        let totalBudget = ByteCountFormatter.string(fromByteCount: totalBudgetBytes, countStyle: .binary)
        let textSize = ByteCountFormatter.string(fromByteCount: usage.textBytes, countStyle: .binary)
        let imageSize = ByteCountFormatter.string(fromByteCount: usage.imageBytes, countStyle: .binary)
        let diskRatio = limits.maximumImageDiskBytes > 0
            ? min(1.0, max(0.0, Double(usage.imageBytes) / Double(limits.maximumImageDiskBytes)))
            : 0
        let totalRatio = min(1.0, max(0.0, Double(totalBytes) / Double(totalBudgetBytes)))
        let usagePercent = Int((totalRatio * 100).rounded())
        let isNearDiskBudget = diskRatio >= 0.8
        let imageColor = isNearDiskBudget ? PanelDesign.warning : Color(nsColor: .systemBlue)
        let textColor = Color(nsColor: .systemTeal)

        return SettingsGroup(title: L("存储空间", "Storage")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(L("已用 \(totalSize)", "\(totalSize) Used"))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(PanelDesign.textPrimary)

                    Spacer(minLength: 8)

                    if isNearDiskBudget {
                        Button {
                            navigateTo(
                                section: .storage,
                                highlightID: "history_disk_budget"
                            )
                        } label: {
                            Text(L("扩容预算", "Expand Budget"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PanelDesign.warning)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(
                            L(
                                "上限 \(totalBudget) · \(usage.recordCount) / \(limits.maximumRecordCount) 条",
                                "of \(totalBudget) · \(usage.recordCount) / \(limits.maximumRecordCount) items"
                            )
                        )
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(PanelDesign.textMuted)
                    }
                }

                GeometryReader { proxy in
                    let trackWidth = max(0, proxy.size.width)
                    let fillWidth = totalBytes > 0 ? min(trackWidth, max(10, trackWidth * totalRatio)) : 0
                    let hasImages = usage.imageBytes > 0
                    let hasText = usage.textBytes > 0
                    let segmentSpacing: CGFloat = (hasImages && hasText) ? 2 : 0
                    let usableWidth = max(0, fillWidth - segmentSpacing)
                    let imageShare = totalBytes > 0 ? Double(usage.imageBytes) / Double(totalBytes) : 0
                    let (imageWidth, textWidth): (CGFloat, CGFloat) = {
                        guard hasImages || hasText else { return (0, 0) }
                        if hasImages && hasText {
                            let minSeg: CGFloat = min(5, usableWidth * 0.5)
                            let rawImg = usableWidth * imageShare
                            let img = min(max(minSeg, rawImg), usableWidth - minSeg)
                            let txt = max(0, usableWidth - img)
                            return (img, txt)
                        }
                        return hasImages ? (fillWidth, 0) : (0, fillWidth)
                    }()

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(PanelDesign.isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.065))

                        if totalBytes > 0 {
                            HStack(spacing: segmentSpacing) {
                                if hasImages {
                                    Rectangle()
                                        .fill(imageColor)
                                        .frame(width: imageWidth)
                                }
                                if hasText {
                                    Rectangle()
                                        .fill(textColor)
                                        .frame(width: textWidth)
                                }
                            }
                            .frame(width: fillWidth, height: 8, alignment: .leading)
                            .clipShape(Capsule())
                        }
                    }
                }
                .frame(height: 8)

                HStack(spacing: 14) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(imageColor)
                            .frame(width: 7, height: 7)
                        Text("\(L("图片", "Images")) \(imageSize)")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textSecondary)
                    }

                    HStack(spacing: 5) {
                        Circle()
                            .fill(textColor)
                            .frame(width: 7, height: 7)
                        Text("\(L("文本", "Text")) \(textSize)")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textSecondary)
                    }

                    Spacer(minLength: 4)

                    if usagePercent > 0 {
                        Text("\(usagePercent)%")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(PanelDesign.textDim)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    private var shouldShowCustomRetentionField: Bool {
        if isCustomRetentionSelected {
            return true
        }
        let trimmed = historyRetentionText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !["1", "7", "30", "365", "0"].contains(trimmed)
    }

    private func confirmClearHistory() {
        Task { @MainActor in
            let total = appState.historyUsage.recordCount
            let removable = await appState.historyDeletionCount(.all(includingFavorites: false)) ?? total
            let protected = max(0, total - removable)
            let groupCount = appState.groups.count
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L("清空剪贴板历史？", "Clear Clipboard History?")
            alert.informativeText = L(
                "当前共 \(total) 条记录，其中收藏 \(protected) 条默认保留。将删除历史记录和对应的图片，此操作无法撤销；待办和二维码不受影响。",
                "\(total) items total (\(protected) favorites kept by default). This deletes history items and their images and cannot be undone. Todos and QR codes are kept."
            )
            let includeFavorites = NSButton(
                checkboxWithTitle: groupCount > 0
                    ? L("同时删除收藏和 \(groupCount) 个收藏夹", "Also delete favorites and \(groupCount) collections")
                    : L("同时删除收藏项", "Also delete favorites"),
                target: nil,
                action: nil
            )
            includeFavorites.state = .off
            includeFavorites.isEnabled = protected > 0 || groupCount > 0
            alert.accessoryView = includeFavorites
            let clearButton = alert.addButton(withTitle: L("清空", "Clear"))
            clearButton.hasDestructiveAction = true
            alert.addButton(withTitle: L("取消", "Cancel"))
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }

            isClearingHistory = true
            defer { isClearingHistory = false }
            if let removed = await appState.clearHistory(includingFavorites: includeFavorites.state == .on) {
                clearHistoryMessage = removed > 0
                    ? L("已清空 \(removed) 条记录。", "Cleared \(removed) items.")
                    : L("没有可清空的记录。", "No items to clear.")
                clearHistorySucceeded = true
            } else {
                clearHistoryMessage = appState.persistenceMessage ?? L("清空失败。", "Failed to clear history.")
                clearHistorySucceeded = false
            }
        }
    }

    private func budgetRow(
        title: String,
        text: Binding<String>,
        unit: String,
        range: ClosedRange<Int>,
        isHighlighted: Bool = false
    ) -> some View {
        SettingsRow(title: title, isHighlighted: isHighlighted) {
            SettingsBudgetField(
                text: text,
                range: range,
                unit: unit,
                onCommit: { scheduleAutoApplyHistoryDraft() }
            )
        }
    }

    func loadHistoryDraftFields() {
        historyCountText = "\(historyDraft.maximumRecordCount)"
        historyTextItemText = "\(max(1, historyDraft.maximumTextItemBytes / 1_048_576))"
        historyTotalText = "\(max(16, historyDraft.maximumTotalTextBytes / 1_048_576))"
        historyImageText = "\(max(1, historyDraft.maximumImageBytes / 1_048_576))"
        historyPixelsText = "\(max(1, historyDraft.maximumImagePixels / 1_000_000))"
        historyDiskText = "\(max(1, historyDraft.maximumImageDiskBytes / 1_073_741_824))"
        historyRetentionText = "\(historyDraft.retentionDays)"
        isCustomRetentionSelected = ![7, 30, 90, 0].contains(historyDraft.retentionDays)
    }

    func scheduleAutoApplyHistoryDraft(immediate: Bool = false) {
        historyApplyTask?.cancel()
        historyApplyTask = Task { @MainActor in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard !Task.isCancelled else { return }
            await applyHistoryDraft()
        }
    }

    /// 窗口通过 `⌘W` 关闭时，若仍有未提交的防抖配额草稿且不触发任何删除，自动写入有效设置。
    func flushNonDestructiveHistoryDraftOnClose() {
        guard let limits = try? validatedHistoryDraftLimits(),
              limits != appState.settings.historyLimits else {
            return
        }
        Task { @MainActor in
            if case let .success(preview) = await appState.previewHistoryLimits(limits),
               preview.isEmpty {
                _ = await appState.applyHistoryLimits(limits, expectedRevision: preview.revision)
            }
        }
    }

    private func validatedHistoryDraftLimits() throws -> ClipboardHistoryLimits {
        let limits = ClipboardHistoryLimits(
            retentionDays: try parseBudgetInt(historyRetentionText, field: L("保留时间", "Retention Period")),
            maximumRecordCount: try parseBudgetInt(historyCountText, field: L("记录条数", "Max History Items")),
            maximumTextItemBytes: try multiplied(parseBudgetInt(historyTextItemText, field: L("单条文本", "Max Text Item Size")), by: 1_048_576, field: L("单条文本", "Max Text Item Size")),
            maximumTotalTextBytes: Int64(try multiplied(parseBudgetInt(historyTotalText, field: L("文本总量", "Total Text Budget")), by: 1_048_576, field: L("文本总量", "Total Text Budget"))),
            maximumImageBytes: Int64(try multiplied(parseBudgetInt(historyImageText, field: L("单张图片", "Max Image Size")), by: 1_048_576, field: L("单张图片", "Max Image Size"))),
            maximumImagePixels: Int64(try multiplied(parseBudgetInt(historyPixelsText, field: L("图片像素", "Max Image Pixels")), by: 1_000_000, field: L("图片像素", "Max Image Pixels"))),
            maximumImageDiskBytes: try multiplied(parseBudgetInt(historyDiskText, field: L("图片磁盘总量", "Total Image Disk Budget")), by: 1_073_741_824, field: L("图片磁盘总量", "Total Image Disk Budget"))
        )
        return try limits.validated()
    }

    private func applyHistoryDraft() async {
        do {
            let validated = try validatedHistoryDraftLimits()
            historyDraftError = nil
            historyRiskMessage = validated.exceedsDefaultRiskThreshold
                ? L("当前预算高于默认值 4 倍，请确认磁盘和内存空间充足。", "Current budget is over 4x the default. Ensure sufficient disk space and memory.")
                : nil

            if validated == appState.settings.historyLimits {
                pendingHistoryLimits = nil
                pendingHistoryPreview = nil
                historyDraft = validated
                return
            }

            switch await appState.previewHistoryLimits(validated) {
            case let .failure(error):
                historyDraftError = L("预算校验失败：\(error.localizedDescription)", "Budget validation failed: \(error.localizedDescription)")
            case let .success(preview) where !preview.isEmpty:
                withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                    pendingHistoryLimits = validated
                    pendingHistoryPreview = preview
                }
            case let .success(preview):
                if await appState.applyHistoryLimits(validated, expectedRevision: preview.revision) {
                    historyDraft = validated
                    pendingHistoryLimits = nil
                    pendingHistoryPreview = nil
                } else {
                    historyDraftError = appState.persistenceMessage ?? L("历史数据已变化，请重新调整。", "History data changed; try again.")
                }
            }
        } catch {
            historyDraftError = error.localizedDescription
        }
    }

    private func parseBudgetInt(_ text: String, field: String) throws -> Int {
        do {
            let value = try HistoryBudgetInputParser.parseUnsignedInteger(
                text,
                range: 0...Int64.max
            )
            guard value <= Int64(Int.max) else { throw HistoryBudgetInputError.overflow }
            return Int(value)
        } catch HistoryBudgetInputError.overflow {
            throw BudgetInputError.overflow(field)
        } catch {
            throw BudgetInputError.invalid(field)
        }
    }

    private func multiplied(_ value: Int, by multiplier: Int, field: String) throws -> Int {
        do {
            let result = try HistoryBudgetInputParser.scaled(Int64(value), by: Int64(multiplier))
            guard result <= Int64(Int.max) else { throw HistoryBudgetInputError.overflow }
            return Int(result)
        } catch {
            throw BudgetInputError.overflow(field)
        }
    }

    private func multiplied(_ value: Int, by multiplier: Int64, field: String) throws -> Int64 {
        do {
            return try HistoryBudgetInputParser.scaled(Int64(value), by: multiplier)
        } catch {
            throw BudgetInputError.overflow(field)
        }
    }
}

private enum BudgetInputError: LocalizedError {
    case invalid(String)
    case overflow(String)

    var errorDescription: String? {
        switch self {
        case let .invalid(field): return L("\(field)必须是有效的非负整数（仅允许数字和正确的分组符）。", "\(field) must be a valid non-negative integer.")
        case let .overflow(field): return L("\(field)数值过大，已拒绝应用。", "\(field) value is too large and was rejected.")
        }
    }
}
