import AppKit
import KeyLeapCore
import SwiftUI

struct UsageHeatmapCardView: View {
    let records: [DailyUsageRecord]

    @State private var selectedMetric: UsageHeatmapMetric = .all
    @State private var hoveredCell: UsageHeatmapCell?
    @State private var summary: UsageHeatmapSummary = UsageHeatmapSummary.build(records: [], metric: .all)

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let currentSummary = summary
        SettingsGroup(title: L("使用统计", "Usage Statistics")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    Text(L("最近 53 周每日活跃度", "Daily activity over the last 53 weeks"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(PanelDesign.textSecondary)

                    Spacer(minLength: 8)

                    Picker("", selection: $selectedMetric) {
                        ForEach(UsageHeatmapMetric.allCases) { metric in
                            Text(metric.title).tag(metric)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()
                    .fixedSize()
                }

                heatmapGrid(summary: currentSummary)
                    .frame(height: 96)

                HStack(alignment: .center, spacing: 8) {
                    footerStatusText(summary: currentSummary)
                    Spacer(minLength: 8)
                    legendView
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .onAppear {
            summary = UsageHeatmapSummary.build(records: records, metric: selectedMetric)
        }
        .onChange(of: records) { _, nextRecords in
            summary = UsageHeatmapSummary.build(records: nextRecords, metric: selectedMetric)
        }
        .onChange(of: selectedMetric) { _, nextMetric in
            summary = UsageHeatmapSummary.build(records: records, metric: nextMetric)
        }
    }

    @ViewBuilder
    private func heatmapGrid(summary: UsageHeatmapSummary) -> some View {
        GeometryReader { proxy in
            let totalWidth = max(240, proxy.size.width)
            let weekdayWidth: CGFloat = 28
            let gapAfterLabel: CGFloat = 6
            let gridAvailWidth = max(160, totalWidth - weekdayWidth - gapAfterLabel)
            let cols = CGFloat(UsageHeatmapSummary.weekCount)
            let baseSpacing: CGFloat = gridAvailWidth >= 460 ? 2.0 : 1.5
            // Snap cellSize to 0.5pt (exact Retina physical pixels) instead of integer floor,
            // preventing ~40-50pt wasted right-side gap across 53 columns.
            let rawCell = (gridAvailWidth - (cols - 1) * baseSpacing) / cols
            let cellSize = max(5.0, min(9.0, floor(rawCell * 2.0) / 2.0))
            // Distribute any sub-pixel remainder evenly across inter-column spacing (capped at 2.5pt)
            // so the 53-week grid aligns cleanly from left to right edge; if wider than max cap, center the whole block.
            let idealSpacing = (gridAvailWidth - cols * cellSize) / max(1, cols - 1)
            let spacing = max(1.5, min(2.5, idealSpacing))
            let step = cellSize + spacing
            let gridWidth = cols * cellSize + (cols - 1) * spacing
            let gridHeight = 7 * cellSize + 6 * spacing
            let monthHeight: CGFloat = 14
            let gridTopOffset: CGFloat = monthHeight + 4
            let contentWidth = weekdayWidth + gapAfterLabel + gridWidth
            let contentHeight = gridTopOffset + gridHeight
            let originX = max(0, (totalWidth - contentWidth) * 0.5)
            let originY = max(0, (proxy.size.height - contentHeight) * 0.5)
            let gridOriginX = originX + weekdayWidth + gapAfterLabel
            let gridOriginY = originY + gridTopOffset

            ZStack(alignment: .topLeading) {
                // 月份刻度
                ForEach(summary.monthLabels) { item in
                    let x = gridOriginX + CGFloat(item.weekIndex) * step
                    if x + 18 <= gridOriginX + gridWidth + 4 {
                        Text(item.title)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(PanelDesign.textMuted)
                            .position(x: x + 10, y: originY + monthHeight * 0.5)
                    }
                }

                // 星期刻度
                let weekdayLabels: [(Int, String)] = [
                    (0, L("周一", "Mon")),
                    (2, L("周三", "Wed")),
                    (4, L("周五", "Fri")),
                    (6, L("周日", "Sun"))
                ]
                ForEach(weekdayLabels, id: \.0) { row, label in
                    let y = gridOriginY + CGFloat(row) * step + cellSize * 0.5
                    Text(label)
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(PanelDesign.textMuted)
                        .frame(width: weekdayWidth, alignment: .leading)
                        .position(x: originX + weekdayWidth * 0.5, y: y)
                }

                // 53 × 7 热力方格画布
                Canvas { context, _ in
                    let corner = max(1.5, cellSize * 0.24)
                    for (weekIdx, column) in summary.weeks.enumerated() {
                        for (rowIdx, cell) in column.enumerated() {
                            guard !cell.isFuture else { continue }
                            let rect = CGRect(
                                x: CGFloat(weekIdx) * step,
                                y: CGFloat(rowIdx) * step,
                                width: cellSize,
                                height: cellSize
                            )
                            let path = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
                            context.fill(path, with: .color(cellColor(level: cell.level)))
                            if hoveredCell?.id == cell.id {
                                context.stroke(
                                    path,
                                    with: .color(PanelDesign.textPrimary.opacity(0.65)),
                                    lineWidth: 1.0
                                )
                            }
                        }
                    }
                }
                .frame(width: gridWidth, height: gridHeight)
                .offset(x: gridOriginX, y: gridOriginY)
                .onContinuousHover { phase in
                    let nextHovered: UsageHeatmapCell?
                    switch phase {
                    case let .active(location):
                        let col = Int(floor(location.x / step))
                        let row = Int(floor(location.y / step))
                        if col >= 0, col < summary.weeks.count,
                           row >= 0, row < summary.weeks[col].count {
                            let candidate = summary.weeks[col][row]
                            nextHovered = candidate.isFuture ? nil : candidate
                        } else {
                            nextHovered = nil
                        }
                    case .ended:
                        nextHovered = nil
                    }
                    if hoveredCell?.id != nextHovered?.id {
                        hoveredCell = nextHovered
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func footerStatusText(summary: UsageHeatmapSummary) -> some View {
        if let hovered = hoveredCell {
            Text(
                "\(hovered.day) · \(L("复制", "Copy")) \(hovered.copyCount) · \(L("粘贴", "Paste")) \(hovered.pasteCount) · \(L("截图", "Shot")) \(hovered.screenshotCount)"
            )
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(PanelDesign.textPrimary)
            .lineLimit(1)
        } else {
            Text(
                L(
                    "今日 \(summary.todayCount) · 近 7 天 \(summary.last7DaysCount) · 连续 \(summary.currentStreakDays) 天 · 累计 \(summary.totalCount)",
                    "Today \(summary.todayCount) · 7d \(summary.last7DaysCount) · Streak \(summary.currentStreakDays)d · Total \(summary.totalCount)"
                )
            )
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(PanelDesign.textMuted)
            .lineLimit(1)
        }
    }

    private var legendView: some View {
        HStack(spacing: 4) {
            Text(L("少", "Less"))
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(PanelDesign.textMuted)

            ForEach(0..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(cellColor(level: level))
                    .frame(width: 9, height: 9)
            }

            Text(L("多", "More"))
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(PanelDesign.textMuted)
        }
    }

    private func cellColor(level: Int) -> Color {
        let baseBlue = Color(nsColor: .systemBlue)
        let isDark = colorScheme == .dark
        switch level {
        case 1: return baseBlue.opacity(isDark ? 0.34 : 0.24)
        case 2: return baseBlue.opacity(isDark ? 0.56 : 0.48)
        case 3: return baseBlue.opacity(isDark ? 0.78 : 0.74)
        case 4: return baseBlue
        default:
            return isDark ? Color.white.opacity(0.065) : Color.black.opacity(0.055)
        }
    }
}
