import AppKit
import KeyLeapCore
import QuartzCore
import SwiftUI

@MainActor
final class FloatingPanelController: NSObject {
    private static let drawerShowDuration: TimeInterval = 0.16
    private static let drawerHideDuration: TimeInterval = 0.125

    private static var drawerTimingFunction: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
    }

    enum BackgroundStyle {
        case clear
        case settings
    }

    private let panel: DrawerPanel
    /// 窗口隐藏后暂停子视图的资源任务，不销毁编辑状态。
    private let contentVisibility = PanelVisibilityState()
    /// 抽屉的定位与尺寸。历史面板在不同形态下高度不同，允许在运行期切换。
    private var presentation: PanelPresentation?
    private let backgroundStyle: BackgroundStyle
    /// Drawer panels stay above regular windows; standalone tools (settings / collage)
    /// use normal level so system color pickers and open panels are not covered.
    private let usesElevatedLevel: Bool
    private var showPolicy = PanelShowPolicy()
    private var requestedAutoHideEnabled = false
    private var autoHideEnabled = false
    private(set) var isPinned = false
    private var isAnimatingHide = false
    private var isExplicitAutoHideSuspended = false
    private var isMenuTracking = false
    private var transitionID = UUID()
    /// 收起动画开始的时间，用于在诊断日志里记录实际耗时。
    private var hideStartedAt: TimeInterval?
    /// 本次收起的原因，写入诊断日志。
    private var hideReason = "-"
    #if KEYLEAP_DEBUG_TOOLS
    /// 显示后的主线程卡顿测量，写入诊断日志。
    private var showProbe: PanelShowProbe?
    #endif
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    /// 透明面板的滚轮接管。返回 true 表示事件已被处理。
    private var scrollWheelForwarder: ((NSEvent) -> Bool)?
    private var localScrollWheelMonitor: Any?
    /// 最近一次同步到本窗口的主题版本号，用于跳过隐藏窗口的冗余重绘并在显示前补齐。
    private var appliedThemeRevision: UInt = .max
    /// 透明面板底层的原生毛玻璃容器（位于 NSHostingView 之下）。
    private weak var vibrancyContainer: PanelVibrancyContainerView?
    private var isVibrancySuppressed = false
    /// 面板可见状态变化回调（包含代码隐藏与用户点击关闭按钮 / ⌘W），供宿主安排闲置销毁。
    var onVisibilityChanged: ((Bool) -> Void)?
    private nonisolated(unsafe) var menuBeginObserver: NSObjectProtocol?
    private nonisolated(unsafe) var menuEndObserver: NSObjectProtocol?

    var isVisible: Bool {
        panel.isVisible && !isAnimatingHide
    }

    var currentFrame: NSRect {
        panel.frame
    }

    func restoreFrame(_ frame: NSRect) {
        guard frame.width > 0, frame.height > 0 else { return }
        panel.setFrame(frame, display: false)
    }

    #if KEYLEAP_DEBUG_TOOLS
    var windowNumber: Int {
        panel.windowNumber
    }

    var windowFrame: NSRect {
        panel.frame
    }

    var windowLevel: Int {
        panel.level.rawValue
    }

    func setFrameOrigin(_ origin: NSPoint) {
        panel.setFrameOrigin(origin)
    }

    func setWindowSize(_ size: NSSize) {
        var frame = panel.frame
        frame.size = size
        panel.setFrame(frame, display: true)
    }
    #endif

    func setTitle(_ title: String) {
        panel.title = title
    }

    init(
        title: String,
        size: NSSize,
        presentation: PanelPresentation? = nil,
        backgroundStyle: BackgroundStyle = .clear,
        usesSeamlessTitlebar: Bool = false
    ) {
        self.presentation = presentation
        self.backgroundStyle = backgroundStyle
        // Elevated only for side/bottom drawers; titled standalone windows stay normal.
        self.usesElevatedLevel = presentation != nil
        var styleMask: NSWindow.StyleMask = presentation == nil
            ? [.titled, .closable, .resizable]
            : [.borderless]
        if usesSeamlessTitlebar && presentation == nil {
            styleMask.insert(.fullSizeContentView)
        }
        panel = DrawerPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: styleMask,
            backing: .buffered,
            defer: true
        )
        super.init()
        panel.title = title
        if usesSeamlessTitlebar && presentation == nil {
            panel.titlebarAppearsTransparent = true
            panel.titleVisibility = .hidden
        }
        applyTheme(force: true)
        panel.isReleasedWhenClosed = false
        panel.level = usesElevatedLevel ? .floating : .normal
        panel.collectionBehavior = usesElevatedLevel
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.moveToActiveSpace]
        panel.hidesOnDeactivate = false
        panel.delegate = self
        menuBeginObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible else { return }
                self.isMenuTracking = true
            }
        }
        menuEndObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated {
                self?.isMenuTracking = false
            }
        }
        if presentation == nil {
            panel.center()
        }
    }

    deinit {
        if let menuBeginObserver {
            NotificationCenter.default.removeObserver(menuBeginObserver)
        }
        if let menuEndObserver {
            NotificationCenter.default.removeObserver(menuEndObserver)
        }
    }

    /// 彻底销毁低频副窗口（设置、拼图、未钉住待办）：断开所有监听与 SwiftUI 宿主视图，立即释放 ViewGraph 与 CoreAnimation 缓冲。
    func tearDown() {
        onVisibilityChanged = nil
        #if KEYLEAP_DEBUG_TOOLS
        showProbe?.cancel()
        showProbe = nil
        #endif
        transitionID = UUID()
        isAnimatingHide = false
        removeOutsideClickMonitors()
        removeScrollWheelMonitor()
        scrollWheelForwarder = nil
        if let menuBeginObserver {
            NotificationCenter.default.removeObserver(menuBeginObserver)
            self.menuBeginObserver = nil
        }
        if let menuEndObserver {
            NotificationCenter.default.removeObserver(menuEndObserver)
            self.menuEndObserver = nil
        }
        contentVisibility.isVisible = false
        vibrancyContainer = nil
        panel.delegate = nil
        panel.contentView = nil
        panel.close()
    }

    private func setContentVisible(_ visible: Bool) {
        guard contentVisibility.isVisible != visible else { return }
        contentVisibility.isVisible = visible
        onVisibilityChanged?(visible)
    }

    /// - Parameter scrollsHorizontallyWithWheel: 内容是横向卡片列表时传 true，
    ///   鼠标滚轮在列表上直接横向滚动，不必按住 ⇧。
    func setContent<Content: View>(_ content: Content, scrollsHorizontallyWithWheel: Bool = false) {
        scrollWheelForwarder = nil
        removeScrollWheelMonitor()
        panel.ignoresMouseEvents = false
        let hosting = NSHostingView(rootView: PanelVisibilityHost(visibility: contentVisibility, content: content))
        hosting.appearance = PanelTheme.nsAppearance
        if backgroundStyle == .clear {
            let container = PanelVibrancyContainerView(hostingView: hosting)
            container.applyTheme(isSuppressed: isVibrancySuppressed)
            vibrancyContainer = container
            panel.contentView = container
        } else {
            let container = PanelVibrancyContainerView(
                hostingView: hosting,
                cornerRadiusOverride: 0,
                nativeGlassOnly: true
            )
            container.applyTheme(isSuppressed: false)
            vibrancyContainer = container
            panel.contentView = container
        }
        guard scrollsHorizontallyWithWheel else { return }
        scrollWheelForwarder = { [weak hosting] event in
            // 有横向增量说明是触控板横扫或带横向滚轮的鼠标，交给 SwiftUI。
            guard let hosting,
                  event.window === hosting.window,
                  abs(event.scrollingDeltaX) < 0.01,
                  let scrollView = HorizontalWheelScrolling.scrollView(in: hosting) else { return false }
            // 只接管卡片列表上方的滚轮，检查器等区域保留自己的纵向滚动。
            let point = scrollView.convert(event.locationInWindow, from: nil)
            guard scrollView.bounds.contains(point) else { return false }
            return HorizontalWheelScrolling.scroll(scrollView, with: event)
        }
        installScrollWheelMonitor()
    }

    /// 切换抽屉的定位与尺寸。窗口正可见时立即调整位置与高度。
    func setPresentation(_ presentation: PanelPresentation?) {
        guard presentation != self.presentation else { return }
        self.presentation = presentation
        guard let presentation, panel.isVisible, let screenFrame = targetScreenVisibleFrame(preferredScreen: nil) else {
            return
        }
        panel.setFrame(drawerFrame(for: presentation, screenFrame: screenFrame), display: true)
    }

    func setVibrancySuppressed(_ suppressed: Bool) {
        guard isVibrancySuppressed != suppressed else { return }
        isVibrancySuppressed = suppressed
        vibrancyContainer?.applyTheme(isSuppressed: suppressed)
    }

    func setShowDuringScreenSharing(_ show: Bool) {
        panel.sharingType = show ? .readOnly : .none
    }

    func applyTheme(force: Bool = false) {
        let currentRevision = PanelThemeController.shared.revision
        if !force && !panel.isVisible {
            return
        }
        appliedThemeRevision = currentRevision
        let nsAppearance = PanelTheme.nsAppearance
        panel.appearance = nsAppearance
        panel.contentView?.appearance = nsAppearance
        vibrancyContainer?.applyTheme(isSuppressed: isVibrancySuppressed)
        switch backgroundStyle {
        case .clear:
            panel.backgroundColor = .clear
            panel.isOpaque = false
        case .settings:
            let usesNativeGlassWindow = PanelTheme.usesNativeLiquidGlass
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            if usesNativeGlassWindow {
                panel.backgroundColor = .clear
                panel.isOpaque = false
            } else {
                panel.backgroundColor = PanelDesign.nsBgBase
                panel.isOpaque = true
            }
        }
        // Force AppKit/SwiftUI to composite again after palette swap.
        panel.contentView?.needsLayout = true
        panel.contentView?.needsDisplay = true
        panel.invalidateShadow()
    }

    private func applyThemeIfNeeded() {
        if appliedThemeRevision != PanelThemeController.shared.revision {
            applyTheme(force: true)
        } else {
            vibrancyContainer?.applyTheme(isSuppressed: isVibrancySuppressed)
        }
    }

    func setAutoHide(_ enabled: Bool) {
        requestedAutoHideEnabled = enabled
        applyPinState()
    }

    func setPinned(_ pinned: Bool) {
        isPinned = pinned
        applyPinState()
    }

    func setAutoHideSuspended(_ suspended: Bool) {
        isExplicitAutoHideSuspended = suspended
    }

    private var isAutoHideSuspended: Bool {
        isExplicitAutoHideSuspended || isMenuTracking
    }

    private func applyPinState() {
        autoHideEnabled = PanelPinPolicy.effectiveAutoHide(
            requestedAutoHide: requestedAutoHideEnabled,
            isPinned: isPinned
        )
        if usesElevatedLevel {
            // Pinning only disables automatic hiding; it must not cover menus, settings, or sheets.
            panel.level = .floating
        } else {
            panel.level = .normal
        }
        panel.hidesOnDeactivate = false
        if autoHideEnabled {
            installOutsideClickMonitorsIfNeeded()
        } else {
            removeOutsideClickMonitors()
        }
    }

    /// - Parameter reason: 收起原因，只用于诊断日志。
    func hide(animated: Bool = true, reason: String = "-") {
        if panel.isVisible, !isAnimatingHide {
            hideReason = reason
        }
        guard panel.isVisible else {
            setContentVisible(false)
            return
        }
        removeOutsideClickMonitors()
        removeScrollWheelMonitor()
        if let presentation, animated {
            hideDrawer(presentation: presentation)
        } else {
            transitionID = UUID()
            panel.orderOut(nil)
            isAnimatingHide = false
            setContentVisible(false)
        }
    }

    func show(on preferredScreen: NSScreen? = nil, animated: Bool = true) {
        applyThemeIfNeeded()
        let wasVisible = isVisible
        setContentVisible(true)
        guard showPolicy.shouldShow(isVisible: wasVisible) else {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        beginShowing()
        #if KEYLEAP_DEBUG_TOOLS
        startShowProbe()
        #endif
        if scrollWheelForwarder != nil {
            installScrollWheelMonitor()
        }
        NSApp.activate(ignoringOtherApps: true)
        if let presentation {
            showDrawer(
                presentation: presentation,
                preferredScreen: preferredScreen,
                animated: animated && !wasVisible
            )
        } else {
            #if KEYLEAP_DEBUG_TOOLS
            // 控制通道指定屏幕时居中到该屏幕；正式版只有待办面板会传屏幕，它始终走上面的抽屉分支。
            if let preferredScreen {
                let visible = preferredScreen.visibleFrame
                let size = panel.frame.size
                let origin = NSPoint(
                    x: (visible.midX - size.width / 2).rounded(),
                    y: (visible.midY - size.height / 2).rounded()
                )
                panel.setFrameOrigin(origin)
            } else {
                panel.centerIfOffscreen()
            }
            #else
            panel.centerIfOffscreen()
            #endif
            panel.makeKeyAndOrderFront(nil)
        }
        installOutsideClickMonitorsIfNeeded()
    }

    private func showDrawer(
        presentation: PanelPresentation,
        preferredScreen: NSScreen?,
        animated: Bool
    ) {
        guard let screenFrame = targetScreenVisibleFrame(preferredScreen: preferredScreen) else {
            panel.makeKeyAndOrderFront(nil)
            return
        }

        let targetFrame = drawerFrame(for: presentation, screenFrame: screenFrame)
        guard animated else {
            panel.setFrame(targetFrame, display: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduceMotion,
              canSlideDrawer(presentation: presentation, targetFrame: targetFrame) else {
            panel.alphaValue = 0
            panel.setFrame(targetFrame, display: true)
            panel.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.drawerShowDuration
                context.timingFunction = Self.drawerTimingFunction
                panel.animator().alphaValue = 1
            }
            return
        }

        let hiddenFrame = hiddenDrawerFrame(for: presentation, targetFrame: targetFrame)
        panel.setFrame(hiddenFrame, display: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.drawerShowDuration
            context.timingFunction = Self.drawerTimingFunction
            panel.animator().setFrame(targetFrame, display: false)
        }
    }

    private func targetScreenVisibleFrame(preferredScreen: NSScreen?) -> NSRect? {
        if let preferredScreen,
           NSScreen.screens.contains(where: { $0 === preferredScreen }) {
            return preferredScreen.visibleFrame
        }
        let screens = NSScreen.screens
        let frames = screens.map { PanelScreenFrame(rect: $0.frame) }
        let selectedFrame = DrawerScreenSelection.visibleFrame(
            mouseLocation: PanelPoint(point: NSEvent.mouseLocation),
            screenFrames: frames,
            currentPanelFrame: panel.isVisible ? PanelScreenFrame(rect: panel.frame) : nil,
            fallbackFrame: NSScreen.main.map { PanelScreenFrame(rect: $0.frame) }
        )
        guard let selectedFrame,
              let screen = screens.first(where: { PanelScreenFrame(rect: $0.frame) == selectedFrame }) else {
            return NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame
        }
        return screen.visibleFrame
    }

    private func hideDrawer(presentation: PanelPresentation) {
        let id = beginHiding()
        hideStartedAt = ProcessInfo.processInfo.systemUptime
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduceMotion,
              canSlideDrawer(presentation: presentation, targetFrame: panel.frame) else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.drawerHideDuration
                context.timingFunction = Self.drawerTimingFunction
                panel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    self?.finishHide(id: id)
                }
            }
            return
        }

        let hiddenFrame = hiddenDrawerFrame(for: presentation, targetFrame: panel.frame)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.drawerHideDuration
            context.timingFunction = Self.drawerTimingFunction
            panel.animator().setFrame(hiddenFrame, display: false)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.finishHide(id: id)
            }
        }
    }

    private func canSlideDrawer(presentation: PanelPresentation, targetFrame: NSRect) -> Bool {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            return false
        }
        return DrawerAnimationPolicy.canUseOffscreenSlide(
            edge: presentation.edge,
            targetFrame: PanelScreenFrame(rect: targetFrame),
            screenFrames: NSScreen.screens.map { PanelScreenFrame(rect: $0.visibleFrame) }
        )
    }

    /// 面板隐藏后进入低内存挂起态时，强制跑一次离屏布局以立刻卸载并释放已移除的子视图与图层。
    func flushHiddenLayoutIfNeeded() {
        guard !panel.isVisible else { return }
        panel.contentView?.needsLayout = true
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// 预热：在面板隐藏时按真实尺寸把内容布局一遍。
    ///
    /// SwiftUI 第一次建视图图很慢，放在启动后的空闲时间做，用户第一次打开面板时就不用等。
    /// 面板已经显示时不做。
    func prewarm() {
        guard !panel.isVisible, let presentation,
              let screenFrame = targetScreenVisibleFrame(preferredScreen: nil) else { return }
        panel.setFrame(drawerFrame(for: presentation, screenFrame: screenFrame), display: false)
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    #if KEYLEAP_DEBUG_TOOLS
    /// 测量显示后主线程多久空下来、之后 1 秒内最长卡住多久。
    /// 面板内容在显示时重建、入场动画同时播放，卡顿都会落在这段时间里。
    private func startShowProbe() {
        showProbe?.cancel()
        let title = panel.title
        let size = "\(Int(panel.frame.width))x\(Int(panel.frame.height))"
        showProbe = PanelShowProbe { result in
            DiagnosticLogger.info(
                .panel,
                "show title=\(title) style=drawer size=\(size) firstIdle=\(result.firstIdle)ms "
                    + "maxStall=\(result.maxStall)ms stalls>33ms=\(result.longStalls)"
            )
        }
    }
    #endif

    private func beginShowing() {
        transitionID = UUID()
        isAnimatingHide = false
        panel.alphaValue = 1
    }

    private func beginHiding() -> UUID {
        let id = UUID()
        transitionID = id
        isAnimatingHide = true
        return id
    }

    private func finishHide(id: UUID) {
        guard transitionID == id else {
            return
        }
        panel.orderOut(nil)
        setContentVisible(false)
        panel.alphaValue = 1
        isAnimatingHide = false
        if let hideStartedAt {
            // 动画本身只有 0.125 秒；明显更长说明主线程或窗口合成被拖慢。
            let elapsed = Int(((ProcessInfo.processInfo.systemUptime - hideStartedAt) * 1000).rounded())
            DiagnosticLogger.info(
                .panel,
                "hide title=\(panel.title) reason=\(hideReason) style=drawer "
                    + "size=\(Int(panel.frame.width))x\(Int(panel.frame.height)) duration=\(elapsed)ms"
            )
        }
        hideStartedAt = nil
    }

    private func drawerFrame(for presentation: PanelPresentation, screenFrame: NSRect) -> NSRect {
        let frame = presentation.frame(in: PanelScreenFrame(rect: screenFrame))
        return NSRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
    }

    private func hiddenDrawerFrame(for presentation: PanelPresentation, targetFrame: NSRect) -> NSRect {
        let frame = DrawerAnimationPolicy.hiddenFrame(
            edge: presentation.edge,
            targetFrame: PanelScreenFrame(rect: targetFrame)
        )
        return NSRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
    }

    private func installOutsideClickMonitorsIfNeeded() {
        guard panel.isVisible, autoHideEnabled, !isPinned, presentation != nil else {
            return
        }
        if localMouseMonitor == nil {
            localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                let clickPoint = NSEvent.mouseLocation
                Task { @MainActor in
                    self?.hideIfClickIsOutside(at: clickPoint)
                }
                return event
            }
        }
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                let clickPoint = NSEvent.mouseLocation
                Task { @MainActor in
                    self?.hideIfClickIsOutside(at: clickPoint)
                }
            }
        }
    }

    private func hideIfClickIsOutside(at clickPoint: NSPoint) {
        guard panel.isVisible,
              PanelPinPolicy.allowsAutomaticHide(
                  autoHideEnabled: autoHideEnabled,
                  isPinned: isPinned,
                  isAnimatingHide: isAnimatingHide,
                  isSuspended: isAutoHideSuspended
              ) else {
            return
        }
        guard !panel.frame.contains(clickPoint) else {
            return
        }
        hide(animated: true, reason: "outsideClick")
    }

    private func removeOutsideClickMonitors() {
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
    }

    /// 安装本地滚轮监视器。
    ///
    /// 工具条、横幅这类控件没有滚动能力，滚轮停在它们上面时什么也不会发生。
    /// 这里在事件进入窗口之前先问一次转发器：能处理就处理掉，
    /// 不能处理就把事件原样放行。
    private func installScrollWheelMonitor() {
        guard localScrollWheelMonitor == nil else { return }
        localScrollWheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let forwarder = self.scrollWheelForwarder, forwarder(event) else {
                return event
            }
            return nil
        }
    }

    /// 移除本地滚轮监视器。
    private func removeScrollWheelMonitor() {
        if let localScrollWheelMonitor {
            NSEvent.removeMonitor(localScrollWheelMonitor)
            self.localScrollWheelMonitor = nil
        }
    }

}

extension FloatingPanelController: NSWindowDelegate {
    nonisolated func windowWillClose(_ notification: Notification) {
        Task { @MainActor [weak self] in
            // 原生关闭回调可能晚于重新打开，只接受当前确实隐藏的窗口。
            guard let self, !self.panel.isVisible else { return }
            self.transitionID = UUID()
            self.isAnimatingHide = false
            self.setContentVisible(false)
            self.removeOutsideClickMonitors()
            self.removeScrollWheelMonitor()
        }
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        Task { @MainActor [weak self] in
            guard let self,
                  NSApp.modalWindow == nil,
                  PanelPinPolicy.shouldHideOnResignKey(
                      autoHideEnabled: self.autoHideEnabled,
                      isPinned: self.isPinned,
                      isAnimatingHide: self.isAnimatingHide,
                      isSuspended: self.isAutoHideSuspended,
                      mouseLocation: PanelPoint(point: NSEvent.mouseLocation),
                      panelFrame: PanelScreenFrame(rect: self.panel.frame)
                  ) else {
                return
            }
            self.hide(animated: true, reason: "resignKey")
        }
    }
}

private extension NSPanel {
    func centerIfOffscreen() {
        guard let screenFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame else {
            center()
            return
        }
        if !screenFrame.intersects(frame) {
            center()
        }
    }
}

final class DrawerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override init(
        contentRect: NSRect,
        styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(contentRect: contentRect, styleMask: style, backing: backingStoreType, defer: flag)
        becomesKeyOnlyIfNeeded = false
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) {
            return true
        }
        if performStandardCloseKeyEquivalent(event) {
            return true
        }
        return performStandardEditKeyEquivalent(event)
    }
}

extension NSWindow {
    /// 带关闭按钮的独立窗口（设置、拼图）响应 ⌘W，与点击关闭按钮一致。
    func performStandardCloseKeyEquivalent(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        guard modifiers == .command, event.keyCode == 13, styleMask.contains(.closable) else {
            return false
        }
        performClose(nil)
        return true
    }

    /// Accessory apps have no Edit menu, so ⌘X/C/V/A never reach a SwiftUI field editor.
    func performStandardEditKeyEquivalent(_ event: NSEvent) -> Bool {
        guard let selector = Self.standardEditSelector(for: event) else {
            return false
        }
        if NSApp.sendAction(selector, to: nil, from: self) {
            return true
        }
        guard let target = standardEditTarget(), target.responds(to: selector) else {
            return false
        }
        _ = target.perform(selector, with: nil)
        return true
    }

    static func standardEditSelector(for event: NSEvent) -> Selector? {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        guard modifiers == .command else {
            return nil
        }
        switch event.keyCode {
        case 7: return #selector(NSText.cut(_:))
        case 8: return #selector(NSText.copy(_:))
        case 9: return #selector(NSText.paste(_:))
        case 0: return #selector(NSText.selectAll(_:))
        default: return nil
        }
    }

    func standardEditTarget() -> AnyObject? {
        var responder: NSResponder? = firstResponder
        while let current = responder {
            if current is NSText || current is NSTextField {
                return current
            }
            if let control = current as? NSControl, let editor = control.currentEditor() {
                return editor
            }
            responder = current.nextResponder
        }
        return firstFieldEditor(in: contentView)
    }

    func firstFieldEditor(in view: NSView?) -> NSTextView? {
        guard let view else {
            return nil
        }
        if let textView = view as? NSTextView, textView.isEditable, textView.isFieldEditor {
            return textView
        }
        for subview in view.subviews {
            if let found = firstFieldEditor(in: subview) {
                return found
            }
        }
        return nil
    }
}

private extension PanelPoint {
    init(point: NSPoint) {
        self.init(x: point.x, y: point.y)
    }
}

private extension PanelScreenFrame {
    init(rect: NSRect) {
        self.init(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }
}

#if KEYLEAP_DEBUG_TOOLS
/// 面板显示后的主线程卡顿测量。
///
/// 每 4ms 排一次定时器：第一次触发的时间就是主线程处理完显示工作、空下来的时间；
/// 之后相邻两次触发的最大间隔就是最长的一次卡顿（超过 33ms 即掉了两帧以上）。
@MainActor
final class PanelShowProbe {
    struct Result {
        var firstIdle: Int
        var maxStall: Int
        var longStalls: Int
    }

    private var timer: Timer?
    private let start = ProcessInfo.processInfo.systemUptime
    private var last: TimeInterval?
    private var firstIdle: TimeInterval?
    private var maxGap: TimeInterval = 0
    private var longStalls = 0
    private let report: (Result) -> Void

    init(window: TimeInterval = 1.0, report: @escaping (Result) -> Void) {
        self.report = report
        let timer = Timer(timeInterval: 0.004, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(window: window) }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
    }

    private func tick(window: TimeInterval) {
        let now = ProcessInfo.processInfo.systemUptime
        if firstIdle == nil {
            firstIdle = now - start
        } else if let last {
            let gap = now - last
            maxGap = max(maxGap, gap)
            if gap > 0.033 { longStalls += 1 }
        }
        last = now
        guard now - start >= window else { return }
        cancel()
        report(Result(
            firstIdle: Int(((firstIdle ?? 0) * 1000).rounded()),
            maxStall: Int((maxGap * 1000).rounded()),
            longStalls: longStalls
        ))
    }
}
#endif

@MainActor
private enum HorizontalWheelScrolling {
    /// 用滚轮推动横向滚动视图；普通鼠标只有纵向增量，换算成横向。
    static func scroll(_ scrollView: NSScrollView, with event: NSEvent) -> Bool {
        let clipView = scrollView.contentView
        guard let documentView = clipView.documentView else { return false }
        var delta = event.scrollingDeltaX
        if abs(delta) < 0.01 {
            delta = event.scrollingDeltaY
        }
        guard abs(delta) > 0.01 else { return false }
        if !event.hasPreciseScrollingDeltas {
            delta *= 10
        }

        let maxOffset = max(0, documentView.frame.width - clipView.bounds.width)
        var origin = clipView.bounds.origin
        let target = min(max(origin.x - delta, 0), maxOffset)
        guard abs(target - origin.x) > 0.001 else { return true }
        origin.x = target
        clipView.scroll(to: origin)
        scrollView.reflectScrolledClipView(clipView)
        return true
    }

    /// 只选内容确实比视口宽、真正能横向滚动的那个 NSScrollView。
    static func scrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView {
            let clipView = scrollView.contentView
            if let documentView = clipView.documentView,
               documentView.frame.width > clipView.bounds.width + 1 {
                return scrollView
            }
        }
        for subview in view.subviews {
            if let found = scrollView(in: subview) {
                return found
            }
        }
        return nil
    }
}
