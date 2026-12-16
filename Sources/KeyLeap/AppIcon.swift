import AppKit
import SwiftUI

/// Maps semantic icon names cleanly to native macOS SF Symbols.
enum AppSymbols {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var cache: [String: String] = [:]
    private static let fallbackNames: [String: String] = [
        "square.roundedcorner": "button.roundedtop.horizontal"
    ]

    static func resolvedSystemName(for systemName: String) -> String {
        lock.lock()
        if let cached = cache[systemName] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolved: String
        if NSImage(systemSymbolName: systemName, accessibilityDescription: nil) != nil {
            resolved = systemName
        } else {
            resolved = fallbackNames[systemName] ?? "questionmark.square"
        }

        lock.lock()
        cache[systemName] = resolved
        lock.unlock()
        return resolved
    }

    static func image(for systemName: String, pointSize: CGFloat = 13) -> NSImage {
        let resolvedName = resolvedSystemName(for: systemName)
        let base = NSImage(systemSymbolName: resolvedName, accessibilityDescription: nil)
            ?? NSImage(size: NSSize(width: pointSize, height: pointSize))
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        let configured = base.withSymbolConfiguration(config) ?? base
        configured.isTemplate = true
        return configured
    }
}

extension Image {
    init(appSymbol: String) {
        self = Image(systemName: AppSymbols.resolvedSystemName(for: appSymbol))
    }
}

extension Label where Title == Text, Icon == Image {
    init(_ titleKey: LocalizedStringKey, appSymbol: String) {
        self.init {
            Text(titleKey)
        } icon: {
            Image(systemName: AppSymbols.resolvedSystemName(for: appSymbol))
        }
    }

    init<S: StringProtocol>(_ title: S, appSymbol: String) {
        self.init {
            Text(title)
        } icon: {
            Image(systemName: AppSymbols.resolvedSystemName(for: appSymbol))
        }
    }
}

/// 统一图形与容器尺寸，使 SF Symbols 图标在不同控件中保持对齐。
enum AppIconSize: Equatable {
    case xs
    case sm
    case md
    case lg
    case xl
    case custom(pointSize: CGFloat, containerSize: CGFloat, corner: CGFloat)

    var pointSize: CGFloat {
        switch self {
        case .xs: 10
        case .sm: 12
        case .md: 13
        case .lg: 15
        case .xl: 22
        case .custom(let pointSize, _, _): pointSize
        }
    }

    var containerSize: CGFloat {
        switch self {
        case .xs: 16
        case .sm: 20
        case .md: 24
        case .lg: 30
        case .xl: 44
        case .custom(_, let containerSize, _): containerSize
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .xs: 4
        case .sm: 5
        case .md: 6
        case .lg: 8
        case .xl: 12
        case .custom(_, _, let corner): corner
        }
    }
}

enum AppIconStyle: Equatable {
    case plain
    case subtleContainer
    case badge(Color)
    case solid(fill: Color, foreground: Color = .white)
}

struct AppIcon: View {
    let systemName: String
    var size: AppIconSize = .md
    var style: AppIconStyle = .plain
    var foregroundColor: Color? = nil
    var opticalYOffset: CGFloat = 0

    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }

    var body: some View {
        let _ = themeRevision
        ZStack(alignment: .center) {
            containerBackdrop

            Image(systemName: AppSymbols.resolvedSystemName(for: systemName))
                .font(.system(size: size.pointSize, weight: .medium))
                .foregroundStyle(resolvedForeground)
                .offset(y: opticalYOffset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .frame(width: size.containerSize, height: size.containerSize)
        .contentShape(PanelChromeShape(role: .control, corner: size.cornerRadius))
    }

    @ViewBuilder
    private var containerBackdrop: some View {
        switch style {
        case .plain:
            Color.clear
        case .subtleContainer:
            PanelChromeShape(role: .control, corner: size.cornerRadius)
                .fill(PanelDesign.bgHighlight)
                .overlay(
                    PanelChromeShape(role: .control, corner: size.cornerRadius)
                        .strokeBorder(PanelDesign.borderSubtle, lineWidth: 0.8)
                )
        case .badge(let badgeColor):
            PanelChromeShape(role: .control, corner: size.cornerRadius)
                .fill(badgeColor.opacity(0.14))
                .overlay(
                    PanelChromeShape(role: .control, corner: size.cornerRadius)
                        .strokeBorder(badgeColor.opacity(0.28), lineWidth: 0.8)
                )
        case .solid(let fill, _):
            PanelChromeShape(role: .control, corner: size.cornerRadius)
                .fill(fill)
                .overlay(
                    PanelChromeShape(role: .control, corner: size.cornerRadius)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                )
        }
    }

    private var resolvedForeground: Color {
        if let foregroundColor {
            return foregroundColor
        }
        switch style {
        case .plain:
            return PanelDesign.textMuted
        case .subtleContainer:
            return PanelDesign.textPrimary
        case .badge(let color):
            return color
        case .solid(_, let fg):
            return fg
        }
    }
}
