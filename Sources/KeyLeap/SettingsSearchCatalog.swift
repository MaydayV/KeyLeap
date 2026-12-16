import KeyLeapCore
import SwiftUI

struct SettingsSearchEntry: Identifiable {
    let id: String
    let section: SettingsSection
    let groupTitle: String
    let title: String
    let summary: String
    let keywords: String
    var expandSoundEvents: Bool = false
    var expandHistoryTabs: Bool = false
    var targetID: String? = nil

    func matches(tokens: [String]) -> Bool {
        let traditionalKeywords = TraditionalChineseConverter.convert(keywords)
        let haystack = "\(section.title) \(groupTitle) \(title) \(summary) \(keywords) \(traditionalKeywords)".lowercased()
        return tokens.allSatisfy { haystack.contains($0) }
    }
}

enum SettingsSearchCatalog {
    static var entries: [SettingsSearchEntry] {
        [
            SettingsSearchEntry(
                id: "clip.paste_behavior",
                section: .clipboard,
                groupTitle: L("粘贴项目", "Paste Items"),
                title: L("粘贴行为与始终纯文本粘贴", "Paste Behavior & Always Plain Text"),
                summary: L("选择粘贴到当前活动应用或仅复制到剪贴板，以及默认纯文本粘贴", "Paste directly to active app or copy only, plus always-plain-text toggle"),
                keywords: "paste copy plain text clipboard 粘贴 复制 纯文本 活动应用",
                targetID: "paste_behavior"
            ),
            SettingsSearchEntry(
                id: "clip.privacy",
                section: .clipboard,
                groupTitle: L("隐私保护", "Privacy"),
                title: L("屏幕共享隐藏、忽略机密与瞬时内容", "Screen Sharing Privacy, Confidential & Transient Rules"),
                summary: L("共享屏幕或录屏时隐藏历史面板，控制密码管理器机密与瞬时数据过滤", "Hide panels during screen sharing and toggle confidential/transient filtering"),
                keywords: "privacy screen sharing hide confidential transient password 隐私 屏幕共享 隐藏 录屏 机密 瞬时 密码",
                targetID: "privacy_protection"
            ),
            SettingsSearchEntry(
                id: "shortcuts.quick_paste",
                section: .shortcuts,
                groupTitle: L("历史面板修饰键", "History Panel Modifiers"),
                title: L("快速粘贴（1…9）与纯文本修饰键", "Quick Paste (1…9) & Plain Text Modifiers"),
                summary: L("自定义历史面板 1–9 快速粘贴修饰键与纯文本切换键", "Configure 1–9 quick paste and plain-text modifier keys"),
                keywords: "quick paste plain text modifier command option shift control 快速粘贴 纯文本 修饰键 1-9",
                targetID: "quick_paste_modifier"
            ),
            // MARK: - General
            SettingsSearchEntry(
                id: "gen.language",
                section: .general,
                groupTitle: L("基本", "General"),
                title: L("语言", "Language"),
                summary: L(
                    "跟随系统、简体中文、繁體中文或 English 即时切换",
                    "跟隨系統、简体中文、繁體中文或 English 即時切換",
                    "Follow System, Simplified Chinese, Traditional Chinese, or English"
                ),
                keywords: "language 中文 英文 双语 简体 繁体 繁體 traditional zh-hant locale"
            ),
            SettingsSearchEntry(
                id: "gen.launch",
                section: .general,
                groupTitle: L("基本", "General"),
                title: L("开机自启动", "Launch at Login"),
                summary: L("登录 macOS 时在后台自动启动 \(AppIdentity.displayName)", "Start \(AppIdentity.displayName) automatically when signing in"),
                keywords: "login startup autostart 自启 开机"
            ),
            SettingsSearchEntry(
                id: "app.appearance",
                section: .general,
                groupTitle: L("外观", "Appearance"),
                title: L("外观模式（跟随系统 / 浅色 / 深色）", "Appearance Mode (System / Light / Dark)"),
                summary: L("跟随 macOS 系统明暗、原生毛玻璃与 Liquid Glass 外观", "Adapts to System, Light, or Dark mode with native macOS glass materials"),
                keywords: "appearance dark light system glass 浅色 深色 跟随系统 外观 主题",
                targetID: "native_appearance"
            ),
            SettingsSearchEntry(
                id: "gen.sound",
                section: .general,
                groupTitle: L("操作音效", "Sound Feedback"),
                title: L("操作音效与音量", "Sound Feedback & Volume"),
                summary: L("复制、粘贴、截图与录屏完成提示音，录屏时自动静音", "Subtle audio cues for copy, paste, capture, and recording"),
                keywords: "sound audio volume 声音 音效 提示音 音量"
            ),
            SettingsSearchEntry(
                id: "gen.sound_events",
                section: .general,
                groupTitle: L("操作音效", "Sound Feedback"),
                title: L("自定义各事件音色", "Customize Event Sounds"),
                summary: L("分别配置复制、粘贴、截图等音色，支持 ~/Library/Sounds", "Per-event sound picker and custom ~/Library/Sounds audio"),
                keywords: "sound event custom aiff wav mp3 音色 自定义音效",
                expandSoundEvents: true,
                targetID: "sound_events"
            ),
            SettingsSearchEntry(
                id: "mon.popover",
                section: .systemMonitor,
                groupTitle: L("控制中心监控卡片", "Control Center Monitor Cards"),
                title: L("控制中心监控卡片、模块与 Top 进程", "Control Center Monitor Cards, Modules & Top Processes"),
                summary: L("自由开关 CPU、内存、网络与磁盘卡片，并配置 Top 3 / 5 进程", "Toggle CPU, RAM, Network, and Disk cards and configure Top 3/5 processes"),
                keywords: "monitor stats cpu ram memory network disk control center top process 监控 控制中心 进程",
                targetID: "system_monitor"
            ),
            SettingsSearchEntry(
                id: "mon.menubar",
                section: .systemMonitor,
                groupTitle: L("菜单栏实时指标", "Menu Bar Live Metrics"),
                title: L("菜单栏实时显示 CPU / 内存 / 网速 / 磁盘", "Menu Bar Live CPU / RAM / Network / Disk"),
                summary: L("常驻菜单栏指示器，支持带标签与极简样式及实时宽度预览", "Pin live metrics to the menu bar with labeled or compact styles"),
                keywords: "menubar statusbar cpu ram speed disk label compact 菜单栏 状态栏 网速 极简",
                targetID: "system_monitor_menubar"
            ),
            SettingsSearchEntry(
                id: "mon.sampling",
                section: .systemMonitor,
                groupTitle: L("采样与单位", "Sampling & Units"),
                title: L("监控刷新频率与网速单位", "Monitor Refresh Interval & Network Units"),
                summary: L("调整 1-5 秒刷新间隔及字节/比特单位（空闲 0 占用）", "Configure 1-5s refresh interval and KB/s vs Kbps units"),
                keywords: "interval hz seconds kbps mbps bytes bits 刷新频率 网速单位",
                targetID: "system_monitor_sampling"
            ),
            SettingsSearchEntry(
                id: "gen.updates",
                section: .general,
                groupTitle: L("更新", "Updates"),
                title: L("软件更新、自动安装与测试版（Beta）", "Software Update, Auto-Install & Beta"),
                summary: L("手动检查更新、每小时后台检查与自动下载安装", "Check for updates now, enable auto-install, or opt into Beta"),
                keywords: "update sparkle check beta prerelease 更新 升级 版本 测试版 自动安装"
            ),

            // MARK: - Clipboard
            SettingsSearchEntry(
                id: "clip.pause",
                section: .clipboard,
                groupTitle: L("采集与搜索", "Capture & Search"),
                title: L("暂停监听剪贴板", "Pause Clipboard Monitoring"),
                summary: L("临时停止记录新复制的文本与图片", "Temporarily stop capturing new clipboard items"),
                keywords: "pause monitor 暂停 监听 隐私"
            ),
            SettingsSearchEntry(
                id: "clip.ocr_index",
                section: .clipboard,
                groupTitle: L("采集与搜索", "Capture & Search"),
                title: L("剪贴板图片后台文字搜索（OCR 索引）", "Offline Clipboard Image Search (OCR)"),
                summary: L("在后台离线识别历史图片中的文字，支持在剪贴板直接搜图内文字", "Recognize text inside copied images in the background for clipboard search"),
                keywords: "ocr image search index clipboard 图片 搜图 文字 搜索 离线 索引",
                targetID: "clipboard_ocr_index"
            ),
            SettingsSearchEntry(
                id: "clip.panel_layout",
                section: .clipboard,
                groupTitle: L("面板布局与交互", "Panel Layout & Interaction"),
                title: L("历史面板位置与自动隐藏", "History Position & Auto-Hide"),
                summary: L("设置历史面板底部/顶部停靠以及点击外部自动收起", "Dock History bottom/top and toggle auto-hide on click outside"),
                keywords: "cards dock position bottom top autohide 卡片栏 底部 顶部 自动隐藏"
            ),
            SettingsSearchEntry(
                id: "clip.history_tabs",
                section: .clipboard,
                groupTitle: L("历史面板标签栏", "History Panel Tabs"),
                title: L("历史面板标签栏排序与显隐", "History Tabs Order & Visibility"),
                summary: L("自定义全部、收藏、文本、链接、图片、待办、二维码 7 个标签顺序", "Reorder or hide the 7 shared tabs across History panels"),
                keywords: "tabs order hide 标签 分类 排序 隐藏 ⌥1",
                expandHistoryTabs: true
            ),
            SettingsSearchEntry(
                id: "clip.ignored_apps",
                section: .clipboard,
                groupTitle: L("忽略的应用（隐私保护）", "Ignored Applications (Privacy)"),
                title: L("密码管理器与隐私应用黑名单", "Ignored Apps & Password Manager Blacklist"),
                summary: L("配置不记录剪贴板历史的应用 Bundle ID 列表", "Manage Bundle IDs excluded from clipboard capture"),
                keywords: "ignore privacy password 1password keychain bitwarden keepass 黑名单 忽略 隐私 密码",
                targetID: "ignored_apps"
            ),

            // MARK: - Shortcuts
            SettingsSearchEntry(
                id: "key.global",
                section: .shortcuts,
                groupTitle: L("全局快捷键", "Global Shortcuts"),
                title: L("历史、截图、OCR、翻译、录屏、待办与拼图全局快捷键", "Global Shortcuts (History, Screenshot, OCR, Translate, Record, Todos, Collage)"),
                summary: L("录制系统级全局唤醒快捷键，按下立即生效", "Configure system-wide hotkeys; changes take effect immediately"),
                keywords: "hotkey shortcut global 快捷键 热键 历史 截图 翻译 录屏 待办 拼图 ocr translate record"
            ),
            SettingsSearchEntry(
                id: "key.pin_through",
                section: .shortcuts,
                groupTitle: L("全局快捷键", "Global Shortcuts"),
                title: L("切换贴图穿透快捷键", "Toggle Pin Click-Through Shortcut"),
                summary: L("一键切换所有屏幕贴图的鼠标点击穿透状态（默认 ⇧⌥⌘P）", "Toggle mouse click-through across all floating screen pins"),
                keywords: "pin click through 贴图 钉图 鼠标穿透 穿透"
            ),
            SettingsSearchEntry(
                id: "key.paste_queue_next",
                section: .shortcuts,
                groupTitle: L("全局快捷键", "Global Shortcuts"),
                title: L("顺序粘贴下一条快捷键", "Paste Next in Queue Shortcut"),
                summary: L("顺序粘贴队列激活时，直接粘贴下一条并推进队列", "Paste the next queued item and advance when Paste Queue is active"),
                keywords: "paste queue fifo lifo next 顺序粘贴 队列 下一条"
            ),
            SettingsSearchEntry(
                id: "key.in_panel",
                section: .shortcuts,
                groupTitle: L("截图面板快捷键", "Screenshot Panel Shortcuts"),
                title: L("面板内与截图工具栏单键快捷键", "In-Panel & Screenshot Toolbar Shortcuts"),
                summary: L("自定义贴图、收藏、长截图、AI 识别、AI 翻译、录屏与取色器按键", "Customize Pin, Favorite, Save, Long Capture, AI OCR, AI Translate, Record, and Color Picker keys"),
                keywords: "toolbar single key pin favorite translate 单键 收藏 贴图 取色 长截图 翻译"
            ),

            // MARK: - Quick Actions & Presets
            SettingsSearchEntry(
                id: "qa.clipboard",
                section: .quickActions,
                groupTitle: L("剪贴板快速操作", "Clipboard Quick Actions"),
                title: L("快速操作规则（直接粘贴/贴图/下载第 1–5 项）", "Quick Action Rules (#1–#5 Paste / Pin / Download)"),
                summary: L("绑定全局快捷键直接处理指定分类的前 5 条记录", "Bind hotkeys to paste, pin, or download items #1–#5"),
                keywords: "quick action paste 第1项 快速操作 直接粘贴",
                targetID: "quick_actions"
            ),
            SettingsSearchEntry(
                id: "qa.presets",
                section: .quickActions,
                groupTitle: L("快速截图预设", "Quick Capture Presets"),
                title: L("快速截图预设与直出快捷键", "Quick Capture Presets & Direct Shortcuts"),
                summary: L("为常用截图动作与指定保存目录绑定全局直出快捷键", "Bind global shortcuts to capture directly with custom action and folder"),
                keywords: "screenshot preset direct copy pin save 快速预设 截图直出",
                targetID: "screenshot_quick_presets"
            ),

            // MARK: - Storage
            SettingsSearchEntry(
                id: "storage.heatmap",
                section: .storage,
                groupTitle: L("存储与统计", "Storage & Stats"),
                title: L("53 周用量热力图（复制 / 粘贴 / 截图统计）", "53-Week Usage Heatmap (Copy / Paste / Screenshot Stats)"),
                summary: L("按日展示复制、粘贴与截图频率、连续使用天数和累计统计", "View daily copy, paste, and screenshot activity over 53 weeks"),
                keywords: "stats heatmap usage chart copy paste screenshot streak 统计 热力图 用量 次数 截图"
            ),
            SettingsSearchEntry(
                id: "his.retention",
                section: .storage,
                groupTitle: L("保留与容量", "Retention & Capacity"),
                title: L("历史保留时间与记录条数上限", "Retention Period & Max History Items"),
                summary: L("设置 7 天 / 30 天 / 90 天 / 永久保留及最大记录条数", "Keep items for 7d, 30d, 90d, Forever, or custom limits"),
                keywords: "retention days limit count 保留 天数 条数 容量 上限"
            ),
            SettingsSearchEntry(
                id: "his.clear",
                section: .storage,
                groupTitle: L("清空", "Clear"),
                title: L("清空剪贴板历史记录", "Clear Clipboard History"),
                summary: L("一键清理普通历史记录，默认保留收藏与收藏夹", "Wipe clipboard history while optionally preserving favorites"),
                keywords: "clear wipe delete 清空 删除 清理历史"
            ),
            SettingsSearchEntry(
                id: "his.budgets",
                section: .storage,
                groupTitle: L("容量配额", "Storage Quotas"),
                title: L("图片磁盘总量与单条大小配额", "Image Disk Budget & Per-Item Caps"),
                summary: L("调整单条文本、单张图片像素与图片总磁盘空间预算", "Configure per-item text/image size caps and total disk budget"),
                keywords: "disk budget mb gb memory 磁盘 配额 内存 预算 图片大小",
                targetID: "history_disk_budget"
            ),

            // MARK: - Screenshot
            SettingsSearchEntry(
                id: "cap.snap_mode",
                section: .screenshot,
                groupTitle: L("选区与捕捉", "Selection & Capture"),
                title: L("选区方式（自定义自由框选 / 智能吸附）", "Selection Mode (Freehand / Smart Snap)"),
                summary: L("切换默认进入自定义自由拉框或自动吸附窗口与界面元素", "Choose freehand drag selection or automatic window/element snapping"),
                keywords: "selection mode freehand snap 智能吸附 自由框选 自定义区域 选区方式",
                targetID: "selection_snap_mode"
            ),
            SettingsSearchEntry(
                id: "cap.toolbar",
                section: .screenshot,
                groupTitle: L("工具栏与预设", "Toolbar & Presets"),
                title: L("自定义截图工具栏与隐藏关闭按钮", "Customize Screenshot Toolbar & Cancel Button"),
                summary: L("弹窗调整截图工具栏按钮顺序、显隐与隐藏关闭按钮", "Configure toolbar buttons, order, and optional Cancel button"),
                keywords: "toolbar cancel close button customize 工具栏 按钮 顺序 关闭按钮 自定义",
                targetID: "screenshot_toolbar_custom"
            ),
            SettingsSearchEntry(
                id: "cap.style",
                section: .screenshot,
                groupTitle: L("输出样式", "Output Style"),
                title: L("截图圆角、外边距、阴影与画布背景", "Corner Radius, Padding, Shadow & Canvas Background"),
                summary: L("设置复制与导出截图的默认圆角、留白边距、立体阴影和渐变背景", "Configure corner rounding, padding, drop shadow, and gradient backdrop"),
                keywords: "corner radius padding shadow canvas background thumbnail 圆角 间距 边距 阴影 画布 背景 渐变"
            ),
            SettingsSearchEntry(
                id: "cap.save",
                section: .screenshot,
                groupTitle: L("保存与导出", "Saving & Export"),
                title: L("图片保存位置与导出格式（PNG / JPEG / HEIC）", "Image Save Folder & Format (PNG / JPEG / HEIC)"),
                summary: L("配置截图、贴图与下载图片的默认目录和文件格式", "Default folder and file format for screenshots, pins, and downloads"),
                keywords: "png jpg jpeg heic format folder save path 图片格式 保存 目录 路径 下载",
                targetID: "image_export_format"
            ),
            SettingsSearchEntry(
                id: "cap.pins",
                section: .screenshot,
                groupTitle: L("贴图与记忆", "Pins & Memory"),
                title: L("记住最近截图与启动时恢复贴图", "Remember Recent Captures & Restore Pins on Launch"),
                summary: L("保留最近 5 次选区标注，重启应用后自动恢复桌面贴图", "Keep last 5 captures and restore floating pins after restart"),
                keywords: "restore pin launch recent 恢复贴图 重启 记住截图"
            ),
            SettingsSearchEntry(
                id: "cap.annotations",
                section: .screenshot,
                groupTitle: L("标注习惯与色彩", "Annotations & Color"),
                title: L("默认标注工具、荧光笔、橡皮擦与 HDR 校准", "Default Annotation Tool, Highlighter, Eraser & HDR"),
                summary: L("设置记住上次工具、编号重排、荧光笔/橡皮擦模式及 HDR 色彩校准", "Configure default tools, numbering, highlighter/eraser modes, and HDR"),
                keywords: "hdr edr highlighter eraser 荧光笔 橡皮擦 编号 过曝 标注"
            ),

            // MARK: - AI & Translation
            SettingsSearchEntry(
                id: "ai.translation_engine",
                section: .aiRecognition,
                groupTitle: L("AI 翻译", "AI Translation"),
                title: L("AI 翻译引擎（哔哩哔哩 Index-Translate / 自定义 AI / Apple 离线）", "AI Translation Engine (Bilibili Index-Translate / Custom AI / Apple)"),
                summary: L("切换翻译引擎、AI 图文直译、目标语言与自定义 OpenAI 接口", "Configure Bilibili Index-Translate, multimodal screenshot translation, and Custom OpenAI"),
                keywords: "ai translate bilibili index-translate openai api model multimodal 哔哩哔哩 b站 大模型 图文直译 翻译",
                targetID: "ai_translation_engine"
            ),
            SettingsSearchEntry(
                id: "ai.ocr_index",
                section: .aiRecognition,
                groupTitle: L("AI 与文字识别（OCR）", "AI & Text Recognition (OCR)"),
                title: L("AI 识别精度与剪贴板图片离线索引", "AI OCR Accuracy & Clipboard Image Index"),
                summary: L("中文优先高精度 OCR 识别与后台历史图片文字搜索索引", "Chinese-priority accurate Vision OCR and background clipboard image text search"),
                keywords: "ocr image search index vision 中文 识别 精度 离线 索引"
            ),

            // MARK: - Recording
            SettingsSearchEntry(
                id: "rec.params",
                section: .recording,
                groupTitle: L("录制参数", "Recording Parameters"),
                title: L("录屏格式（MP4 / GIF）、不限时长与画质", "Recording Format (MP4 / GIF), Unlimited Duration & Quality"),
                summary: L("切换 MP4 或 GIF，支持 MP4 不限时长手动结束与文件体积估算", "Record MP4 or GIF with unlimited MP4 duration and quality presets"),
                keywords: "mp4 gif duration unlimited quality 录屏 时长 不限 画质"
            ),
            SettingsSearchEntry(
                id: "rec.audio",
                section: .recording,
                groupTitle: L("声音", "Audio"),
                title: L("录制系统声音与麦克风混音", "Record System Audio & Microphone"),
                summary: L("同步捕获电脑内部声音与麦克风语音讲解", "Capture computer audio and microphone narration together"),
                keywords: "system audio microphone mic 系统声音 内录 麦克风 录音"
            ),
            SettingsSearchEntry(
                id: "rec.zoom",
                section: .recording,
                groupTitle: L("自动运镜", "Auto Zoom"),
                title: L("MP4 自动运镜、推近幅度与灵敏度", "Auto Zoom, Zoom Depth & Sensitivity"),
                summary: L("根据鼠标点击位置自动平滑推近与拉远镜头", "Automatically zoom and pan smoothly toward mouse clicks"),
                keywords: "auto zoom camera 自动运镜 推近 镜头 灵敏度"
            ),
            SettingsSearchEntry(
                id: "rec.overlays",
                section: .recording,
                groupTitle: L("编码细节与画面叠加", "Encoding & Overlays"),
                title: L("录屏编码（H.265 / H.264）、帧率（FPS）、倒计时与按键显示", "Video Codec (HEVC / H.264), Frame Rate, Countdown & Keystroke HUD"),
                summary: L("切换 H.265 / H.264、配置 30/60 fps 以及光标、点击特效与安全按键提示", "Choose HEVC or H.264, FPS, countdown, cursor visibility, click ripples, and key HUD"),
                keywords: "hevc h265 h264 codec fps 60fps cursor click keystroke hud 编码 帧率 倒计时 光标 点击波纹 按键显示"
            ),
            SettingsSearchEntry(
                id: "rec.save",
                section: .recording,
                groupTitle: L("保存位置", "Save Location"),
                title: L("录屏默认保存目录与每次询问位置", "Recording Save Folder & Always Ask"),
                summary: L("设置录屏文件输出文件夹，或每次停止录屏后弹出保存位置选择", "Choose default folder for recordings or ask on every export"),
                keywords: "recording movies save folder ask path 录屏 保存 目录 路径 询问",
                targetID: "record_save_dir"
            ),

            // MARK: - Todos & Collage
            SettingsSearchEntry(
                id: "todo.mode_position",
                section: .todoAndCollage,
                groupTitle: L("待办面板", "Todos"),
                title: L("待办打开方式与窗口位置", "Open Todos In & Panel Position"),
                summary: L("设置待办是在独立窗口还是历史标签页打开，以及左/右侧停靠位置", "Open Todos standalone or inside History, and dock Left or Right"),
                keywords: "todo window tab left right position 待办 独立窗口 历史标签 左侧 右侧 打开方式",
                targetID: "open_todo_in_history"
            ),
            SettingsSearchEntry(
                id: "collage.export",
                section: .clipboard,
                groupTitle: L("面板布局与交互", "Panel Layout & Interaction"),
                title: L("收藏夹 Markdown 导出目录", "Markdown Collection Export Folder"),
                summary: L("配置收藏夹 Markdown 导出的默认保存位置", "Configure default folder for Markdown collection exports"),
                keywords: "markdown collection export folder path 收藏夹 导出 目录",
                targetID: "markdown_export_dir"
            ),

            // MARK: - System
            SettingsSearchEntry(
                id: "sys.permissions",
                section: .system,
                groupTitle: L("系统授权", "System Permissions"),
                title: L("辅助功能与屏幕录制权限检查", "Accessibility & Screen Recording Permissions"),
                summary: L("查看系统授权状态，一键打开系统设置完成授权", "Verify macOS permissions for auto-paste, screenshots, and recording"),
                keywords: "permission accessibility screen recording 权限 辅助功能 屏幕录制 自动粘贴"
            ),
            SettingsSearchEntry(
                id: "sys.diagnostics",
                section: .system,
                groupTitle: L("诊断", "Diagnostics"),
                title: L("发送问题反馈与导出诊断日志", "Send Feedback & Export Diagnostic Logs"),
                summary: L("导出不含隐私剪贴板内容的运行状态日志并联系开发者", "Export privacy-safe runtime logs or send feedback email"),
                keywords: "log debug feedback email 日志 诊断 反馈 报错"
            )
        ]
    }

    static func search(_ rawQuery: String) -> [SettingsSearchEntry] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        let tokens = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return [] }
        return entries.filter { $0.matches(tokens: tokens) }
    }
}

struct SettingsSearchResultsView: View {
    let query: String
    let results: [SettingsSearchEntry]
    let onSelect: (SettingsSearchEntry) -> Void
    let onClear: () -> Void

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeController.revision
        VStack(alignment: .leading, spacing: 14) {
            if results.isEmpty {
                VStack(spacing: 10) {
                    AppIcon(
                        systemName: "magnifyingglass",
                        size: .lg,
                        style: .badge(PanelDesign.accent)
                    )
                    Text(L("未找到与「\(query)」匹配的设置项", "No settings matching \"\(query)\""))
                        .font(PanelDesign.sectionTitleFont)
                        .foregroundStyle(PanelDesign.textPrimary)
                    Text(L("试试搜索“毛玻璃”“快捷键”“HEIC”“穿透”“自动运镜”或“OCR”", "Try searching for \"glass\", \"shortcut\", \"HEIC\", \"OCR\", or \"zoom\""))
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textMuted)
                        .multilineTextAlignment(.center)
                    Button(L("清除搜索", "Clear Search"), action: onClear)
                        .settingsActionButton()
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .padding(.horizontal, 20)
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
                        color: PanelDesign.borderSubtle,
                        calibrationColor: PanelDesign.accent
                    )
                )
            } else {
                SettingsGroup {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            SettingsDivider()
                        }
                        SettingsSearchResultRow(item: item) {
                            onSelect(item)
                        }
                    }
                }
            }
        }
    }
}

private struct SettingsSearchResultRow: View {
    let item: SettingsSearchEntry
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                item.section.iconBadgeColor.opacity(0.90),
                                item.section.iconBadgeColor
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 24, height: 24)
                    .overlay(
                        Image(systemName: AppSymbols.resolvedSystemName(for: item.section.systemImage))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.5)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(PanelDesign.bodyFont.weight(.medium))
                            .foregroundStyle(PanelDesign.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text("\(item.section.title) › \(item.groupTitle)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(PanelDesign.textMuted)
                            .lineLimit(1)
                    }

                    Text(item.summary)
                        .font(PanelDesign.captionFont)
                        .foregroundStyle(PanelDesign.textMuted)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isHovering ? PanelDesign.accent : PanelDesign.textDim)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(isHovering ? PanelDesign.bgHover.opacity(0.65) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : PanelDesign.quickAnimation) {
                isHovering = hovering
            }
        }
    }
}
