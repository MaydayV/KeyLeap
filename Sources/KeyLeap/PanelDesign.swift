import AppKit
import KeyLeapCore
import SwiftUI

/// 统一加载设置页和状态栏使用的品牌图标资源。
@MainActor
enum KeyLeapBrandAssets {
    static let menuBarTemplateImage: NSImage? = {
        guard let iconURL = Bundle.main.url(
            forResource: "MenuBarIconTemplate",
            withExtension: "png"
        ), let image = NSImage(contentsOf: iconURL) else {
            return nil
        }
        image.isTemplate = true
        return image
    }()
}

// MARK: - Themes

/// Complete semantic token set for a skin. Pages consume `PanelDesign`, never concrete colors.
struct ThemePalette {
    // 表面色可以被「表面不透明度」调整，因此是 var，见 `ThemeDefinition.applyingSurfaceSolidity`。
    var bgBase: Color
    var bgElevated: Color
    var bgHighlight: Color
    var bgHover: Color
    var bgSidebar: Color

    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let textDim: Color

    let border: Color
    let borderSubtle: Color

    let accent: Color
    let accentSecondary: Color
    let accentForeground: Color
    let danger: Color
    let success: Color
    let warning: Color
    let kindText: Color
    let kindLink: Color
    let kindImage: Color
    let qrTint: Color

    let trayShadowOpacity: Double
    let trayShadowRadius: CGFloat
    let cardShadowSelectedOpacity: Double
    let cardShadowNormalOpacity: Double
    let elevatedShadowOpacity: Double

    let nsBgBase: NSColor
}

/// A skin can alter visual grammar as well as color. These values stay data-driven so a
/// future theme can opt into a new combination without branching in every feature view.
enum ThemeShapeStyle: Equatable {
    case rounded
    case chamfered
    case square
}

enum ThemeBorderStyle: Equatable {
    case single
    case signalCorners
    case specular
    case pixelBevel
}

enum ThemeButtonChrome: Equatable {
    case soft
    case technical
    case glass
    case pixel
    case brutal
}

enum ThemeBackdropStyle: Equatable {
    case plain
    case draftingGrid
    case liquidGlass
    case pixelGrid
}

enum ThemeTypographyStyle: Equatable {
    case rounded
    case technical
    case system
    case pixel
    case brutal
}

enum ThemeMotionStyle: Equatable {
    case fluid
    case precise
    case stepped
    case brutal
}

struct ThemeMetrics {
    let panelCorner: CGFloat
    let cardCorner: CGFloat
    let controlCorner: CGFloat
    let toolbarIconSize: CGFloat
}

struct ThemeRecipe {
    let shape: ThemeShapeStyle
    let border: ThemeBorderStyle
    let buttonChrome: ThemeButtonChrome
    let backdrop: ThemeBackdropStyle
    let typography: ThemeTypographyStyle
    let motion: ThemeMotionStyle
    let metrics: ThemeMetrics
}

struct ThemeStyleDefinition: Identifiable {
    let id: ThemeStyle
    let nameZh: String
    let nameEn: String
    let subtitleZh: String
    let subtitleEn: String
    let recipe: ThemeRecipe
    var supportsTranslucency: Bool = false

    var name: String { L(nameZh, nameEn) }
    var subtitle: String { L(subtitleZh, subtitleEn) }
}

struct ThemePaletteDefinition: Identifiable {
    let id: ThemePaletteID
    let style: ThemeStyle
    let nameZh: String
    let nameEn: String
    let appearance: AppAppearance
    var palette: ThemePalette

    var name: String { L(nameZh, nameEn) }
}

struct ThemeDefinition: Identifiable {
    let style: ThemeStyle
    let paletteID: ThemePaletteID
    let styleNameZh: String
    let styleNameEn: String
    let paletteNameZh: String
    let paletteNameEn: String
    let appearance: AppAppearance
    var palette: ThemePalette
    let recipe: ThemeRecipe
    /// 主题的表面是否半透明。半透明主题在设置里多一个「不透明度」滑块，每个形态各存一份。
    var supportsTranslucency = false

    var id: ThemePaletteID { paletteID }
    var styleName: String { L(styleNameZh, styleNameEn) }
    var paletteName: String { L(paletteNameZh, paletteNameEn) }
    var name: String { styleName }
}

/// 两层皮肤目录：纯正苹果原生浅色与深色语义配色。
enum ThemeCatalog {
    private static let nativeRecipe = ThemeRecipe(
        shape: .rounded,
        border: .specular,
        buttonChrome: .glass,
        backdrop: .liquidGlass,
        typography: .system,
        motion: .fluid,
        metrics: ThemeMetrics(
            panelCorner: 14,
            cardCorner: 10,
            controlCorner: 6,
            toolbarIconSize: 26
        )
    )

    static let glassStyle = ThemeStyleDefinition(
        id: .glass,
        nameZh: "系统原生",
        nameEn: "Apple Native",
        subtitleZh: "macOS 原生材质",
        subtitleEn: "macOS Native",
        recipe: nativeRecipe,
        supportsTranslucency: true
    )

    static let glassLightPalette = ThemePaletteDefinition(
        id: .glassLight,
        style: .glass,
        nameZh: "浅色原生",
        nameEn: "Native Light",
        appearance: .light,
        palette: ThemePalette(
            bgBase: Color(nsColor: .windowBackgroundColor),
            bgElevated: Color(nsColor: .controlBackgroundColor),
            bgHighlight: Color.black.opacity(0.055),
            bgHover: Color.black.opacity(0.085),
            bgSidebar: Color.clear,
            textPrimary: Color(nsColor: .labelColor),
            textSecondary: Color(nsColor: .secondaryLabelColor),
            textMuted: Color(nsColor: .secondaryLabelColor),
            textDim: Color(nsColor: .tertiaryLabelColor),
            border: Color.black.opacity(0.10),
            borderSubtle: Color.black.opacity(0.07),
            accent: Color.accentColor,
            accentSecondary: Color.accentColor,
            accentForeground: Color.white,
            danger: Color(nsColor: .systemRed),
            success: Color(nsColor: .systemGreen),
            warning: Color(nsColor: .systemOrange),
            kindText: Color(nsColor: .secondaryLabelColor),
            kindLink: Color(nsColor: .secondaryLabelColor),
            kindImage: Color(nsColor: .secondaryLabelColor),
            qrTint: Color(nsColor: .secondaryLabelColor),
            trayShadowOpacity: 0.14,
            trayShadowRadius: 24,
            cardShadowSelectedOpacity: 0.12,
            cardShadowNormalOpacity: 0.045,
            elevatedShadowOpacity: 0.10,
            nsBgBase: NSColor.windowBackgroundColor
        )
    )

    static let glassDarkPalette = ThemePaletteDefinition(
        id: .glassDark,
        style: .glass,
        nameZh: "深色原生",
        nameEn: "Native Dark",
        appearance: .dark,
        palette: ThemePalette(
            bgBase: Color(nsColor: .windowBackgroundColor),
            bgElevated: Color.white.opacity(0.065),
            bgHighlight: Color.white.opacity(0.09),
            bgHover: Color.white.opacity(0.13),
            bgSidebar: Color.clear,
            textPrimary: Color(nsColor: .labelColor),
            textSecondary: Color(nsColor: .secondaryLabelColor),
            textMuted: Color(nsColor: .secondaryLabelColor),
            textDim: Color(nsColor: .tertiaryLabelColor),
            border: Color.white.opacity(0.11),
            borderSubtle: Color.white.opacity(0.075),
            accent: Color.accentColor,
            accentSecondary: Color.accentColor,
            accentForeground: Color.white,
            danger: Color(nsColor: .systemRed),
            success: Color(nsColor: .systemGreen),
            warning: Color(nsColor: .systemOrange),
            kindText: Color(nsColor: .secondaryLabelColor),
            kindLink: Color(nsColor: .secondaryLabelColor),
            kindImage: Color(nsColor: .secondaryLabelColor),
            qrTint: Color(nsColor: .secondaryLabelColor),
            trayShadowOpacity: 0.36,
            trayShadowRadius: 24,
            cardShadowSelectedOpacity: 0.22,
            cardShadowNormalOpacity: 0.10,
            elevatedShadowOpacity: 0.24,
            nsBgBase: NSColor.windowBackgroundColor
        )
    )

    static let palettes: [ThemePaletteDefinition] = [glassLightPalette, glassDarkPalette]

    static let glassDark: ThemeDefinition = definition(for: .glassDark)
    static let glassLight: ThemeDefinition = definition(for: .glassLight)

    static func paletteDefinition(for paletteID: ThemePaletteID) -> ThemePaletteDefinition {
        switch paletteID {
        case .glassLight, .paper, .sakura, .brutalLight:
            return glassLightPalette
        default:
            return glassDarkPalette
        }
    }

    static func definition(for paletteID: ThemePaletteID) -> ThemeDefinition {
        let paletteDef = paletteDefinition(for: paletteID)
        return ThemeDefinition(
            style: .glass,
            paletteID: paletteDef.id,
            styleNameZh: glassStyle.nameZh,
            styleNameEn: glassStyle.nameEn,
            paletteNameZh: paletteDef.nameZh,
            paletteNameEn: paletteDef.nameEn,
            appearance: paletteDef.appearance,
            palette: paletteDef.palette,
            recipe: nativeRecipe,
            supportsTranslucency: true
        )
    }

    static func definition(
        for style: ThemeStyle,
        selection: ThemeColorSelection?,
        systemAppearance: AppAppearance
    ) -> ThemeDefinition {
        let paletteID = style.resolvedPalette(for: selection, systemAppearance: systemAppearance)
        return definition(for: paletteID)
    }

    static func definition(for theme: AppTheme) -> ThemeDefinition {
        let components = theme.themeComponents
        return definition(for: components.style, selection: components.selection, systemAppearance: .dark)
    }
}

/// Process-wide current theme for token lookups and AppKit bridges.
/// Written only from the main actor via settings load/update; safe for UI token reads.
enum PanelTheme {
    nonisolated(unsafe) private(set) static var style: ThemeStyle = .glass
    nonisolated(unsafe) private(set) static var colorSelection: ThemeColorSelection = .system
    nonisolated(unsafe) private(set) static var paletteID: ThemePaletteID = .glassDark
    nonisolated(unsafe) private(set) static var systemAppearance: AppAppearance = .dark
    nonisolated(unsafe) private(set) static var current: ThemeDefinition = ThemeCatalog.glassDark
    /// 兼容旧接口：每个半透明形态的实度增量。
    nonisolated(unsafe) private(set) static var surfaceSolidityByStyle: [ThemeStyle: Double] = [:]
    /// 每个主题形态的表面不透明度（0.50–1.0），来自设置。
    nonisolated(unsafe) private(set) static var surfaceOpacityByStyle: [ThemeStyle: Double] = [:]
    /// macOS 26+ 流光玻璃是否优先使用系统原生液态玻璃材质。
    nonisolated(unsafe) private(set) static var prefersNativeLiquidGlass: Bool = true
    /// 当前生效的晾衣架横杆软硬度（0 = 刚性，1 = 最软）。
    nonisolated(unsafe) private(set) static var clotheslineRailSoftness: Double = ClotheslineRailSoftness.defaultSoftness(for: .standard)

    /// 兼容旧调用方的一维主题标识。
    static var theme: AppTheme {
        AppTheme.legacyApproximation(style: style, palette: paletteID)
    }

    /// 当前主题生效的表面不透明度（原生液态玻璃 0.0–1.0，其余形态 0.50–1.0）。
    static var surfaceOpacity: Double {
        let allowsNativeRange = supportsNativeLiquidGlass && style == .glass && prefersNativeLiquidGlass
        if let override = surfaceOpacityByStyle[style] {
            return ThemeSurfaceOpacity.clampedOpacity(
                override,
                for: style,
                allowsNativeLiquidGlass: allowsNativeRange
            )
        }
        return ThemeSurfaceOpacity.defaultOpacity(for: style)
    }

    /// 当前主题是否处于半透明状态（非晾衣架面板据此启用系统毛玻璃）。
    static var isTranslucent: Bool {
        surfaceOpacity < 0.995
    }

    /// 当前运行系统是否具备 macOS 26+ 原生 Liquid Glass API。
    static var supportsNativeLiquidGlass: Bool {
        if #available(macOS 26.0, *) {
            return true
        }
        return false
    }

    /// 当前主题是否应以 macOS 26+ 原生 Liquid Glass 材质渲染。
    static var usesNativeLiquidGlass: Bool {
        NativeLiquidGlassPolicy.isActive(
            style: style,
            prefersNativeLiquidGlass: prefersNativeLiquidGlass,
            surfaceOpacity: surfaceOpacity,
            supportsNativeLiquidGlass: supportsNativeLiquidGlass
        )
    }

    static func effectiveNativeGlass(reduceTransparency: Bool) -> Bool {
        usesNativeLiquidGlass && !reduceTransparency
    }

    /// 兼容旧接口：当前主题生效的表面实度增量。
    static var surfaceSolidity: Double {
        ThemeSurfaceOpacity.legacySolidity(fromOpacity: surfaceOpacity, for: style)
    }

    @MainActor
    static func currentSystemAppearance() -> AppAppearance {
        guard let app = NSApp else { return .dark }
        return app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }

    @MainActor
    static func apply(
        style: ThemeStyle,
        colorSelection: ThemeColorSelection,
        surfaceSolidity: [ThemeStyle: Double]? = nil,
        surfaceOpacity: [ThemeStyle: Double]? = nil,
        prefersNativeLiquidGlass: Bool? = nil,
        clotheslineRailSoftness: Double? = nil,
        systemAppearance: AppAppearance? = nil
    ) {
        let resolvedAppearance = systemAppearance ?? currentSystemAppearance()
        let normalized = ThemeStyle.glass.normalizedSelection(colorSelection)
        let resolvedPalette = ThemeStyle.glass.resolvedPalette(for: normalized, systemAppearance: resolvedAppearance)
        let resolvedSoftness = ClotheslineRailSoftness.clamped(
            clotheslineRailSoftness ?? ClotheslineRailSoftness.defaultSoftness(for: .glass)
        )

        self.style = .glass
        self.colorSelection = normalized
        self.paletteID = resolvedPalette
        self.systemAppearance = resolvedAppearance
        self.clotheslineRailSoftness = resolvedSoftness
        if let prefersNativeLiquidGlass {
            self.prefersNativeLiquidGlass = prefersNativeLiquidGlass
        }
        if let surfaceSolidity { surfaceSolidityByStyle = surfaceSolidity }
        if let surfaceOpacity {
            surfaceOpacityByStyle = surfaceOpacity
        } else if let surfaceSolidity, let glassSolidity = surfaceSolidity[.glass], glassSolidity > 0.001 {
            surfaceOpacityByStyle[.glass] = ThemeSurfaceOpacity.opacityFromLegacySolidity(glassSolidity, for: .glass)
        }
        current = ThemeCatalog.definition(for: resolvedPalette)
    }

    @MainActor
    static func apply(_ theme: AppTheme, surfaceSolidity: [AppTheme: Double]? = nil) {
        let components = theme.themeComponents
        let styleSolidity: [ThemeStyle: Double]? = surfaceSolidity.map { dict in
            var mapped: [ThemeStyle: Double] = [:]
            for (legacyTheme, value) in dict {
                mapped[legacyTheme.themeComponents.style] = ThemeSurfaceOpacity.clamped(value)
            }
            return mapped
        }
        apply(
            style: components.style,
            colorSelection: components.selection,
            surfaceSolidity: styleSolidity
        )
    }

    static var nsAppearance: NSAppearance? {
        NSAppearance(named: current.appearance == .dark ? .darkAqua : .aqua)
    }

    static var preferredColorScheme: ColorScheme {
        current.appearance == .dark ? .dark : .light
    }
}

/// Observable façade so SwiftUI trees re-render when the active theme or system appearance changes.
/// Static `PanelTheme` alone does not invalidate view bodies (lazy rows stay stale until hover).
@MainActor
final class PanelThemeController: ObservableObject {
    static let shared = PanelThemeController()

    private(set) var style: ThemeStyle = .standard
    private(set) var paletteID: ThemePaletteID = .ink
    /// Bumps once on every apply so dependents refresh in a single objectWillChange pass.
    @Published private(set) var revision: UInt = 0
    var onSystemAppearanceThemeChanged: (() -> Void)?

    private var hasAppliedInitialTheme = false
    private var appearanceObservation: NSKeyValueObservation?

    var theme: AppTheme {
        AppTheme.legacyApproximation(style: style, palette: paletteID)
    }

    private init() {
        style = PanelTheme.style
        paletteID = PanelTheme.paletteID
    }

    func startObservingSystemAppearance() {
        guard appearanceObservation == nil, let app = NSApp else { return }
        appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handleSystemAppearanceChanged()
            }
        }
    }

    private func handleSystemAppearanceChanged() {
        let nextAppearance = PanelTheme.currentSystemAppearance()
        guard PanelTheme.colorSelection == .system,
              nextAppearance != PanelTheme.systemAppearance
        else { return }
        apply(
            style: PanelTheme.style,
            colorSelection: PanelTheme.colorSelection,
            surfaceSolidity: nil,
            prefersNativeLiquidGlass: PanelTheme.prefersNativeLiquidGlass,
            clotheslineRailSoftness: PanelTheme.clotheslineRailSoftness,
            systemAppearance: nextAppearance
        )
        onSystemAppearanceThemeChanged?()
    }

    func apply(settings: AppSettings) {
        apply(
            style: settings.themeStyle,
            colorSelection: settings.themeColorSelection,
            surfaceSolidity: settings.themeStyleSurfaceSolidity,
            surfaceOpacity: settings.themeStyleSurfaceOpacity,
            prefersNativeLiquidGlass: settings.prefersNativeLiquidGlass,
            clotheslineRailSoftness: settings.effectiveClotheslineRailSoftness
        )
    }

    func apply(
        style: ThemeStyle,
        colorSelection: ThemeColorSelection,
        surfaceSolidity: [ThemeStyle: Double]? = nil,
        surfaceOpacity: [ThemeStyle: Double]? = nil,
        prefersNativeLiquidGlass: Bool? = nil,
        clotheslineRailSoftness: Double? = nil,
        systemAppearance: AppAppearance? = nil
    ) {
        let resolvedAppearance = systemAppearance ?? PanelTheme.currentSystemAppearance()
        let normalizedSelection = style.normalizedSelection(colorSelection)
        let resolvedPalette = style.resolvedPalette(for: normalizedSelection, systemAppearance: resolvedAppearance)
        let resolvedSoftness = ClotheslineRailSoftness.clamped(
            clotheslineRailSoftness ?? ClotheslineRailSoftness.defaultSoftness(for: style)
        )
        let solidityUnchanged = surfaceSolidity == nil || surfaceSolidity == PanelTheme.surfaceSolidityByStyle
        let opacityUnchanged = surfaceOpacity == nil || surfaceOpacity == PanelTheme.surfaceOpacityByStyle
        let nativeGlassUnchanged = prefersNativeLiquidGlass == nil || prefersNativeLiquidGlass == PanelTheme.prefersNativeLiquidGlass
        let softnessUnchanged = abs(resolvedSoftness - PanelTheme.clotheslineRailSoftness) < 0.0001
        if hasAppliedInitialTheme
            && self.style == style
            && self.paletteID == resolvedPalette
            && PanelTheme.colorSelection == normalizedSelection
            && solidityUnchanged
            && opacityUnchanged
            && nativeGlassUnchanged
            && softnessUnchanged
        {
            return
        }
        hasAppliedInitialTheme = true
        PanelTheme.apply(
            style: style,
            colorSelection: normalizedSelection,
            surfaceSolidity: surfaceSolidity,
            surfaceOpacity: surfaceOpacity,
            prefersNativeLiquidGlass: prefersNativeLiquidGlass,
            clotheslineRailSoftness: resolvedSoftness,
            systemAppearance: resolvedAppearance
        )
        self.style = style
        self.paletteID = resolvedPalette
        revision &+= 1
    }

    /// 兼容旧接口：按一维 `AppTheme` 应用主题。
    func apply(_ theme: AppTheme, surfaceSolidity: [AppTheme: Double]? = nil) {
        let components = theme.themeComponents
        let styleSolidity: [ThemeStyle: Double]? = surfaceSolidity.map { dict in
            var mapped: [ThemeStyle: Double] = [:]
            for (legacyTheme, value) in dict {
                mapped[legacyTheme.themeComponents.style] = ThemeSurfaceOpacity.clamped(value)
            }
            return mapped
        }
        apply(
            style: components.style,
            colorSelection: components.selection,
            surfaceSolidity: styleSolidity
        )
    }

    func notifyLanguageChanged() {
        revision &+= 1
    }

    var nsAppearance: NSAppearance? { PanelTheme.nsAppearance }
    var preferredColorScheme: ColorScheme { PanelTheme.preferredColorScheme }
}

// MARK: - Design tokens

/// KeyLeap semantic visual tokens. All feature views should resolve color and motion here.
enum PanelDesign {
    static var recipe: ThemeRecipe { PanelTheme.current.recipe }
    static var isDark: Bool { PanelTheme.current.appearance == .dark }

    // MARK: - Backgrounds (theme-dependent)

    static var bgBase: Color { PanelTheme.current.palette.bgBase }
    static var bgElevated: Color { PanelTheme.current.palette.bgElevated }
    static var bgHighlight: Color { PanelTheme.current.palette.bgHighlight }
    static var bgHover: Color { PanelTheme.current.palette.bgHover }
    static var bgSidebar: Color { PanelTheme.current.palette.bgSidebar }

    // MARK: - Text (theme-dependent)

    static var textPrimary: Color { PanelTheme.current.palette.textPrimary }
    static var textSecondary: Color { PanelTheme.current.palette.textSecondary }
    static var textMuted: Color { PanelTheme.current.palette.textMuted }
    static var textDim: Color { PanelTheme.current.palette.textDim }

    // MARK: - Accents & semantic

    static var accent: Color { PanelTheme.current.palette.accent }
    static var accentSecondary: Color { PanelTheme.current.palette.accentSecondary }
    static var accentForeground: Color { PanelTheme.current.palette.accentForeground }
    static var danger: Color { PanelTheme.current.palette.danger }
    static var success: Color { PanelTheme.current.palette.success }
    static var warning: Color { PanelTheme.current.palette.warning }
    static var kindText: Color { PanelTheme.current.palette.kindText }
    static var kindLink: Color { PanelTheme.current.palette.kindLink }
    static var kindImage: Color { PanelTheme.current.palette.kindImage }
    static var qrTint: Color { PanelTheme.current.palette.qrTint }

    // MARK: - Borders & fills

    static var border: Color { PanelTheme.current.palette.border }
    static var borderSubtle: Color { PanelTheme.current.palette.borderSubtle }
    static var hairline: Color { border }
    /// 组内行分割线与卡片内部细分隔线：保持 0.5pt 极细原生分隔感。
    static var divider: Color {
        isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.075)
    }
    static var accentSoft: Color {
        accent.opacity(isDark ? 0.18 : 0.12)
    }
    static var pressedFill: Color {
        accent.opacity(isDark ? 0.24 : 0.16)
    }
    static var selectedFill: Color { accentSoft }
    /// 内容卡片被选中时的底色：保持原生中性清透。
    static var selectedCardFill: Color {
        isDark ? Color.white.opacity(0.10) : Color.white
    }
    /// 分段选择器中被选中的抬升滑块底色：保持纯净中性语义。
    static var segmentedThumbFill: Color {
        isDark ? Color.white.opacity(0.16) : Color.white
    }
    static var selectionAccentStyle: AnyShapeStyle {
        AnyShapeStyle(accent)
    }

    // MARK: - Compatibility aliases (existing call sites)

    static var primary: Color { accent }
    static var secondary: Color { accentSecondary }
    static var ink: Color { textPrimary }
    static var mutedInk: Color { textMuted }
    static var trayFill: Color { bgBase }
    static var trayChrome: Color { bgHighlight }
    static var cardFill: Color { bgElevated }
    static var subtleFill: Color { bgHighlight }
    /// 输入框、搜索框与分段选择器底槽。
    static var fieldFill: Color {
        isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.045)
    }
    static var controlFill: Color { bgHighlight }
    static var inspectorFill: Color { bgElevated }
    static var settingsBackground: Color { bgBase }
    static var settingsSidebar: Color { bgSidebar }
    static var settingsGroup: Color { bgElevated }

    // MARK: - Shadows (theme-dependent)

    static var trayShadow: Color {
        Color.black.opacity(PanelTheme.current.palette.trayShadowOpacity)
    }
    static var trayShadowRadius: CGFloat { PanelTheme.current.palette.trayShadowRadius }
    static var elevatedShadow: Color {
        Color.black.opacity(PanelTheme.current.palette.elevatedShadowOpacity)
    }

    static func cardShadow(isSelected: Bool) -> Color {
        Color.black.opacity(
            isSelected
                ? PanelTheme.current.palette.cardShadowSelectedOpacity
                : PanelTheme.current.palette.cardShadowNormalOpacity
        )
    }

    // MARK: - Geometry

    static var radius: CGFloat { recipe.metrics.controlCorner }
    static var trayRadius: CGFloat { recipe.metrics.panelCorner }
    static var cardRadius: CGFloat { recipe.metrics.cardCorner }
    static var toolbarIconSize: CGFloat { recipe.metrics.toolbarIconSize }
    static let spacingXS: CGFloat = 4
    static let spacingS: CGFloat = 8
    static let spacingM: CGFloat = 12
    static let spacingL: CGFloat = 16
    static let spacingXL: CGFloat = 24
    static var selectionBorderWidth: CGFloat {
        2
    }
    static var accentBarWidth: CGFloat { 3 }

    // MARK: - Motion

    static var pressAnimation: Animation {
        switch recipe.motion {
        case .fluid: .easeOut(duration: 0.10)
        case .precise: .easeOut(duration: 0.08)
        case .stepped: .linear(duration: 0.04)
        case .brutal: .linear(duration: 0.08)
        }
    }

    static var quickAnimation: Animation {
        switch recipe.motion {
        case .fluid: .easeOut(duration: 0.12)
        case .precise: .easeOut(duration: 0.10)
        case .stepped: .linear(duration: 0.06)
        case .brutal: .linear(duration: 0.10)
        }
    }

    static var selectionAnimation: Animation {
        switch recipe.motion {
        case .fluid: .snappy(duration: 0.18, extraBounce: 0.04)
        case .precise: .easeOut(duration: 0.14)
        case .stepped: .linear(duration: 0.08)
        case .brutal: .linear(duration: 0.10)
        }
    }

    static var panelAnimation: Animation {
        switch recipe.motion {
        case .fluid: .smooth(duration: 0.24)
        case .precise: .easeInOut(duration: 0.18)
        case .stepped: .linear(duration: 0.10)
        case .brutal: .linear(duration: 0.14)
        }
    }

    static var themeAnimation: Animation {
        recipe.motion == .stepped || recipe.motion == .brutal
            ? .linear(duration: 0.10)
            : .easeInOut(duration: 0.22)
    }

    // MARK: - Typography

    static var pageTitleFont: Font {
        .system(size: 20, weight: .semibold)
    }

    static var brandFont: Font {
        .system(size: 14, weight: .semibold)
    }

    static var sectionTitleFont: Font {
        .system(size: 14, weight: .semibold)
    }

    static var bodyFont: Font {
        .system(size: 13, weight: .regular)
    }

    static var labelFont: Font {
        .system(size: 12, weight: .medium)
    }

    static var captionFont: Font {
        .system(size: 11, weight: .regular)
    }

    static var utilityFont: Font {
        .system(size: 11, weight: .medium).monospacedDigit()
    }

    // MARK: - AppKit bridges

    static var nsBgBase: NSColor { PanelTheme.current.palette.nsBgBase }
    static var nsAccent: NSColor { NSColor(PanelTheme.current.palette.accent) }
    static var nsCardFill: NSColor { NSColor(PanelTheme.current.palette.bgElevated) }
    static var nsTextPrimary: NSColor { NSColor(PanelTheme.current.palette.textPrimary) }
    static var nsBorder: NSColor { NSColor(PanelTheme.current.palette.border) }
}

// MARK: - Hex color

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

// MARK: - Theme chrome

enum PanelShapeRole: Equatable {
    case panel
    case card
    case control
    case capsule
}

/// One shape shared by panels, cards and controls. Technical skins use a diagonal cut;
/// pixel skins use the same crisp 90-degree geometry at every component size.
struct PanelChromeShape: InsettableShape {
    private let style: ThemeShapeStyle
    private let role: PanelShapeRole
    private let corner: CGFloat
    private var insetAmount: CGFloat = 0

    init(
        role: PanelShapeRole,
        corner: CGFloat? = nil,
        definition: ThemeDefinition = PanelTheme.current
    ) {
        style = definition.recipe.shape
        self.role = role
        self.corner = corner ?? Self.defaultCorner(for: role, metrics: definition.recipe.metrics)
    }

    func path(in sourceRect: CGRect) -> Path {
        let rect = sourceRect.insetBy(dx: insetAmount, dy: insetAmount)
        guard rect.width > 0, rect.height > 0 else {
            return Path()
        }

        switch style {
        case .rounded:
            let radius = role == .capsule
                ? min(rect.width, rect.height) / 2
                : max(0, corner - insetAmount)
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
        case .chamfered:
            let cut = min(
                max(1, corner - insetAmount * 0.35),
                min(rect.width, rect.height) / 2
            )
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
            path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
            path.closeSubpath()
            return path
        case .square:
            return Rectangle().path(in: rect)
        }
    }

    func inset(by amount: CGFloat) -> PanelChromeShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    private static func defaultCorner(for role: PanelShapeRole, metrics: ThemeMetrics) -> CGFloat {
        switch role {
        case .panel:
            metrics.panelCorner
        case .card:
            metrics.cardCorner
        case .control, .capsule:
            metrics.controlCorner
        }
    }
}

/// Renders the selected theme's border recipe. Technical skins add only short localized
/// hazard/signal marks so compact lists keep a calm, uninterrupted reading rhythm.
struct PanelChromeBorder: View {
    let role: PanelShapeRole
    let color: Color
    let calibrationColor: Color
    let lineWidth: CGFloat
    let corner: CGFloat?
    let definition: ThemeDefinition

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        role: PanelShapeRole,
        color: Color,
        calibrationColor: Color? = nil,
        lineWidth: CGFloat = 1,
        corner: CGFloat? = nil,
        definition: ThemeDefinition = PanelTheme.current
    ) {
        self.role = role
        self.color = color
        self.calibrationColor = calibrationColor ?? color
        self.lineWidth = lineWidth
        self.corner = corner
        self.definition = definition
    }

    var body: some View {
        PanelChromeShape(role: role, corner: corner, definition: definition)
            .stroke(color, lineWidth: max(0.5, lineWidth))
            .allowsHitTesting(false)
    }
}

enum PanelBackdropLevel: Equatable {
    case base
    case elevated
    case sidebar
}

/// Static, inexpensive data grid. It is deliberately non-animated so scrolling card
/// content stays crisp and the texture never competes with clipboard previews.
struct PanelBackdrop: View {
    let level: PanelBackdropLevel
    let definition: ThemeDefinition
    let usesNativeGlass: Bool

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        level: PanelBackdropLevel,
        definition: ThemeDefinition = PanelTheme.current,
        usesNativeGlass: Bool = PanelTheme.usesNativeLiquidGlass
    ) {
        self.level = level
        self.definition = definition
        self.usesNativeGlass = usesNativeGlass
    }

    var body: some View {
        let _ = themeController.revision
        ZStack {
            if usesNativeGlass && definition.style == .glass && !reduceTransparency {
                NativeLiquidGlassBackdropVeil(level: level, definition: definition)
            } else {
                reduceTransparency ? ViewportBackdropColor.solid(fillColor) : fillColor
            }
        }
        .allowsHitTesting(false)
    }

    private var fillColor: Color {
        switch level {
        case .base:
            definition.palette.bgBase
        case .elevated:
            definition.palette.bgElevated
        case .sidebar:
            definition.palette.bgSidebar
        }
    }
}

/// 原生 Liquid Glass 容器上方的分层柔雾衬底：
/// - 侧栏（`.sidebar`）保持轻透折射并带温和冷雾/曜石染色，突显分栏层次；
/// - 浮窗底板（`.base` / `.elevated`）提供温润非纯透冰瓷/曜石柔雾衬底，托住上方卡片与液态玻璃胶囊。
private struct NativeLiquidGlassBackdropVeil: View {
    let level: PanelBackdropLevel
    let definition: ThemeDefinition

    var body: some View {
        let isDark = definition.appearance == .dark
        let opacity = PanelTheme.surfaceOpacity
        let separatorScale = NativeLiquidGlassPolicy.normalizedOpacity(opacity)
        let veilAlpha = level == .sidebar
            ? NativeLiquidGlassPolicy.sidebarVeilAlpha(surfaceOpacity: opacity, isDark: isDark)
            : NativeLiquidGlassPolicy.backdropVeilAlpha(surfaceOpacity: opacity, isDark: isDark)
        let baseSolid = ViewportBackdropColor.solid(
            level == .sidebar
                ? definition.palette.bgSidebar
                : (level == .elevated ? definition.palette.bgElevated : definition.palette.bgBase)
        )
        ZStack {
            if veilAlpha > 0.001 {
                baseSolid.opacity(veilAlpha)
            }
            if level == .sidebar {
                Color(isDark ? .black : .white)
                    .opacity((isDark ? 0.10 : 0.06) * (0.12 + 0.88 * separatorScale))
            } else if level == .elevated {
                Color.white
                    .opacity((isDark ? 0.035 : 0.10) * (0.12 + 0.88 * separatorScale))
            }
        }
    }
}

/// macOS 26+ 原生 Liquid Glass 统有着色与材质构造器（AppKit `NSGlassEffectView` 与 SwiftUI `.glassEffect` 共用）。
enum NativeLiquidGlass {
    /// 原生 `NSGlassEffectView` / `Glass.tint` 底层基础染色：
    /// macOS 26 玻璃着色器只要检测到 `R < G < B`（非零蓝色饱和度），就会提取色相并成倍放大成明显蓝色玻璃。
    /// 因此亮色「冰蓝流光」所有层级的玻璃着色器基底必须使用 **100% 无色差纯白 `(1, 1, 1)`（饱和度 = 0）**，
    /// 让玻璃本身保持苹果原生的纯净白水晶磨砂质感，蓝色仅由高对比度边框与强调控件点缀。
    private static func baseRGB(for layer: NativeLiquidGlassLayer, isDark: Bool) -> (CGFloat, CGFloat, CGFloat) {
        switch (layer, isDark) {
        case (_, false): (1.0, 1.0, 1.0)
        case (.panel, true): (0x10 / 255.0, 0x13 / 255.0, 0x19 / 255.0)
        case (.card, true): (0x1A / 255.0, 0x1F / 255.0, 0x28 / 255.0)
        case (.toolbar, true): (0x15 / 255.0, 0x19 / 255.0, 0x21 / 255.0)
        case (.control, true): (0x24 / 255.0, 0x2A / 255.0, 0x35 / 255.0)
        }
    }

    /// 将低 alpha 强调色薄雾（如 `selectedFill` / `pressedFill`）温和叠合到当前明暗基底 RGB，
    /// 亮色下克制混合比例，只留淡淡一缕冰蓝微光，绝不染蓝整个控件或卡片。
    private static func resolvedTintRGB(
        from base: Color?,
        fallbackLayer: NativeLiquidGlassLayer,
        isDark: Bool
    ) -> (CGFloat, CGFloat, CGFloat) {
        let (fr, fg, fb) = baseRGB(for: fallbackLayer, isDark: isDark)
        guard let base, let ns = NSColor(base).usingColorSpace(.sRGB) else {
            return (fr, fg, fb)
        }
        let a = ns.alphaComponent
        if a < 0.45 {
            let scale: CGFloat = isDark ? 1.05 : 0.72
            let mix = max(0, min(1, a * scale))
            return (
                fr * (1 - mix) + ns.redComponent * mix,
                fg * (1 - mix) + ns.greenComponent * mix,
                fb * (1 - mix) + ns.blueComponent * mix
            )
        }
        return (ns.redComponent, ns.greenComponent, ns.blueComponent)
    }

    static func nsTintColor(
        for layer: NativeLiquidGlassLayer,
        base: Color? = nil,
        definition: ThemeDefinition = PanelTheme.current,
        surfaceOpacity: Double = PanelTheme.surfaceOpacity
    ) -> NSColor? {
        let isDark = definition.appearance == .dark
        let alpha = NativeLiquidGlassPolicy.tintAlpha(
            surfaceOpacity: surfaceOpacity,
            isDark: isDark,
            layer: layer
        )
        guard alpha > 0.004 else { return nil }
        let (r, g, b) = resolvedTintRGB(from: base, fallbackLayer: layer, isDark: isDark)
        return NSColor(srgbRed: r, green: g, blue: b, alpha: CGFloat(alpha))
    }

    static func tintColor(
        for layer: NativeLiquidGlassLayer,
        base: Color? = nil,
        definition: ThemeDefinition = PanelTheme.current,
        surfaceOpacity: Double = PanelTheme.surfaceOpacity
    ) -> Color? {
        let isDark = definition.appearance == .dark
        let alpha = NativeLiquidGlassPolicy.tintAlpha(
            surfaceOpacity: surfaceOpacity,
            isDark: isDark,
            layer: layer
        )
        guard alpha > 0.004 else { return nil }
        let (r, g, b) = resolvedTintRGB(from: base, fallbackLayer: layer, isDark: isDark)
        return Color(red: r, green: g, blue: b, opacity: alpha)
    }

    @available(macOS 26.0, *)
    static func glass(
        for layer: NativeLiquidGlassLayer,
        base: Color? = nil,
        interactive: Bool = false,
        definition: ThemeDefinition = PanelTheme.current,
        surfaceOpacity: Double = PanelTheme.surfaceOpacity
    ) -> Glass {
        let style: Glass = base == nil ? .regular : .clear
        let tinted: Glass
        if let base, let tint = tintColor(for: layer, base: base, definition: definition, surfaceOpacity: surfaceOpacity) {
            tinted = style.tint(tint)
        } else {
            tinted = style
        }
        return interactive ? tinted.interactive() : tinted
    }

    /// 独立分栏工作台（设置右侧详情区、拼图画布区）的沉稳内容衬底：
    /// 非原生液态玻璃下返回 `.clear`（交由底层常规 `PanelBackdrop` 绘制），原生液态玻璃下铺设非纯透冰瓷/曜石画布。
    @MainActor
    static func contentCanvasFill(
        for baseColor: Color,
        reduceTransparency: Bool
    ) -> Color {
        guard PanelTheme.usesNativeLiquidGlass, !reduceTransparency else {
            return .clear
        }
        let alpha = NativeLiquidGlassPolicy.contentCanvasAlpha(
            surfaceOpacity: PanelTheme.surfaceOpacity,
            isDark: PanelDesign.isDark
        )
        return ViewportBackdropColor.solid(baseColor).opacity(alpha)
    }

    /// 位于原生液态玻璃窗口内部的卡片/设置分组的自适应单层抬升底色。
    @MainActor
    static func innerSurfaceFill(
        for baseColor: Color,
        reduceTransparency: Bool
    ) -> Color {
        guard PanelTheme.usesNativeLiquidGlass, !reduceTransparency else {
            return baseColor
        }
        let isDark = PanelDesign.isDark
        let alpha = NativeLiquidGlassPolicy.innerCardFillAlpha(
            surfaceOpacity: PanelTheme.surfaceOpacity,
            isDark: isDark
        )
        let (r, g, b) = resolvedTintRGB(from: baseColor, fallbackLayer: .card, isDark: isDark)
        return Color(red: r, green: g, blue: b, opacity: alpha)
    }

    /// 位于原生液态玻璃窗口内部的搜索框、数字输入槽、分段底轨与进度条轨道的自适应内凹底色。
    @MainActor
    static func recessedWellFill(
        for baseColor: Color,
        reduceTransparency: Bool
    ) -> Color {
        guard PanelTheme.usesNativeLiquidGlass, !reduceTransparency else {
            return baseColor
        }
        let isDark = PanelDesign.isDark
        let alpha = NativeLiquidGlassPolicy.recessedWellAlpha(
            surfaceOpacity: PanelTheme.surfaceOpacity,
            isDark: isDark
        )
        if isDark {
            return Color(hex: 0x080A0F, opacity: alpha)
        }
        return ViewportBackdropColor.solid(baseColor).opacity(alpha)
    }

    /// 交互式液态玻璃控件（按钮、图标按钮、胶囊芯片）下方的非纯透珠光/曜石垫层。
    @MainActor
    static func controlUnderlayFill(
        for baseColor: Color,
        isDark: Bool = PanelDesign.isDark,
        surfaceOpacity: Double = PanelTheme.surfaceOpacity
    ) -> Color {
        let alpha = NativeLiquidGlassPolicy.controlUnderlayAlpha(
            surfaceOpacity: surfaceOpacity,
            isDark: isDark
        )
        let (r, g, b) = resolvedTintRGB(from: baseColor, fallbackLayer: .control, isDark: isDark)
        return Color(red: r, green: g, blue: b, opacity: alpha)
    }
}

/// 跨版本原生液态玻璃形状背景：macOS 26+ 且流光玻璃启用原生材质时调用 `.glassEffect`，
/// 其余情况或开启「减弱透明度」时自动回落到常规填充。
struct NativeLiquidGlassBackground<S: Shape, Fallback: View>: View {
    let shape: S
    let layer: NativeLiquidGlassLayer
    let tintBase: Color?
    let interactive: Bool
    let fallback: Fallback

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        shape: S,
        layer: NativeLiquidGlassLayer,
        tintBase: Color? = nil,
        interactive: Bool = false,
        @ViewBuilder fallback: () -> Fallback
    ) {
        self.shape = shape
        self.layer = layer
        self.tintBase = tintBase
        self.interactive = interactive
        self.fallback = fallback()
    }

    var body: some View {
        let _ = themeController.revision
        if #available(macOS 26.0, *), PanelTheme.usesNativeLiquidGlass, !reduceTransparency {
            let glassTintBase: Color? = {
                if !PanelDesign.isDark,
                   let tintBase,
                   let ns = NSColor(tintBase).usingColorSpace(.sRGB),
                   ns.alphaComponent >= 0.45
                {
                    return nil
                }
                return tintBase
            }()
            ZStack {
                if layer == .control {
                    shape.fill(NativeLiquidGlass.controlUnderlayFill(for: tintBase ?? PanelDesign.controlFill))
                } else if layer == .toolbar {
                    let veilAlpha = NativeLiquidGlassPolicy.backdropVeilAlpha(
                        surfaceOpacity: PanelTheme.surfaceOpacity,
                        isDark: PanelDesign.isDark
                    )
                    if veilAlpha > 0.001 {
                        shape.fill(ViewportBackdropColor.solid(PanelDesign.bgElevated).opacity(veilAlpha))
                    }
                }
                Color.clear
                    .glassEffect(
                        NativeLiquidGlass.glass(
                            for: layer,
                            base: glassTintBase,
                            interactive: interactive
                        ),
                        in: shape
                    )
                    .opacity(NativeLiquidGlassPolicy.glassViewAlpha(surfaceOpacity: PanelTheme.surfaceOpacity))
            }
        } else {
            fallback
        }
    }
}

/// AppKit `NSGlassEffectView` 的无命中包装：不会拦截点击/拖拽事件，
/// 且在 SwiftUI 旋转（`.rotationEffect`）、缩放与滚动惯性动画下保持精确边界，
/// 避免 SwiftUI `.glassEffect` 在旋转态出现 SDF 外扩与双重轮廓。
@available(macOS 26.0, *)
final class NonInteractiveGlassEffectView: NSGlassEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

struct NativeVisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active
    var appearance: NSAppearance? = nil

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.appearance = appearance
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material { nsView.material = material }
        if nsView.blendingMode != blendingMode { nsView.blendingMode = blendingMode }
        if nsView.state != state { nsView.state = state }
        if nsView.appearance != appearance { nsView.appearance = appearance }
    }
}

enum PanelGlassLayer: Equatable {
    case content
}

/// Adds material only where it serves interaction hierarchy. Content cards receive a
/// lighter treatment than controls so text and previews remain the visual focus.
struct PanelSurfaceFill: View {
    let role: PanelShapeRole
    let color: Color
    let corner: CGFloat?

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        role: PanelShapeRole,
        color: Color,
        glassLayer _: PanelGlassLayer = .content,
        corner: CGFloat? = nil
    ) {
        self.role = role
        self.color = color
        self.corner = corner
    }

    var body: some View {
        let _ = themeController.revision
        let shape = PanelChromeShape(role: role, corner: corner)
        if PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency) {
            shape
                .fill(NativeLiquidGlass.innerSurfaceFill(for: color, reduceTransparency: reduceTransparency))
        } else {
            shape.fill(reduceTransparency ? ViewportBackdropColor.solid(color) : color)
        }
    }
}

// MARK: - Native macOS frosted & liquid glass (non-clothesline panels)

/// 浮窗与独立窗口的 AppKit 原生玻璃容器视图。
///
/// - macOS 26+ 且流光玻璃启用原生材质时，将无命中 `NonInteractiveGlassEffectView` 恒定挂在 `NSHostingView` 下方：
///   1. **绝不在运行期拆装 `hostingView`（`removeFromSuperview`）**，防止按住设置页 `NSSlider` 拖到 100% 切换实色时脱离 `NSWindow` 导致滑块跳回 0%；
///   2. 全程固定 `.clear` 材质并支持在低不透明度平滑衰减玻璃层自身 alpha，同时上层文字、图标与控件保持 100% 清晰；
/// - 其余半透明场景（经典自绘流光或低版本 macOS 14/15）将 `NSVisualEffectView` 置于最底层。
final class PanelVibrancyContainerView: NSView {
    private let vibrancyView: PanelVibrancyNSView
    private var nativeGlassView: NSView?
    private let hostingView: NSView
    private let cornerOverride: CGFloat?
    /// 为 true 时仅在 macOS 26+ 原生液态玻璃下启用玻璃容器，其余主题保持窗口原有不透明行为（如设置/拼图窗口）。
    private let nativeGlassOnly: Bool

    init(
        hostingView: NSView,
        cornerRadiusOverride: CGFloat? = nil,
        nativeGlassOnly: Bool = false
    ) {
        self.vibrancyView = PanelVibrancyNSView()
        self.hostingView = hostingView
        self.cornerOverride = cornerRadiusOverride
        self.nativeGlassOnly = nativeGlassOnly
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        vibrancyView.blendingMode = .behindWindow
        vibrancyView.state = .active
        vibrancyView.isEmphasized = false
        vibrancyView.translatesAutoresizingMaskIntoConstraints = false

        hostingView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(vibrancyView)
        addSubview(hostingView)
        NSLayoutConstraint.activate([
            vibrancyView.leadingAnchor.constraint(equalTo: leadingAnchor),
            vibrancyView.trailingAnchor.constraint(equalTo: trailingAnchor),
            vibrancyView.topAnchor.constraint(equalTo: topAnchor),
            vibrancyView.bottomAnchor.constraint(equalTo: bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        applyTheme()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @MainActor
    func applyTheme(isSuppressed: Bool = false) {
        let nsAppearance = PanelTheme.nsAppearance
        appearance = nsAppearance
        hostingView.appearance = nsAppearance

        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let shouldUseNativeGlass = !isSuppressed
            && PanelTheme.usesNativeLiquidGlass
            && !reduceTransparency

        if #available(macOS 26.0, *), shouldUseNativeGlass {
            let glassView = ensureNativeGlassView()
            let opacity = PanelTheme.surfaceOpacity
            // 独立分栏窗口（如设置/拼图，`nativeGlassOnly == true`）主内容区自带沉稳画布衬底，
            // 底层玻璃减淡染色以让左侧液态玻璃导航栏更通透灵动。
            let effectiveGlassOpacity = nativeGlassOnly ? opacity * 0.68 : opacity
            vibrancyView.isHidden = true
            glassView.isHidden = false
            glassView.appearance = nsAppearance
            glassView.cornerRadius = cornerOverride ?? PanelDesign.trayRadius
            glassView.style = .clear
            glassView.tintColor = NativeLiquidGlass.nsTintColor(for: .panel, surfaceOpacity: effectiveGlassOpacity)
            glassView.alphaValue = CGFloat(NativeLiquidGlassPolicy.glassViewAlpha(surfaceOpacity: opacity))
            return
        }

        if #available(macOS 26.0, *), let glassView = nativeGlassView as? NonInteractiveGlassEffectView {
            glassView.isHidden = true
        }

        let shouldShowVibrancy = !nativeGlassOnly
            && !isSuppressed
            && PanelTheme.isTranslucent
            && !reduceTransparency
        vibrancyView.isHidden = !shouldShowVibrancy
        guard shouldShowVibrancy else { return }
        let isDark = PanelDesign.isDark
        vibrancyView.material = isDark ? .hudWindow : .popover
        vibrancyView.appearance = nsAppearance
        vibrancyView.shapeStyle = PanelDesign.recipe.shape
        vibrancyView.cornerRadius = cornerOverride ?? PanelDesign.trayRadius
    }

    @available(macOS 26.0, *)
    private func ensureNativeGlassView() -> NonInteractiveGlassEffectView {
        if let existing = nativeGlassView as? NonInteractiveGlassEffectView {
            return existing
        }
        let glassView = NonInteractiveGlassEffectView()
        glassView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glassView, positioned: .below, relativeTo: hostingView)
        NSLayoutConstraint.activate([
            glassView.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassView.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassView.topAnchor.constraint(equalTo: topAnchor),
            glassView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        nativeGlassView = glassView
        return glassView
    }
}

final class PanelVibrancyNSView: NSVisualEffectView {
    var shapeStyle: ThemeShapeStyle = .rounded {
        didSet {
            if oldValue != shapeStyle {
                updateMaskIfNeeded(force: true)
            }
        }
    }

    var cornerRadius: CGFloat = 18 {
        didSet {
            if abs(oldValue - cornerRadius) > 0.1 {
                updateMaskIfNeeded(force: true)
            }
        }
    }

    private var lastMaskedSize: CGSize = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        updateMaskIfNeeded(force: false)
    }

    private func updateMaskIfNeeded(force: Bool) {
        let size = bounds.size
        guard size.width > 1, size.height > 1 else { return }
        guard force
            || abs(size.width - lastMaskedSize.width) > 0.5
            || abs(size.height - lastMaskedSize.height) > 0.5
        else { return }
        lastMaskedSize = size

        if shapeStyle == .square {
            maskImage = nil
            return
        }

        let rect = CGRect(origin: .zero, size: size)
        let style = shapeStyle
        let corner = cornerRadius
        maskImage = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            let cgPath: CGPath
            switch style {
            case .rounded:
                let radius = min(corner, min(size.width, size.height) * 0.5)
                cgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            case .chamfered:
                let cut = min(max(1, corner), min(size.width, size.height) * 0.5)
                let path = CGMutablePath()
                path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
                path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
                path.closeSubpath()
                cgPath = path
            case .square:
                cgPath = CGPath(rect: rect, transform: nil)
            }
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.addPath(cgPath)
                ctx.fillPath()
            }
            return true
        }
    }
}

// MARK: - Surfaces

struct PremiumPanelBackground: ViewModifier {
    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let _ = themeRevision
        let usesNativeGlass = PanelTheme.usesNativeLiquidGlass && !reduceTransparency
        content
            .background(
                PanelBackdrop(level: .base)
                    .clipShape(PanelChromeShape(role: .panel))
                    .shadow(
                        color: usesNativeGlass ? .clear : PanelDesign.trayShadow,
                        radius: PanelDesign.trayShadowRadius,
                        x: 0,
                        y: 14
                    )
            )
            .contentShape(PanelChromeShape(role: .panel))
            .overlay {
                if !usesNativeGlass {
                    PanelChromeBorder(
                        role: .panel,
                        color: PanelDesign.borderSubtle,
                        calibrationColor: PanelDesign.accent
                    )
                }
            }
    }
}

struct PasteCardSurface: ViewModifier {
    var isAttention = false
    var isSelected = false
    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let _ = themeRevision
        let radius: CGFloat = 12
        content
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(PanelDesign.cardFill)
                    .shadow(
                        color: PanelDesign.cardShadow(isSelected: isSelected),
                        radius: isSelected ? 8 : 4,
                        x: 0,
                        y: isSelected ? 3 : 1.5
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        borderColor,
                        lineWidth: isSelected || isAttention ? 2 : 0.5
                    )
            )
            .animation(reduceMotion ? nil : PanelDesign.selectionAnimation, value: isSelected)
    }

    private var borderColor: Color {
        if isAttention {
            return PanelDesign.danger.opacity(0.75)
        }
        if isSelected {
            return PanelDesign.accent
        }
        return PanelDesign.hairline
    }
}

struct CapsuleActionButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        CapsuleActionButtonBody(configuration: configuration, isProminent: isProminent)
    }
}

/// 胶囊按钮的外观。放在单独的视图里，才能订阅主题变化：
/// `ButtonStyle` 自身的结果会被缓存，切换主题后边框和底色要等悬停才更新。
private struct CapsuleActionButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isProminent: Bool

    @Environment(\.isEnabled) private var isEnabled
    @ObservedObject private var themeController = PanelThemeController.shared
    @State private var isHovering = false

    var body: some View {
        let _ = themeController.revision
        let isDark = PanelDesign.isDark
        let corner: CGFloat = 6
        let fill: Color = {
            if isProminent {
                if configuration.isPressed { return Color.accentColor.opacity(0.82) }
                if isHovering { return Color.accentColor.opacity(0.92) }
                return Color.accentColor
            }
            if isDark {
                if configuration.isPressed { return Color.white.opacity(0.18) }
                return isHovering ? Color.white.opacity(0.15) : Color.white.opacity(0.10)
            } else {
                if configuration.isPressed { return Color(nsColor: .controlColor).opacity(0.9) }
                return isHovering ? Color.white : Color.white.opacity(0.96)
            }
        }()
        let borderColor: Color = {
            if isProminent {
                return Color.white.opacity(isDark ? 0.16 : 0.22)
            }
            return isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.14)
        }()

        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(minHeight: 26)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isProminent ? Color.white : PanelDesign.textPrimary)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(fill)
                    .shadow(
                        color: (!isDark && !isProminent && isEnabled) ? Color.black.opacity(0.06) : .clear,
                        radius: 1,
                        x: 0,
                        y: 0.5
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.5)
            )
            .opacity(!isEnabled ? 0.42 : (configuration.isPressed ? 0.90 : 1))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .onHover { isHovering = $0 }
    }
}

struct HoverSurfaceButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 8
    var hoverFill: Color? = nil
    var pressedFill: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        HoverSurfaceButtonBody(
            configuration: configuration,
            cornerRadius: cornerRadius,
            hoverFill: hoverFill,
            pressedFill: pressedFill
        )
    }
}

private struct HoverSurfaceButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let cornerRadius: CGFloat
    let hoverFill: Color?
    let pressedFill: Color?

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        let _ = themeController.revision
        let activeHover = hoverFill ?? (PanelDesign.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
        let activePressed = pressedFill ?? (PanelDesign.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.09))
        let fill: Color = if !isEnabled {
            .clear
        } else if configuration.isPressed {
            activePressed
        } else if isHovering {
            activeHover
        } else {
            .clear
        }
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onHover { isHovering = $0 }
    }
}

struct IconOnlyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IconOnlyButtonBody(configuration: configuration)
    }
}

private struct IconOnlyButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    /// 直接订阅主题控制器：只靠环境值时，按钮样式等被 SwiftUI 缓存的部分
    /// 切换主题后不会重画，要等悬停之类的内部状态变化才更新。
    @ObservedObject private var themeController = PanelThemeController.shared
    private var themeRevision: UInt { themeController.revision }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        let _ = themeRevision
        let fill: Color = {
            if configuration.isPressed { return PanelDesign.pressedFill }
            if isHovering { return PanelDesign.bgHover }
            return Color.clear
        }()
        configuration.label
            .frame(width: 26, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .opacity(isEnabled ? 1 : 0.42)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: isHovering)
            .onHover { isHovering = $0 }
    }
}

private struct PanelHoverSurface: ViewModifier {
    var cornerRadius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var themeController = PanelThemeController.shared
    @State private var isHovering = false

    func body(content: Content) -> some View {
        let _ = themeController.revision
        return content
            .background {
                if isHovering {
                    PanelChromeShape(role: .control, corner: cornerRadius)
                        .fill(PanelDesign.bgHighlight)
                }
            }
            .overlay {
                if isHovering {
                    PanelChromeBorder(
                        role: .control,
                        color: PanelDesign.accent.opacity(0.28),
                        calibrationColor: PanelDesign.accentSecondary,
                        corner: cornerRadius
                    )
                }
            }
            .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: isHovering)
            .onHover { isHovering = $0 }
    }
}

extension View {
    func premiumPanelBackground() -> some View {
        modifier(PremiumPanelBackground())
    }

    func pasteCardSurface(isAttention: Bool = false, isSelected: Bool = false) -> some View {
        modifier(PasteCardSurface(isAttention: isAttention, isSelected: isSelected))
    }

    func panelHoverSurface(cornerRadius: CGFloat = PanelDesign.radius) -> some View {
        modifier(PanelHoverSurface(cornerRadius: cornerRadius))
    }

    /// Observe theme controller + apply preferred color scheme so panels repaint on switch.
    func appColorScheme() -> some View {
        modifier(AppColorSchemeModifier())
    }
}

private struct AppColorSchemeModifier: ViewModifier {
    @ObservedObject private var theme = PanelThemeController.shared

    func body(content: Content) -> some View {
        let _ = theme.revision
        content
            .preferredColorScheme(theme.preferredColorScheme)
            .tint(PanelDesign.accent)
    }
}

private struct PanelCompactToolbarKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 紧凑工具栏：按钮、搜索框和筛选项整体缩小一档，用于标准卡片栏的顶栏。
    var panelCompactToolbar: Bool {
        get { self[PanelCompactToolbarKey.self] }
        set { self[PanelCompactToolbarKey.self] = newValue }
    }
}

@MainActor
enum ViewportBackdropColor {
    private static var solidCache: [Color: Color] = [:]

    /// Strips any alpha from translucent theme tokens so reduce-transparency backgrounds stay solid.
    static func solid(_ color: Color) -> Color {
        if let cached = solidCache[color] {
            return cached
        }
        let resolved: Color
        if let srgb = NSColor(color).usingColorSpace(.sRGB) {
            resolved = Color(nsColor: srgb.withAlphaComponent(1))
        } else {
            resolved = color
        }
        if solidCache.count >= 64 {
            solidCache.removeAll(keepingCapacity: true)
        }
        solidCache[color] = resolved
        return resolved
    }
}
