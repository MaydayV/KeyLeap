import AppKit
import Combine
import Darwin
import Foundation
import IOKit
import KeyLeapCore

/// 系统资源实时监控控制器：仅在控制中心弹窗打开或用户开启菜单栏实时指标时采样，空闲 0 功耗。
@MainActor
final class SystemMonitorEngine: ObservableObject {
    @Published private(set) var snapshot = SystemMonitorSnapshot()
    @Published private(set) var menuBarSummaryText: String?
    @Published private(set) var menuBarDisplayPayload: SystemMonitorMenuBarPayload?
    @Published var expandedMetric: SystemMonitorMetric? {
        didSet {
            if expandedMetric == .cpu || expandedMetric == .ram, isPopoverVisible {
                triggerSample()
            }
        }
    }

    private let sampler = SystemMonitorSampler()
    private var settings: SystemMonitorSettings = .default
    private var isPopoverVisible = false
    private var isSystemSuspended = false
    private var timerTask: Task<Void, Never>?
    private var timerInterval: TimeInterval = 0
    private var sampleTask: Task<Void, Never>?
    private nonisolated(unsafe) var workspaceObservers: [NSObjectProtocol] = []

    init() {
        installWorkspaceObservers()
    }

    deinit {
        timerTask?.cancel()
        sampleTask?.cancel()
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
    }

    private func installWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let events: [(Notification.Name, @MainActor (SystemMonitorEngine) -> Void)] = [
            (NSWorkspace.screensDidSleepNotification, { $0.setSystemSuspended(true) }),
            (NSWorkspace.sessionDidResignActiveNotification, { $0.setSystemSuspended(true) }),
            (NSWorkspace.screensDidWakeNotification, { $0.setSystemSuspended(false) }),
            (NSWorkspace.sessionDidBecomeActiveNotification, { $0.setSystemSuspended(false) })
        ]
        workspaceObservers = events.map { name, action in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    action(self)
                }
            }
        }
    }

    private func setSystemSuspended(_ suspended: Bool) {
        guard isSystemSuspended != suspended else { return }
        isSystemSuspended = suspended
        if suspended {
            timerTask?.cancel()
            timerTask = nil
            timerInterval = 0
            sampleTask?.cancel()
            sampleTask = nil
        } else {
            Task { await sampler.resetRateBaselines() }
            reconcileSampling(triggerImmediately: true)
        }
    }

    func setPopoverVisible(_ visible: Bool) {
        guard isPopoverVisible != visible else { return }
        isPopoverVisible = visible
        if !visible {
            expandedMetric = nil
        }
        reconcileSampling(triggerImmediately: visible && settings.hasAnyPopoverMetric)
    }

    func applySettings(_ newSettings: SystemMonitorSettings) {
        let wasTrackingMenuBar = settings.showsAnyMenuBarMetric
        settings = newSettings
        if let expanded = expandedMetric, !newSettings.enabledPopoverMetrics.contains(expanded) {
            expandedMetric = nil
        }
        let shouldTrigger = (isPopoverVisible && newSettings.hasAnyPopoverMetric)
            || (!wasTrackingMenuBar && newSettings.showsAnyMenuBarMetric)
        reconcileSampling(triggerImmediately: shouldTrigger)
        updateMenuBarSummary()
    }

    private var shouldSampleInPopover: Bool {
        isPopoverVisible && settings.hasAnyPopoverMetric
    }

    private var isActive: Bool {
        !isSystemSuspended && (shouldSampleInPopover || settings.showsAnyMenuBarMetric)
    }

    private func reconcileSampling(triggerImmediately: Bool) {
        guard isActive else {
            timerTask?.cancel()
            timerTask = nil
            timerInterval = 0
            sampleTask?.cancel()
            sampleTask = nil
            if !(settings.showsAnyMenuBarMetric && isSystemSuspended) {
                if !settings.showsAnyMenuBarMetric {
                    menuBarSummaryText = nil
                    menuBarDisplayPayload = nil
                }
            }
            return
        }

        let desiredInterval: TimeInterval = shouldSampleInPopover ? 1.0 : settings.clampedRefreshInterval
        if timerTask == nil || abs(timerInterval - desiredInterval) > 0.05 {
            timerTask?.cancel()
            timerInterval = desiredInterval
            timerTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(desiredInterval))
                    guard !Task.isCancelled, let self, self.isActive else { break }
                    self.triggerSample()
                }
            }
        }

        if triggerImmediately {
            triggerSample()
        }
    }

    private func triggerSample() {
        guard isActive else { return }
        guard sampleTask == nil else { return }
        let expanded = shouldSampleInPopover ? expandedMetric : nil
        let processLimit = settings.topProcessCount
        var active = Set<SystemMonitorMetric>()
        if shouldSampleInPopover {
            active.formUnion(settings.enabledPopoverMetrics)
        }
        if settings.showCPUInMenuBar { active.insert(.cpu) }
        if settings.showRAMInMenuBar { active.insert(.ram) }
        if settings.showNetworkInMenuBar { active.insert(.network) }
        if settings.showDiskInMenuBar { active.insert(.disk) }

        let sampler = self.sampler
        sampleTask = Task { @MainActor [weak self] in
            defer { self?.sampleTask = nil }
            let next = await sampler.sample(
                activeMetrics: active,
                expandedMetric: expanded,
                topProcessLimit: processLimit
            )
            guard let self, !Task.isCancelled, self.isActive else { return }
            self.snapshot = next
            self.updateMenuBarSummary()
        }
    }

    private func updateMenuBarSummary() {
        let next = SystemMonitorFormatting.menuBarSummary(settings: settings, snapshot: snapshot)
        if menuBarSummaryText != next {
            menuBarSummaryText = next
        }
        let nextPayload: SystemMonitorMenuBarPayload? = settings.showsAnyMenuBarMetric
            ? SystemMonitorMenuBarPayload(settings: settings, snapshot: snapshot)
            : nil
        if menuBarDisplayPayload != nextPayload {
            menuBarDisplayPayload = nextPayload
        }
    }
}

/// 后台系统采样器（Mach / BSD / IOKit，零特权守护进程，兼容 Apple Silicon 与 Intel）。
private actor SystemMonitorSampler {
    private static let maxHistoryCount = 24

    private var previousCPU: (user: UInt64, system: UInt64, idle: UInt64)?
    private var previousNet: (inBytes: UInt64, outBytes: UInt64, timestamp: TimeInterval)?
    private var previousDisk: (readBytes: UInt64, writeBytes: UInt64, timestamp: TimeInterval)?

    private var cpuHistory: [Double] = []
    private var ramHistory: [Double] = []
    private var downloadHistory: [Double] = []
    private var uploadHistory: [Double] = []
    private var cachedDiskCapacity: (used: UInt64, free: UInt64, total: UInt64)?
    private var lastDiskCapacityTime: TimeInterval = -100
    private var cachedTopCPU: (items: [MonitorProcessItem], limit: Int, time: TimeInterval)?
    private var cachedTopRAM: (items: [MonitorProcessItem], limit: Int, time: TimeInterval)?

    func resetRateBaselines() {
        previousCPU = nil
        previousNet = nil
        previousDisk = nil
    }

    func sample(
        activeMetrics: Set<SystemMonitorMetric>,
        expandedMetric: SystemMonitorMetric?,
        topProcessLimit: Int
    ) async -> SystemMonitorSnapshot {
        var result = SystemMonitorSnapshot()
        let now = ProcessInfo.processInfo.systemUptime

        if activeMetrics.contains(.cpu) || expandedMetric == .cpu {
            result.cpu = await readCPU(includeTopProcesses: expandedMetric == .cpu, topProcessLimit: topProcessLimit, now: now)
        }
        if activeMetrics.contains(.ram) || expandedMetric == .ram {
            result.ram = await readRAM(includeTopProcesses: expandedMetric == .ram, topProcessLimit: topProcessLimit, now: now)
        }
        if activeMetrics.contains(.network) || expandedMetric == .network {
            result.network = readNetwork(now: now)
        }
        if activeMetrics.contains(.disk) || expandedMetric == .disk {
            result.disk = readDisk(now: now)
        }

        return result
    }

    // MARK: - CPU

    private func readCPU(includeTopProcesses: Bool, topProcessLimit: Int, now: TimeInterval) async -> CPUStats {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let status = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )
        guard status == KERN_SUCCESS, let info = cpuInfo else {
            return CPUStats(history: cpuHistory)
        }
        defer {
            let byteCount = vm_size_t(Int(numCPUInfo) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), byteCount)
        }

        var totalUser: UInt64 = 0
        var totalSystem: UInt64 = 0
        var totalIdle: UInt64 = 0
        let stride = Int(CPU_STATE_MAX)
        for cpu in 0..<Int(numCPUs) {
            let base = cpu * stride
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            let sys = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            totalUser &+= user &+ nice
            totalSystem &+= sys
            totalIdle &+= idle
        }

        var userPct = 0.0
        var sysPct = 0.0
        var totalPct = 0.0

        if let prev = previousCPU {
            let dUser = totalUser >= prev.user ? totalUser - prev.user : 0
            let dSys = totalSystem >= prev.system ? totalSystem - prev.system : 0
            let dIdle = totalIdle >= prev.idle ? totalIdle - prev.idle : 0
            let dTotal = dUser + dSys + dIdle
            if dTotal > 0 {
                userPct = min(100, max(0, (Double(dUser) / Double(dTotal)) * 100))
                sysPct = min(100, max(0, (Double(dSys) / Double(dTotal)) * 100))
                totalPct = min(100, userPct + sysPct)
            }
        }
        previousCPU = (totalUser, totalSystem, totalIdle)

        appendHistory(&cpuHistory, value: totalPct)
        let top = includeTopProcesses
            ? await throttledTopProcesses(byMemory: false, limit: topProcessLimit, now: now)
            : []
        return CPUStats(
            totalPercent: totalPct,
            userPercent: userPct,
            systemPercent: sysPct,
            history: cpuHistory,
            topProcesses: top
        )
    }

    // MARK: - RAM

    private func readRAM(includeTopProcesses: Bool, topProcessLimit: Int, now: TimeInterval) async -> RAMStats {
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        var vmStat = vm_statistics64_data_t()
        let kr = withUnsafeMutablePointer(to: &vmStat) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let ps = UInt64(max(pageSize, 4096))

        var usedBytes: UInt64 = 0
        if kr == KERN_SUCCESS {
            let active = UInt64(vmStat.active_count)
            let wired = UInt64(vmStat.wire_count)
            let compressed = UInt64(vmStat.compressor_page_count)
            usedBytes = min(totalBytes, (active &+ wired &+ compressed) &* ps)
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let swapUsedBytes: UInt64 = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0
            ? UInt64(swap.xsu_used)
            : 0

        var pressureRaw: Int32 = 1
        var pressureSize = MemoryLayout<Int32>.size
        let pressure: MemoryPressureLevel
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &pressureRaw, &pressureSize, nil, 0) == 0,
           let parsed = MemoryPressureLevel(rawValue: Int(pressureRaw)) {
            pressure = parsed
        } else {
            let ratio = totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
            pressure = ratio >= 0.88 ? .critical : (ratio >= 0.72 ? .warning : .normal)
        }

        let usagePct = totalBytes > 0 ? min(100, (Double(usedBytes) / Double(totalBytes)) * 100) : 0
        appendHistory(&ramHistory, value: usagePct)
        let top = includeTopProcesses
            ? await throttledTopProcesses(byMemory: true, limit: topProcessLimit, now: now)
            : []

        return RAMStats(
            usedBytes: usedBytes,
            totalBytes: totalBytes,
            swapUsedBytes: swapUsedBytes,
            pressure: pressure,
            history: ramHistory,
            topProcesses: top
        )
    }

    // MARK: - Network

    private func readNetwork(now: TimeInterval) -> NetworkStats {
        var firstAddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&firstAddr) == 0, let head = firstAddr else {
            return NetworkStats(downloadHistory: downloadHistory, uploadHistory: uploadHistory)
        }
        defer { freeifaddrs(head) }

        var totalInBytes: UInt64 = 0
        var totalOutBytes: UInt64 = 0
        var enInBytes: UInt64 = 0
        var enOutBytes: UInt64 = 0
        var hasActiveEthernet = false
        var bestInterfaceName = "-"
        var bestLocalIP: String?
        var fallbackIP: String?
        var fallbackInterfaceName: String?

        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            let flags = current.pointee.ifa_flags
            guard (flags & UInt32(IFF_UP)) != 0,
                  (flags & UInt32(IFF_RUNNING)) != 0,
                  (flags & UInt32(IFF_LOOPBACK)) == 0,
                  let addr = current.pointee.ifa_addr else {
                continue
            }

            let name = String(cString: current.pointee.ifa_name)
            let family = Int32(addr.pointee.sa_family)
            let isEthernet = name.hasPrefix("en")

            if family == AF_LINK, let dataPtr = current.pointee.ifa_data {
                let netData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                let inB = UInt64(netData.ifi_ibytes)
                let outB = UInt64(netData.ifi_obytes)
                if isEthernet {
                    hasActiveEthernet = true
                    enInBytes &+= inB
                    enOutBytes &+= outB
                }
                if isEthernet || name.hasPrefix("pdp_ip") || name.hasPrefix("bridge") {
                    totalInBytes &+= inB
                    totalOutBytes &+= outB
                }
            } else if family == AF_INET {
                var sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                if inet_ntop(AF_INET, &sin.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
                    let endIndex = buffer.firstIndex(of: 0) ?? buffer.endIndex
                    let ip = String(decoding: buffer[..<endIndex].map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    if !ip.hasPrefix("169.254.") {
                        if name == "en0" {
                            bestInterfaceName = name
                            bestLocalIP = ip
                        } else if isEthernet, bestLocalIP == nil {
                            bestInterfaceName = name
                            bestLocalIP = ip
                        } else if fallbackIP == nil {
                            fallbackInterfaceName = name
                            fallbackIP = ip
                        }
                    }
                }
            }
        }

        let currentIn = hasActiveEthernet ? enInBytes : totalInBytes
        let currentOut = hasActiveEthernet ? enOutBytes : totalOutBytes

        var downRate = 0.0
        var upRate = 0.0
        if let prev = previousNet {
            let dt = now - prev.timestamp
            if dt > 0.05 {
                let dIn = currentIn >= prev.inBytes ? currentIn - prev.inBytes : 0
                let dOut = currentOut >= prev.outBytes ? currentOut - prev.outBytes : 0
                downRate = Double(dIn) / dt
                upRate = Double(dOut) / dt
            }
        }
        previousNet = (currentIn, currentOut, now)

        appendHistory(&downloadHistory, value: downRate)
        appendHistory(&uploadHistory, value: upRate)

        return NetworkStats(
            downloadBytesPerSec: downRate,
            uploadBytesPerSec: upRate,
            downloadHistory: downloadHistory,
            uploadHistory: uploadHistory,
            interfaceName: bestLocalIP != nil ? bestInterfaceName : (fallbackInterfaceName ?? "-"),
            localIP: bestLocalIP ?? fallbackIP
        )
    }

    // MARK: - Disk

    private func readDisk(now: TimeInterval) -> DiskStats {
        let capacity: (used: UInt64, free: UInt64, total: UInt64)
        if let cached = cachedDiskCapacity, now - lastDiskCapacityTime < 15.0 {
            capacity = cached
        } else {
            let rootURL = URL(fileURLWithPath: "/")
            let values = try? rootURL.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeAvailableCapacityKey
            ])
            let total = UInt64(max(0, values?.volumeTotalCapacity ?? 0))
            let availableImportant = values?.volumeAvailableCapacityForImportantUsage
            let availableFallback = values?.volumeAvailableCapacity.map(Int64.init)
            let free = UInt64(max(0, availableImportant ?? availableFallback ?? 0))
            let used = total >= free ? total - free : 0
            capacity = (used, free, total)
            cachedDiskCapacity = capacity
            lastDiskCapacityTime = now
        }

        let ioBytes = readDiskIOBytes()
        var readRate = 0.0
        var writeRate = 0.0
        if let prev = previousDisk {
            let dt = now - prev.timestamp
            if dt > 0.05 {
                let dRead = ioBytes.read >= prev.readBytes ? ioBytes.read - prev.readBytes : 0
                let dWrite = ioBytes.write >= prev.writeBytes ? ioBytes.write - prev.writeBytes : 0
                readRate = Double(dRead) / dt
                writeRate = Double(dWrite) / dt
            }
        }
        previousDisk = (ioBytes.read, ioBytes.write, now)

        return DiskStats(
            usedBytes: capacity.used,
            freeBytes: capacity.free,
            totalBytes: capacity.total,
            readBytesPerSec: readRate,
            writeBytesPerSec: writeRate
        )
    }

    private func throttledTopProcesses(
        byMemory: Bool,
        limit: Int,
        now: TimeInterval
    ) async -> [MonitorProcessItem] {
        let cache = byMemory ? cachedTopRAM : cachedTopCPU
        if let cache, cache.limit == limit, now - cache.time < 3.0 {
            return cache.items
        }
        let fresh = await Self.readTopProcessesAsync(byMemory: byMemory, limit: limit)
        let finishedAt = ProcessInfo.processInfo.systemUptime
        if byMemory {
            cachedTopRAM = (fresh, limit, max(now, finishedAt))
        } else {
            cachedTopCPU = (fresh, limit, max(now, finishedAt))
        }
        return fresh
    }

    private func readDiskIOBytes() -> (read: UInt64, write: UInt64) {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOBlockStorageDriver"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return (0, 0)
        }
        defer { IOObjectRelease(iterator) }

        var totalRead: UInt64 = 0
        var totalWrite: UInt64 = 0
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let unmanaged = IORegistryEntryCreateCFProperty(
                entry,
                "Statistics" as CFString,
                kCFAllocatorDefault,
                0
            ),
            let stats = unmanaged.takeRetainedValue() as? [String: Any] else {
                continue
            }
            if let r = stats["Bytes (Read)"] as? NSNumber {
                totalRead &+= r.uint64Value
            }
            if let w = stats["Bytes (Write)"] as? NSNumber {
                totalWrite &+= w.uint64Value
            }
        }
        return (totalRead, totalWrite)
    }

    // MARK: - Helpers

    private static let processQueue = DispatchQueue(
        label: AppIdentity.identifier("system-monitor.ps"),
        qos: .utility
    )

    private static func readTopProcessesAsync(byMemory: Bool, limit: Int) async -> [MonitorProcessItem] {
        await withCheckedContinuation { continuation in
            processQueue.async {
                let arguments = byMemory
                    ? ["-Aceo", "pid,rss,comm", "-m"]
                    : ["-Aceo", "pid,pcpu,comm", "-r"]
                guard let result = SubprocessOutputReader.runSync(
                    executableURL: URL(fileURLWithPath: "/bin/ps"),
                    arguments: arguments,
                    timeout: 3.0
                ),
                      result.succeeded,
                      let output = String(data: result.data, encoding: .utf8) else {
                    continuation.resume(returning: [])
                    return
                }
                continuation.resume(returning: parseTopProcessesOutput(output, byMemory: byMemory, limit: limit))
            }
        }
    }

    private static func parseTopProcessesOutput(
        _ output: String,
        byMemory: Bool,
        limit: Int
    ) -> [MonitorProcessItem] {
        var items: [MonitorProcessItem] = []
        for rawLine in output.split(separator: "\n").dropFirst() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 3,
                  let pid = Int32(parts[0]) else {
                continue
            }
            let rawName = String(parts[2])
            let name = (rawName as NSString).lastPathComponent
            if byMemory {
                let kb = UInt64(Double(parts[1]) ?? 0)
                let mb = Double(kb) / 1024.0
                let label = mb >= 1024 ? String(format: "%.1f GB", mb / 1024.0) : "\(Int(mb.rounded())) MB"
                items.append(MonitorProcessItem(pid: pid, name: name, valueText: label))
            } else {
                let cpu = Double(parts[1]) ?? 0
                items.append(MonitorProcessItem(pid: pid, name: name, valueText: String(format: "%.1f%%", cpu)))
            }
            if items.count >= max(1, limit) {
                break
            }
        }
        return items
    }

    private func appendHistory(_ array: inout [Double], value: Double) {
        array.append(value)
        if array.count > Self.maxHistoryCount {
            array.removeFirst(array.count - Self.maxHistoryCount)
        }
    }
}
