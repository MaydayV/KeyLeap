import AppKit
import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    private static let monitorPreviewSnapshot = SystemMonitorSnapshot(
        cpu: CPUStats(totalPercent: 16, userPercent: 11, systemPercent: 5, history: [12, 18, 24, 15, 22, 16]),
        ram: RAMStats(usedBytes: 37 * 1_073_741_824, totalBytes: 64 * 1_073_741_824, pressure: .normal),
        network: NetworkStats(downloadBytesPerSec: 38 * 1024, uploadBytesPerSec: 3 * 1024, interfaceName: "en0"),
        disk: DiskStats(usedBytes: 472_000_000_000, freeBytes: 528_000_000_000, totalBytes: 1_000_000_000_000)
    )

    var systemMonitorSettings: some View {
        let monitor = appState.settings.systemMonitor
        return VStack(alignment: .leading, spacing: 20) {
            SettingsGroup(
                title: L("控制中心监控卡片", "Control Center Monitor Cards"),
                footer: L(
                    "点击菜单栏图标展开的控制中心中，可自由勾选要显示的硬件监控卡片。",
                    "Choose which live hardware cards appear inside the Control Center popover."
                )
            ) {
                SettingsRow(
                    title: L("在控制中心显示系统监控", "Show System Monitor in Control Center"),
                    detail: L("包含实时趋势图、本机 IP 与 Top 进程列表", "Shows live sparklines, local IP, and Top Processes"),
                    isHighlighted: highlightedTargetID == "system_monitor"
                ) {
                    SettingsToggle(isOn: systemMonitorBinding(\.isEnabledInPopover))
                }
                .id("system_monitor")

                if monitor.isEnabledInPopover {
                    SettingsDivider()

                    SettingsRow(title: L("CPU 处理器", "CPU Usage")) {
                        SettingsToggle(isOn: systemMonitorBinding(\.showCPUInPopover))
                    }

                    SettingsDivider()

                    SettingsRow(title: L("内存（RAM）", "Memory (RAM)")) {
                        SettingsToggle(isOn: systemMonitorBinding(\.showRAMInPopover))
                    }

                    SettingsDivider()

                    SettingsRow(title: L("网络流量", "Network Throughput")) {
                        SettingsToggle(isOn: systemMonitorBinding(\.showNetworkInPopover))
                    }

                    SettingsDivider()

                    SettingsRow(title: L("磁盘空间与读写", "Disk Space & I/O")) {
                        SettingsToggle(isOn: systemMonitorBinding(\.showDiskInPopover))
                    }

                    if monitor.hasAnyPopoverMetric {
                        SettingsDivider()

                        SettingsRow(title: L("展开显示 Top 进程数量", "Top Processes Count")) {
                            SettingsSegmentedPicker(
                                selection: topProcessCountBinding,
                                options: [
                                    .init(value: 3, title: L("3 个", "Top 3")),
                                    .init(value: 5, title: L("5 个", "Top 5"))
                                ]
                            )
                        }
                    }
                }
            }

            SettingsGroup(
                title: L("菜单栏实时指标", "Menu Bar Live Metrics"),
                footer: L(
                    "开启任意一项即可直接在顶部菜单栏常驻显示；若开启过多，可能在刘海屏设备上被系统收起。",
                    "Enabled metrics stay visible directly in the menu bar. Keep items concise on notched MacBooks."
                )
            ) {
                SettingsRow(
                    title: L("菜单栏预览", "Menu Bar Preview"),
                    isHighlighted: highlightedTargetID == "system_monitor_menubar"
                ) {
                    menuBarPreviewCapsule
                }
                .id("system_monitor_menubar")

                SettingsDivider()

                SettingsRow(title: L("显示 CPU 占用", "Show CPU in Menu Bar")) {
                    SettingsToggle(isOn: systemMonitorBinding(\.showCPUInMenuBar))
                }

                SettingsDivider()

                SettingsRow(title: L("显示内存占用", "Show RAM in Menu Bar")) {
                    SettingsToggle(isOn: systemMonitorBinding(\.showRAMInMenuBar))
                }

                SettingsDivider()

                SettingsRow(title: L("显示实时网速", "Show Network Speed in Menu Bar")) {
                    SettingsToggle(isOn: systemMonitorBinding(\.showNetworkInMenuBar))
                }

                SettingsDivider()

                SettingsRow(title: L("显示磁盘剩余", "Show Disk Space in Menu Bar")) {
                    SettingsToggle(isOn: systemMonitorBinding(\.showDiskInMenuBar))
                }

                SettingsDivider()

                SettingsRow(
                    title: L("指标显示样式", "Menu Bar Label Style"),
                    isEnabled: monitor.showsAnyMenuBarMetric
                ) {
                    SettingsSegmentedPicker(
                        selection: menuBarLabelStyleBinding,
                        options: [
                            .init(value: .iconAndValue, title: L("图标 + 数值", "Icon + Value")),
                            .init(value: .miniCharts, title: L("迷你图表", "Mini Charts")),
                            .init(value: .compact, title: L("极简", "Compact"))
                        ]
                    )
                    .disabled(!monitor.showsAnyMenuBarMetric)
                }
            }

            SettingsGroup(
                title: L("采样与单位", "Sampling & Units"),
                footer: L(
                    "仅在控制中心弹窗打开或开启菜单栏实时指标时采样，全部关闭后后台 0 占用；磁盘容量每 15 秒刷新，进程列表每 3 秒更新，右键点击菜单栏图标可打开经典菜单。",
                    "Samples only while Control Center is open or menu bar metrics are enabled (0% idle overhead). Disk capacity caches for 15s and Top Processes refresh every 3s. Right-click the menu bar icon for the classic menu."
                )
            ) {
                SettingsRow(
                    title: L("刷新频率", "Refresh Interval"),
                    detail: L("弹窗展开期间固定 1 秒刷新，菜单栏后台按此间隔采样", "1s while popover is open; uses this interval in the menu bar"),
                    isHighlighted: highlightedTargetID == "system_monitor_sampling"
                ) {
                    Picker("", selection: refreshIntervalBinding) {
                        Text(L("1 秒", "1s")).tag(1.0)
                        Text(L("2 秒", "2s")).tag(2.0)
                        Text(L("3 秒", "3s")).tag(3.0)
                        Text(L("5 秒", "5s")).tag(5.0)
                        Text(L("10 秒", "10s")).tag(10.0)
                        Text(L("30 秒", "30s")).tag(30.0)
                    }
                    .settingsMenuPicker(width: 110)
                }
                .id("system_monitor_sampling")

                SettingsDivider()

                SettingsRow(title: L("网速单位", "Network Speed Unit")) {
                    SettingsSegmentedPicker(
                        selection: networkUnitBinding,
                        options: [
                            .init(value: .bytes, title: L("字节 (KB/MB/s)", "Bytes (KB/MB/s)")),
                            .init(value: .bits, title: L("比特 (Kbps/Mbps)", "Bits (Kbps/Mbps)"))
                        ]
                    )
                }
            }
        }
    }

    private var menuBarPreviewCapsule: some View {
        let previewImage = SystemMonitorMenuBarRenderer.renderImage(
            settings: appState.settings.systemMonitor,
            snapshot: Self.monitorPreviewSnapshot,
            brandImage: KeyLeapBrandAssets.menuBarTemplateImage
        )
        return HStack(spacing: 6) {
            if let previewImage {
                Image(nsImage: previewImage)
                    .renderingMode(.template)
            } else {
                if let template = KeyLeapBrandAssets.menuBarTemplateImage {
                    Image(nsImage: template)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.system(size: 12, weight: .medium))
                }
                Text(L("仅图标", "Icon only"))
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(PanelDesign.textMuted)
            }
        }
        .foregroundStyle(PanelDesign.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(PanelDesign.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(PanelDesign.divider, lineWidth: 0.5)
        )
    }

    private func systemMonitorBinding(_ keyPath: WritableKeyPath<SystemMonitorSettings, Bool>) -> Binding<Bool> {
        Binding {
            appState.settings.systemMonitor[keyPath: keyPath]
        } set: { value in
            appState.updateSettings {
                $0.systemMonitor[keyPath: keyPath] = value
            }
        }
    }

    private var topProcessCountBinding: Binding<Int> {
        Binding {
            appState.settings.systemMonitor.topProcessCount
        } set: { value in
            appState.updateSettings {
                $0.systemMonitor.topProcessCount = SystemMonitorSettings.clampTopProcessCount(value)
            }
        }
    }

    private var menuBarLabelStyleBinding: Binding<SystemMonitorMenuBarLabelStyle> {
        Binding {
            appState.settings.systemMonitor.menuBarLabelStyle
        } set: { value in
            appState.updateSettings {
                $0.systemMonitor.menuBarLabelStyle = value
            }
        }
    }

    private var refreshIntervalBinding: Binding<Double> {
        Binding {
            let current = appState.settings.systemMonitor.refreshIntervalSeconds
            let presets: [Double] = [1.0, 2.0, 3.0, 5.0, 10.0, 30.0]
            return presets.min(by: { abs($0 - current) < abs($1 - current) }) ?? 2.0
        } set: { value in
            appState.updateSettings {
                $0.systemMonitor.refreshIntervalSeconds = SystemMonitorSettings.clampRefreshInterval(value)
            }
        }
    }

    private var networkUnitBinding: Binding<SystemMonitorNetworkUnit> {
        Binding {
            appState.settings.systemMonitor.networkUnit
        } set: { value in
            appState.updateSettings {
                $0.systemMonitor.networkUnit = value
            }
        }
    }
}
