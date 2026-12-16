import Foundation

public enum SystemMonitorNetworkUnit: String, Codable, CaseIterable, Sendable {
    case bytes
    case bits
}

public enum SystemMonitorMenuBarLabelStyle: String, Codable, CaseIterable, Sendable {
    case iconAndValue
    case miniCharts
    case compact

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        switch raw {
        case Self.miniCharts.rawValue:
            self = .miniCharts
        case Self.compact.rawValue:
            self = .compact
        default:
            self = .iconAndValue
        }
    }
}

public struct SystemMonitorSettings: Codable, Equatable, Sendable {
    public static let minimumRefreshIntervalSeconds: Double = 1.0
    public static let maximumRefreshIntervalSeconds: Double = 30.0
    public static let defaultRefreshIntervalSeconds: Double = 2.0
    public static let defaultTopProcessCount: Int = 3

    public var isEnabledInPopover: Bool = true
    public var showCPUInPopover: Bool = true
    public var showRAMInPopover: Bool = true
    public var showNetworkInPopover: Bool = true
    public var showDiskInPopover: Bool = true
    public var topProcessCount: Int = defaultTopProcessCount
    public var showCPUInMenuBar: Bool = false
    public var showRAMInMenuBar: Bool = false
    public var showNetworkInMenuBar: Bool = false
    public var showDiskInMenuBar: Bool = false
    public var menuBarLabelStyle: SystemMonitorMenuBarLabelStyle = .iconAndValue
    public var networkUnit: SystemMonitorNetworkUnit = .bytes
    public var refreshIntervalSeconds: Double = defaultRefreshIntervalSeconds

    public static let `default` = SystemMonitorSettings()

    public var enabledPopoverMetrics: [SystemMonitorMetric] {
        var result: [SystemMonitorMetric] = []
        if showCPUInPopover { result.append(.cpu) }
        if showRAMInPopover { result.append(.ram) }
        if showNetworkInPopover { result.append(.network) }
        if showDiskInPopover { result.append(.disk) }
        return result
    }

    public var hasAnyPopoverMetric: Bool {
        isEnabledInPopover && !enabledPopoverMetrics.isEmpty
    }

    public var showsAnyMenuBarMetric: Bool {
        showCPUInMenuBar || showRAMInMenuBar || showNetworkInMenuBar || showDiskInMenuBar
    }

    public var clampedRefreshInterval: TimeInterval {
        Self.clampRefreshInterval(refreshIntervalSeconds)
    }

    public static func clampRefreshInterval(_ value: Double) -> TimeInterval {
        guard value.isFinite else { return defaultRefreshIntervalSeconds }
        return min(max(value, minimumRefreshIntervalSeconds), maximumRefreshIntervalSeconds)
    }

    public static func clampTopProcessCount(_ value: Int) -> Int {
        value >= 5 ? 5 : 3
    }

    private enum CodingKeys: String, CodingKey {
        case isEnabledInPopover
        case showCPUInPopover
        case showRAMInPopover
        case showNetworkInPopover
        case showDiskInPopover
        case topProcessCount
        case showCPUInMenuBar
        case showRAMInMenuBar
        case showNetworkInMenuBar
        case showDiskInMenuBar
        case menuBarLabelStyle
        case networkUnit
        case refreshIntervalSeconds
    }

    public init(
        isEnabledInPopover: Bool = true,
        showCPUInPopover: Bool = true,
        showRAMInPopover: Bool = true,
        showNetworkInPopover: Bool = true,
        showDiskInPopover: Bool = true,
        topProcessCount: Int = defaultTopProcessCount,
        showCPUInMenuBar: Bool = false,
        showRAMInMenuBar: Bool = false,
        showNetworkInMenuBar: Bool = false,
        showDiskInMenuBar: Bool = false,
        menuBarLabelStyle: SystemMonitorMenuBarLabelStyle = .iconAndValue,
        networkUnit: SystemMonitorNetworkUnit = .bytes,
        refreshIntervalSeconds: Double = defaultRefreshIntervalSeconds
    ) {
        self.isEnabledInPopover = isEnabledInPopover
        self.showCPUInPopover = showCPUInPopover
        self.showRAMInPopover = showRAMInPopover
        self.showNetworkInPopover = showNetworkInPopover
        self.showDiskInPopover = showDiskInPopover
        self.topProcessCount = Self.clampTopProcessCount(topProcessCount)
        self.showCPUInMenuBar = showCPUInMenuBar
        self.showRAMInMenuBar = showRAMInMenuBar
        self.showNetworkInMenuBar = showNetworkInMenuBar
        self.showDiskInMenuBar = showDiskInMenuBar
        self.menuBarLabelStyle = menuBarLabelStyle
        self.networkUnit = networkUnit
        self.refreshIntervalSeconds = Self.clampRefreshInterval(refreshIntervalSeconds)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        let rawInterval = try container.decodeIfPresent(Double.self, forKey: .refreshIntervalSeconds)
            ?? defaults.refreshIntervalSeconds
        self.init(
            isEnabledInPopover: try container.decodeIfPresent(Bool.self, forKey: .isEnabledInPopover)
                ?? defaults.isEnabledInPopover,
            showCPUInPopover: try container.decodeIfPresent(Bool.self, forKey: .showCPUInPopover)
                ?? defaults.showCPUInPopover,
            showRAMInPopover: try container.decodeIfPresent(Bool.self, forKey: .showRAMInPopover)
                ?? defaults.showRAMInPopover,
            showNetworkInPopover: try container.decodeIfPresent(Bool.self, forKey: .showNetworkInPopover)
                ?? defaults.showNetworkInPopover,
            showDiskInPopover: try container.decodeIfPresent(Bool.self, forKey: .showDiskInPopover)
                ?? defaults.showDiskInPopover,
            topProcessCount: try container.decodeIfPresent(Int.self, forKey: .topProcessCount)
                ?? defaults.topProcessCount,
            showCPUInMenuBar: try container.decodeIfPresent(Bool.self, forKey: .showCPUInMenuBar)
                ?? defaults.showCPUInMenuBar,
            showRAMInMenuBar: try container.decodeIfPresent(Bool.self, forKey: .showRAMInMenuBar)
                ?? defaults.showRAMInMenuBar,
            showNetworkInMenuBar: try container.decodeIfPresent(Bool.self, forKey: .showNetworkInMenuBar)
                ?? defaults.showNetworkInMenuBar,
            showDiskInMenuBar: try container.decodeIfPresent(Bool.self, forKey: .showDiskInMenuBar)
                ?? defaults.showDiskInMenuBar,
            menuBarLabelStyle: try container.decodeIfPresent(SystemMonitorMenuBarLabelStyle.self, forKey: .menuBarLabelStyle)
                ?? defaults.menuBarLabelStyle,
            networkUnit: try container.decodeIfPresent(SystemMonitorNetworkUnit.self, forKey: .networkUnit)
                ?? defaults.networkUnit,
            refreshIntervalSeconds: rawInterval
        )
    }
}

public enum SystemMonitorMetric: String, CaseIterable, Identifiable, Sendable {
    case cpu
    case ram
    case network
    case disk

    public var id: String { rawValue }
}

public enum MemoryPressureLevel: Int, Equatable, Sendable {
    case normal = 1
    case warning = 2
    case critical = 4

    public var title: String {
        switch self {
        case .normal: return L("正常", "Normal")
        case .warning: return L("偏高", "Warning")
        case .critical: return L("紧张", "Critical")
        }
    }
}

public struct MonitorProcessItem: Equatable, Identifiable, Sendable {
    public let pid: Int32
    public let name: String
    public let valueText: String

    public var id: Int32 { pid }

    public init(pid: Int32, name: String, valueText: String) {
        self.pid = pid
        self.name = name
        self.valueText = valueText
    }
}

public struct CPUStats: Equatable, Sendable {
    public var totalPercent: Double = 0
    public var userPercent: Double = 0
    public var systemPercent: Double = 0
    public var history: [Double] = []
    public var topProcesses: [MonitorProcessItem] = []

    public init(
        totalPercent: Double = 0,
        userPercent: Double = 0,
        systemPercent: Double = 0,
        history: [Double] = [],
        topProcesses: [MonitorProcessItem] = []
    ) {
        self.totalPercent = totalPercent
        self.userPercent = userPercent
        self.systemPercent = systemPercent
        self.history = history
        self.topProcesses = topProcesses
    }
}

public struct RAMStats: Equatable, Sendable {
    public var usedBytes: UInt64 = 0
    public var totalBytes: UInt64 = 0
    public var swapUsedBytes: UInt64 = 0
    public var pressure: MemoryPressureLevel = .normal
    public var history: [Double] = []
    public var topProcesses: [MonitorProcessItem] = []

    public var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, max(0, (Double(usedBytes) / Double(totalBytes)) * 100))
    }

    public init(
        usedBytes: UInt64 = 0,
        totalBytes: UInt64 = 0,
        swapUsedBytes: UInt64 = 0,
        pressure: MemoryPressureLevel = .normal,
        history: [Double] = [],
        topProcesses: [MonitorProcessItem] = []
    ) {
        self.usedBytes = usedBytes
        self.totalBytes = totalBytes
        self.swapUsedBytes = swapUsedBytes
        self.pressure = pressure
        self.history = history
        self.topProcesses = topProcesses
    }
}

public struct NetworkStats: Equatable, Sendable {
    public var downloadBytesPerSec: Double = 0
    public var uploadBytesPerSec: Double = 0
    public var downloadHistory: [Double] = []
    public var uploadHistory: [Double] = []
    public var interfaceName: String = "-"
    public var localIP: String?

    public init(
        downloadBytesPerSec: Double = 0,
        uploadBytesPerSec: Double = 0,
        downloadHistory: [Double] = [],
        uploadHistory: [Double] = [],
        interfaceName: String = "-",
        localIP: String? = nil
    ) {
        self.downloadBytesPerSec = downloadBytesPerSec
        self.uploadBytesPerSec = uploadBytesPerSec
        self.downloadHistory = downloadHistory
        self.uploadHistory = uploadHistory
        self.interfaceName = interfaceName
        self.localIP = localIP
    }
}

public struct DiskStats: Equatable, Sendable {
    public var usedBytes: UInt64 = 0
    public var freeBytes: UInt64 = 0
    public var totalBytes: UInt64 = 0
    public var readBytesPerSec: Double = 0
    public var writeBytesPerSec: Double = 0

    public var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, max(0, (Double(usedBytes) / Double(totalBytes)) * 100))
    }

    public init(
        usedBytes: UInt64 = 0,
        freeBytes: UInt64 = 0,
        totalBytes: UInt64 = 0,
        readBytesPerSec: Double = 0,
        writeBytesPerSec: Double = 0
    ) {
        self.usedBytes = usedBytes
        self.freeBytes = freeBytes
        self.totalBytes = totalBytes
        self.readBytesPerSec = readBytesPerSec
        self.writeBytesPerSec = writeBytesPerSec
    }
}

public struct SystemMonitorSnapshot: Equatable, Sendable {
    public var cpu = CPUStats()
    public var ram = RAMStats()
    public var network = NetworkStats()
    public var disk = DiskStats()

    public init(
        cpu: CPUStats = CPUStats(),
        ram: RAMStats = RAMStats(),
        network: NetworkStats = NetworkStats(),
        disk: DiskStats = DiskStats()
    ) {
        self.cpu = cpu
        self.ram = ram
        self.network = network
        self.disk = disk
    }
}

/// 量化后的菜单栏渲染载荷：仅包含实际可见的取整数值或格式化文本，确保相同显示内容不触发无意义重绘。
public struct SystemMonitorMenuBarPayload: Equatable, Sendable {
    public let showCPU: Bool
    public let cpuPercent: Int
    public let cpuBarLevels: [Int]

    public let showRAM: Bool
    public let ramPercent: Int
    public let ramRingStep: Int

    public let showNetwork: Bool
    public let networkUpText: String
    public let networkDownText: String

    public let showDisk: Bool
    public let diskFreeText: String
    public let diskRingStep: Int

    public let labelStyle: SystemMonitorMenuBarLabelStyle

    public init(settings: SystemMonitorSettings, snapshot: SystemMonitorSnapshot) {
        self.labelStyle = settings.menuBarLabelStyle
        self.showCPU = settings.showCPUInMenuBar
        self.cpuPercent = settings.showCPUInMenuBar ? Int(snapshot.cpu.totalPercent.rounded()) : 0
        if settings.showCPUInMenuBar, settings.menuBarLabelStyle == .miniCharts {
            let barCount = 5
            let raw = snapshot.cpu.history.count >= barCount
                ? Array(snapshot.cpu.history.suffix(barCount))
                : Array(repeating: 0.0, count: barCount - snapshot.cpu.history.count) + (snapshot.cpu.history.isEmpty ? [snapshot.cpu.totalPercent] : snapshot.cpu.history)
            self.cpuBarLevels = raw.map { val in
                let clamped = min(100, max(0, val.isFinite ? val : 0))
                return Int((clamped / 5.0).rounded())
            }
        } else {
            self.cpuBarLevels = []
        }

        self.showRAM = settings.showRAMInMenuBar
        self.ramPercent = settings.showRAMInMenuBar ? Int(snapshot.ram.usagePercent.rounded()) : 0
        self.ramRingStep = (settings.showRAMInMenuBar && settings.menuBarLabelStyle == .miniCharts)
            ? Int((min(100, max(0, snapshot.ram.usagePercent)) / 5.0).rounded())
            : 0

        self.showNetwork = settings.showNetworkInMenuBar
        if settings.showNetworkInMenuBar {
            self.networkUpText = "↑\(SystemMonitorFormatting.formatRate(bytesPerSecond: snapshot.network.uploadBytesPerSec, compact: true, unit: settings.networkUnit))"
            self.networkDownText = "↓\(SystemMonitorFormatting.formatRate(bytesPerSecond: snapshot.network.downloadBytesPerSec, compact: true, unit: settings.networkUnit))"
        } else {
            self.networkUpText = ""
            self.networkDownText = ""
        }

        self.showDisk = settings.showDiskInMenuBar
        self.diskFreeText = settings.showDiskInMenuBar
            ? SystemMonitorFormatting.formatDiskCapacity(snapshot.disk.freeBytes, compact: true)
            : ""
        self.diskRingStep = (settings.showDiskInMenuBar && settings.menuBarLabelStyle == .miniCharts)
            ? Int((min(100, max(0, snapshot.disk.usagePercent)) / 5.0).rounded())
            : 0
    }
}

public enum SystemMonitorFormatting {
    public static func formatRate(
        bytesPerSecond: Double,
        compact: Bool = false,
        unit: SystemMonitorNetworkUnit = .bytes
    ) -> String {
        let clamped = max(0, bytesPerSecond.isFinite ? bytesPerSecond : 0)
        switch unit {
        case .bytes:
            if clamped < 1024 {
                return compact ? "0K" : "0 KB/s"
            }
            let kb = clamped / 1024.0
            if kb < 1024.0 {
                let rounded = Int(kb.rounded())
                return compact ? "\(rounded)K" : "\(rounded) KB/s"
            }
            let mb = kb / 1024.0
            if mb < 1024.0 {
                let text = mb >= 100 ? "\(Int(mb.rounded()))" : String(format: "%.1f", mb)
                return compact ? "\(text)M" : "\(text) MB/s"
            }
            let gb = mb / 1024.0
            let text = String(format: "%.1f", gb)
            return compact ? "\(text)G" : "\(text) GB/s"

        case .bits:
            let bitsPerSecond = clamped * 8.0
            if bitsPerSecond < 1000 {
                return compact ? "0b" : "0 bps"
            }
            let kbps = bitsPerSecond / 1000.0
            if kbps < 1000.0 {
                let rounded = Int(kbps.rounded())
                return compact ? "\(rounded)K" : "\(rounded) Kbps"
            }
            let mbps = kbps / 1000.0
            if mbps < 1000.0 {
                let text = mbps >= 100 ? "\(Int(mbps.rounded()))" : String(format: "%.1f", mbps)
                return compact ? "\(text)M" : "\(text) Mbps"
            }
            let gbps = mbps / 1000.0
            let text = String(format: "%.1f", gbps)
            return compact ? "\(text)G" : "\(text) Gbps"
        }
    }

    public static func formatGigabytes(_ bytes: UInt64, compact: Bool = false) -> String {
        let gb = Double(bytes) / 1_073_741_824.0
        let number = gb >= 100 ? String(format: "%.0f", gb) : String(format: "%.1f", gb)
        return compact ? "\(number)G" : "\(number) GB"
    }

    public static func formatMemoryPair(usedBytes: UInt64, totalBytes: UInt64) -> String {
        let usedGB = Double(usedBytes) / 1_073_741_824.0
        let totalGB = Double(totalBytes) / 1_073_741_824.0
        let usedText = usedGB >= 100 ? String(format: "%.0f", usedGB) : String(format: "%.1f", usedGB)
        let totalText: String = if totalGB > 0, abs(totalGB - totalGB.rounded()) < 0.05 {
            "\(Int(totalGB.rounded()))"
        } else {
            String(format: "%.1f", totalGB)
        }
        return "\(usedText) / \(totalText) GB"
    }

    public static func formatDiskCapacity(_ bytes: UInt64, compact: Bool = false) -> String {
        if bytes >= 1_000_000_000_000 {
            let tb = Double(bytes) / 1_000_000_000_000.0
            let number = (tb >= 10 || abs(tb - tb.rounded()) < 0.05)
                ? "\(Int(tb.rounded()))"
                : String(format: "%.1f", tb)
            return compact ? "\(number)T" : "\(number) TB"
        }
        let gb = Double(bytes) / 1_000_000_000.0
        let number = gb >= 100 ? "\(Int(gb.rounded()))" : String(format: "%.1f", gb)
        return compact ? "\(number)G" : "\(number) GB"
    }

    public static func menuBarSummary(
        settings: SystemMonitorSettings,
        snapshot: SystemMonitorSnapshot
    ) -> String? {
        guard settings.showsAnyMenuBarMetric else { return nil }
        var parts: [String] = []
        let compact = settings.menuBarLabelStyle == .compact
        if settings.showCPUInMenuBar {
            let pct = Int(snapshot.cpu.totalPercent.rounded())
            parts.append(compact ? "\(pct)%" : "CPU \(pct)%")
        }
        if settings.showRAMInMenuBar {
            let pct = Int(snapshot.ram.usagePercent.rounded())
            parts.append(compact ? "\(pct)%" : "RAM \(pct)%")
        }
        if settings.showNetworkInMenuBar {
            let down = formatRate(bytesPerSecond: snapshot.network.downloadBytesPerSec, compact: true, unit: settings.networkUnit)
            let up = formatRate(bytesPerSecond: snapshot.network.uploadBytesPerSec, compact: true, unit: settings.networkUnit)
            parts.append("↓\(down) ↑\(up)")
        }
        if settings.showDiskInMenuBar {
            parts.append(formatDiskCapacity(snapshot.disk.freeBytes, compact: compact))
        }
        return parts.joined(separator: "  ")
    }
}
