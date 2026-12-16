import KeyLeapCore
import SwiftUI

/// 新功能角标：紧凑克制的主题强调色胶囊。
struct SettingsNewBadge: View {
    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeController.revision
        Text("NEW")
            .font(.system(size: 9, weight: .semibold))
            .tracking(0.3)
            .foregroundStyle(PanelDesign.textSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule(style: .continuous)
                    .fill(PanelDesign.bgHighlight)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(PanelDesign.borderSubtle, lineWidth: 0.5)
            )
    }
}

/// 组内紧凑行内提示与跳转入口。
struct SettingsInlineHintRow: View {
    var message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(message)
                .font(PanelDesign.captionFont)
                .foregroundStyle(PanelDesign.textMuted)
                .lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(PanelDesign.captionFont.weight(.semibold))
                        .foregroundStyle(PanelDesign.accent)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

/// 首次安装展示的新手快速上手卡片。
struct SettingsQuickStartCard: View {
    let historyShortcut: String
    let screenshotShortcut: String
    let accessibilityGranted: Bool
    let screenCaptureGranted: Bool
    let onOpenAccessibility: () -> Void
    let onOpenScreenCapture: () -> Void
    let onDismiss: () -> Void

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeController.revision
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                AppIcon(
                    systemName: "sparkles",
                    size: .sm,
                    style: .badge(PanelDesign.accent)
                )
                Text(L("快速上手 \(AppIdentity.displayName)", "Quick Start"))
                    .font(PanelDesign.sectionTitleFont)
                    .foregroundStyle(PanelDesign.textPrimary)
                Spacer(minLength: 8)
                Button(L("知道了", "Got it"), action: onDismiss)
                    .settingsActionButton(prominent: true)
            }

            HStack(spacing: 10) {
                shortcutChip(
                    key: historyShortcut,
                    label: L("剪贴板历史", "Clipboard History")
                )
                shortcutChip(
                    key: screenshotShortcut,
                    label: L("区域截图", "Region Screenshot")
                )
            }

            SettingsDivider()
                .padding(.horizontal, -14)

            HStack(spacing: 12) {
                permissionPill(
                    title: L("辅助功能", "Accessibility"),
                    granted: accessibilityGranted,
                    action: onOpenAccessibility
                )
                permissionPill(
                    title: L("屏幕录制", "Screen Recording"),
                    granted: screenCaptureGranted,
                    action: onOpenScreenCapture
                )
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            NativeLiquidGlass.innerSurfaceFill(
                for: PanelDesign.settingsGroup,
                reduceTransparency: reduceTransparency
            )
        )
        .clipShape(PanelChromeShape(role: .card))
        .overlay(
            PanelChromeBorder(
                role: .card,
                color: PanelDesign.accent.opacity(0.32),
                calibrationColor: PanelDesign.accentSecondary
            )
        )
    }

    private func shortcutChip(key: String, label: String) -> some View {
        HStack(spacing: 7) {
            Text(key)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(PanelDesign.accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(PanelDesign.selectedFill)
                .clipShape(PanelChromeShape(role: .control, corner: 5))
            Text(label)
                .font(PanelDesign.captionFont.weight(.medium))
                .foregroundStyle(PanelDesign.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            NativeLiquidGlass.recessedWellFill(
                for: PanelDesign.fieldFill,
                reduceTransparency: reduceTransparency
            )
        )
        .clipShape(PanelChromeShape(role: .control))
        .overlay(
            PanelChromeShape(role: .control)
                .stroke(PanelDesign.borderSubtle, lineWidth: 0.75)
        )
    }

    private func permissionPill(title: String, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Image(appSymbol: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .medium))
            .foregroundStyle(granted ? PanelDesign.success : PanelDesign.warning)

            Text(title)
                .font(PanelDesign.captionFont.weight(.medium))
                .foregroundStyle(PanelDesign.textPrimary)

            if granted {
                Text(L("已开启", "Enabled"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelDesign.success)
            } else {
                Button(L("去开启", "Enable"), action: action)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelDesign.accent)
                    .buttonStyle(.plain)
            }
        }
    }
}

/// 老版本升级后展示的单行版本更新微横幅。
struct SettingsUpdateMicroBanner: View {
    let version: String
    let onOpenChangelog: () -> Void
    let onDismiss: () -> Void

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeController.revision
        HStack(alignment: .center, spacing: 10) {
            AppIcon(
                systemName: "sparkles",
                size: .xs,
                style: .badge(PanelDesign.accent)
            )
            Text(bannerText)
            .font(PanelDesign.captionFont.weight(.medium))
            .foregroundStyle(PanelDesign.textPrimary)
            .lineLimit(1)
            .truncationMode(.tail)

            Spacer(minLength: 6)

            Button(L("查看更新说明 ↗", "Release Notes ↗"), action: onOpenChangelog)
                .font(PanelDesign.captionFont.weight(.semibold))
                .foregroundStyle(PanelDesign.accent)
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)

            Button(action: onDismiss) {
                Image(appSymbol: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("关闭更新提示", "Dismiss update banner"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PanelDesign.selectedFill.opacity(0.65))
        .clipShape(PanelChromeShape(role: .card))
        .overlay(
            PanelChromeBorder(
                role: .card,
                color: PanelDesign.accent.opacity(0.30),
                calibrationColor: PanelDesign.accentSecondary
            )
        )
    }

    private var bannerText: String {
        switch version {
        case "0.21.2":
            return L(
                "已更新至 v\(version)：焕新精简设置界面、高级选项折叠与新功能引导",
                "Updated to v\(version): streamlined Settings layout, collapsible Advanced options & guidance"
            )
        default:
            return L(
                "已更新至 v\(version)",
                "Updated to v\(version)"
            )
        }
    }
}
