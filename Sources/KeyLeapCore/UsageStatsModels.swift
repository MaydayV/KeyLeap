import Foundation

public enum DailyUsageEventKind: String, CaseIterable, Sendable {
    case copy
    case paste
    case screenshot
}

public enum UsageHeatmapMetric: String, CaseIterable, Identifiable, Sendable {
    case all
    case copy
    case paste
    case screenshot

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: return L("全部", "All")
        case .copy: return L("复制", "Copy")
        case .paste: return L("粘贴", "Paste")
        case .screenshot: return L("截图", "Shot")
        }
    }
}

public struct DailyUsageRecord: Equatable, Sendable {
    public let day: String
    public let copyCount: Int
    public let pasteCount: Int
    public let screenshotCount: Int

    public var totalCount: Int {
        copyCount + pasteCount + screenshotCount
    }

    public init(day: String, copyCount: Int = 0, pasteCount: Int = 0, screenshotCount: Int = 0) {
        self.day = day
        self.copyCount = max(0, copyCount)
        self.pasteCount = max(0, pasteCount)
        self.screenshotCount = max(0, screenshotCount)
    }

    public func count(for metric: UsageHeatmapMetric) -> Int {
        switch metric {
        case .all: return totalCount
        case .copy: return copyCount
        case .paste: return pasteCount
        case .screenshot: return screenshotCount
        }
    }
}

public struct UsageHeatmapCell: Equatable, Identifiable, Sendable {
    public let day: String
    public let count: Int
    public let copyCount: Int
    public let pasteCount: Int
    public let screenshotCount: Int
    public let level: Int
    public let isFuture: Bool

    public var id: String { day }
}

public struct UsageHeatmapMonthLabel: Equatable, Identifiable, Sendable {
    public let weekIndex: Int
    public let title: String

    public var id: Int { weekIndex }
}

public struct UsageHeatmapSummary: Equatable, Sendable {
    public static let weekCount = 53
    public static let daysPerWeek = 7

    public let metric: UsageHeatmapMetric
    public let todayCount: Int
    public let last7DaysCount: Int
    public let currentStreakDays: Int
    public let totalCount: Int
    public let maxDailyCount: Int
    public let weeks: [[UsageHeatmapCell]]
    public let monthLabels: [UsageHeatmapMonthLabel]

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func intensityLevel(count: Int, maxCount: Int) -> Int {
        guard count > 0, maxCount > 0 else { return 0 }
        let ratio = Double(count) / Double(maxCount)
        if ratio >= 0.75 { return 4 }
        if ratio >= 0.50 { return 3 }
        if ratio >= 0.25 { return 2 }
        return 1
    }

    public static func build(
        records: [DailyUsageRecord],
        metric: UsageHeatmapMetric,
        referenceDate: Date = Date(),
        calendar baseCalendar: Calendar = .current
    ) -> UsageHeatmapSummary {
        var cal = baseCalendar
        cal.firstWeekday = 2

        let todayStart = cal.startOfDay(for: referenceDate)
        let weekday = cal.component(.weekday, from: todayStart)
        let todayRow = (weekday + 5) % 7
        let currentWeekMonday = cal.date(byAdding: .day, value: -todayRow, to: todayStart) ?? todayStart
        let gridStart = cal.date(byAdding: .day, value: -(weekCount - 1) * daysPerWeek, to: currentWeekMonday) ?? todayStart

        var byDay: [String: DailyUsageRecord] = [:]
        byDay.reserveCapacity(records.count)
        for rec in records {
            byDay[rec.day] = rec
        }

        let gridMax = byDay.values.reduce(0) { max($0, $1.count(for: metric)) }
        let total = byDay.values.reduce(0) { $0 + $1.count(for: metric) }

        let todayKey = dayKey(for: todayStart, calendar: cal)
        let todayCount = byDay[todayKey]?.count(for: metric) ?? 0

        var last7 = 0
        for offset in 0..<7 {
            if let d = cal.date(byAdding: .day, value: -offset, to: todayStart) {
                last7 += byDay[dayKey(for: d, calendar: cal)]?.count(for: metric) ?? 0
            }
        }

        var streak = 0
        var cursorOffset = (byDay[todayKey]?.count(for: metric) ?? 0) > 0 ? 0 : -1
        while let d = cal.date(byAdding: .day, value: cursorOffset, to: todayStart) {
            let c = byDay[dayKey(for: d, calendar: cal)]?.count(for: metric) ?? 0
            if c > 0 {
                streak += 1
                cursorOffset -= 1
            } else {
                break
            }
        }

        var weeks: [[UsageHeatmapCell]] = []
        weeks.reserveCapacity(weekCount)
        var months: [UsageHeatmapMonthLabel] = []
        var lastMonth: Int?
        var lastLabelWeek = -10

        for weekIdx in 0..<weekCount {
            var column: [UsageHeatmapCell] = []
            column.reserveCapacity(daysPerWeek)
            var columnLabelDate: Date?

            for row in 0..<daysPerWeek {
                let offset = weekIdx * daysPerWeek + row
                let date = cal.date(byAdding: .day, value: offset, to: gridStart) ?? todayStart
                let key = dayKey(for: date, calendar: cal)
                let isFuture = date > todayStart
                if columnLabelDate == nil, !isFuture {
                    columnLabelDate = date
                }
                let rec = byDay[key]
                let value = isFuture ? 0 : (rec?.count(for: metric) ?? 0)
                let level = isFuture ? 0 : intensityLevel(count: value, maxCount: gridMax)
                column.append(
                    UsageHeatmapCell(
                        day: key,
                        count: value,
                        copyCount: rec?.copyCount ?? 0,
                        pasteCount: rec?.pasteCount ?? 0,
                        screenshotCount: rec?.screenshotCount ?? 0,
                        level: level,
                        isFuture: isFuture
                    )
                )
            }

            if let labelDate = columnLabelDate {
                let m = cal.component(.month, from: labelDate)
                if m != lastMonth, weekIdx - lastLabelWeek >= 2 {
                    months.append(UsageHeatmapMonthLabel(weekIndex: weekIdx, title: monthShortName(m)))
                    lastLabelWeek = weekIdx
                }
                lastMonth = m
            }
            weeks.append(column)
        }

        return UsageHeatmapSummary(
            metric: metric,
            todayCount: todayCount,
            last7DaysCount: last7,
            currentStreakDays: streak,
            totalCount: total,
            maxDailyCount: gridMax,
            weeks: weeks,
            monthLabels: months
        )
    }

    private static func monthShortName(_ month: Int) -> String {
        switch month {
        case 1: return L("1月", "Jan")
        case 2: return L("2月", "Feb")
        case 3: return L("3月", "Mar")
        case 4: return L("4月", "Apr")
        case 5: return L("5月", "May")
        case 6: return L("6月", "Jun")
        case 7: return L("7月", "Jul")
        case 8: return L("8月", "Aug")
        case 9: return L("9月", "Sep")
        case 10: return L("10月", "Oct")
        case 11: return L("11月", "Nov")
        case 12: return L("12月", "Dec")
        default: return "\(month)"
        }
    }
}
