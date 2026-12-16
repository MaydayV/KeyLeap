import AppKit
import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    var appearanceSettings: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsGroup(
                title: L("外观", "Appearance"),
                footer: L(
                    "跟随 macOS 系统外观、原生毛玻璃与 macOS 26 Liquid Glass，并自动适配「减弱透明度」。",
                    "Adapts automatically to macOS System appearance, native Vibrancy, macOS 26 Liquid Glass, and Reduce Transparency."
                )
            ) {
                SettingsRow(
                    title: L("界面主题", "Appearance Mode"),
                    detail: appearanceModeDetail,
                    isHighlighted: highlightedTargetID == "native_appearance"
                ) {
                    SettingsSegmentedPicker(
                        selection: appearanceSelectionBinding,
                        options: [
                            .init(value: .system, title: L("跟随系统", "System"), systemImage: "circle.lefthalf.filled"),
                            .init(value: .palette(.glassLight), title: L("浅色", "Light"), systemImage: "sun.max"),
                            .init(value: .palette(.glassDark), title: L("深色", "Dark"), systemImage: "moon")
                        ]
                    )
                }
                .id("native_appearance")
            }
        }
    }

    private var appearanceModeDetail: String {
        switch appState.settings.themeColorSelection {
        case .system:
            L("跟随 macOS 自动切换浅色与深色", "Follows macOS light and dark appearance")
        case .palette(.glassDark):
            L("始终使用深色原生外观", "Always use dark native appearance")
        default:
            L("始终使用浅色原生外观", "Always use light native appearance")
        }
    }

    private var appearanceSelectionBinding: Binding<ThemeColorSelection> {
        Binding(
            get: {
                switch appState.settings.themeColorSelection {
                case .system:
                    return .system
                case .palette(.glassDark):
                    return .palette(.glassDark)
                case .palette(.glassLight):
                    return .palette(.glassLight)
                case .palette(let other):
                    return other.appearance == .dark ? .palette(.glassDark) : .palette(.glassLight)
                }
            },
            set: { next in
                appState.updateSettings {
                    $0.themeStyle = .glass
                    $0.prefersNativeLiquidGlass = true
                    $0.themeColorSelection = next
                }
            }
        )
    }
}
