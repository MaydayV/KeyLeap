import AppKit
import Combine
import KeyLeapCore
import QuartzCore
import SwiftUI

// MARK: - Concave-Ear Bezel-Fused Geometry Shapes

/// 内凹耳廓贴边轮廓：将灵动岛的反向内凹圆弧统一参数化到右侧、左侧与顶部三条屏边。
struct TodoEdgeNotchShape: Shape {
    var placement: TodoPanelPlacement
    var earRadius: CGFloat
    var outerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(earRadius, outerRadius) }
        set {
            earRadius = newValue.first
            outerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let k: CGFloat = 0.55228475
        let w = rect.width
        let h = rect.height
        guard w > 1, h > 1 else { return Path(rect) }

        var path = Path()
        switch placement {
        case .right:
            let e = min(earRadius, min(w * 0.45, h * 0.28))
            let r = min(outerRadius, min(max(0, w - e), max(0, (h - e * 2) * 0.5)))
            path.move(to: CGPoint(x: w, y: 0))
            // 右上内凹耳廓：(w, 0) → (w - e, e)
            path.addCurve(
                to: CGPoint(x: w - e, y: e),
                control1: CGPoint(x: w, y: e * k),
                control2: CGPoint(x: w - e + e * k, y: e)
            )
            path.addLine(to: CGPoint(x: r, y: e))
            // 左上外凸圆角
            path.addCurve(
                to: CGPoint(x: 0, y: e + r),
                control1: CGPoint(x: r * (1 - k), y: e),
                control2: CGPoint(x: 0, y: e + r * (1 - k))
            )
            path.addLine(to: CGPoint(x: 0, y: h - e - r))
            // 左下外凸圆角
            path.addCurve(
                to: CGPoint(x: r, y: h - e),
                control1: CGPoint(x: 0, y: h - e - r * (1 - k)),
                control2: CGPoint(x: r * (1 - k), y: h - e)
            )
            path.addLine(to: CGPoint(x: w - e, y: h - e))
            // 右下内凹耳廓：(w - e, h - e) → (w, h)
            path.addCurve(
                to: CGPoint(x: w, y: h),
                control1: CGPoint(x: w - e + e * k, y: h - e),
                control2: CGPoint(x: w, y: h - e * k)
            )
            path.closeSubpath()

        case .left:
            let e = min(earRadius, min(w * 0.45, h * 0.28))
            let r = min(outerRadius, min(max(0, w - e), max(0, (h - e * 2) * 0.5)))
            path.move(to: CGPoint(x: 0, y: 0))
            // 左上内凹耳廓：(0, 0) → (e, e)
            path.addCurve(
                to: CGPoint(x: e, y: e),
                control1: CGPoint(x: 0, y: e * k),
                control2: CGPoint(x: e - e * k, y: e)
            )
            path.addLine(to: CGPoint(x: w - r, y: e))
            // 右上外凸圆角
            path.addCurve(
                to: CGPoint(x: w, y: e + r),
                control1: CGPoint(x: w - r * (1 - k), y: e),
                control2: CGPoint(x: w, y: e + r * (1 - k))
            )
            path.addLine(to: CGPoint(x: w, y: h - e - r))
            // 右下外凸圆角
            path.addCurve(
                to: CGPoint(x: w - r, y: h - e),
                control1: CGPoint(x: w, y: h - e - r * (1 - k)),
                control2: CGPoint(x: w - r * (1 - k), y: h - e)
            )
            path.addLine(to: CGPoint(x: e, y: h - e))
            // 左下内凹耳廓：(e, h - e) → (0, h)
            path.addCurve(
                to: CGPoint(x: 0, y: h),
                control1: CGPoint(x: e - e * k, y: h - e),
                control2: CGPoint(x: 0, y: h - e * k)
            )
            path.closeSubpath()

        case .top:
            let e = min(earRadius, min(h * 0.45, w * 0.22))
            let r = min(outerRadius, min(max(0, h - e), max(0, (w - e * 2) * 0.5)))
            path.move(to: CGPoint(x: 0, y: 0))
            // 左上内凹耳廓：(0, 0) → (e, e)
            path.addCurve(
                to: CGPoint(x: e, y: e),
                control1: CGPoint(x: e * k, y: 0),
                control2: CGPoint(x: e, y: e - e * k)
            )
            path.addLine(to: CGPoint(x: e, y: h - r))
            // 左下外凸圆角
            path.addCurve(
                to: CGPoint(x: e + r, y: h),
                control1: CGPoint(x: e, y: h - r * (1 - k)),
                control2: CGPoint(x: e + r * (1 - k), y: h)
            )
            path.addLine(to: CGPoint(x: w - e - r, y: h))
            // 右下外凸圆角
            path.addCurve(
                to: CGPoint(x: w - e, y: h - r),
                control1: CGPoint(x: w - e - r * (1 - k), y: h),
                control2: CGPoint(x: w - e, y: h - r * (1 - k))
            )
            path.addLine(to: CGPoint(x: w - e, y: e))
            // 右上内凹耳廓：(w - e, e) → (w, 0)
            path.addCurve(
                to: CGPoint(x: w, y: 0),
                control1: CGPoint(x: w - e, y: e - e * k),
                control2: CGPoint(x: w - e * k, y: 0)
            )
            path.closeSubpath()
        }
        return path
    }
}

/// 仅描边暴露于屏幕内的弧形边缘（不含贴合显示器物理边框的一侧），实现真正无接缝的贴边观感。
struct TodoEdgeNotchExposedRimShape: Shape {
    var placement: TodoPanelPlacement
    var earRadius: CGFloat
    var outerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(earRadius, outerRadius) }
        set {
            earRadius = newValue.first
            outerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let k: CGFloat = 0.55228475
        let inset: CGFloat = 0.5
        let w = rect.width
        let h = rect.height
        guard w > 2, h > 2 else { return Path() }

        var path = Path()
        switch placement {
        case .right:
            let e = min(earRadius, min(w * 0.45, h * 0.28))
            let r = min(outerRadius, min(max(0, w - e), max(0, (h - e * 2) * 0.5)))
            // 同心偏置半径：外凸圆角减 inset、内凹耳廓加 inset，保持圆心严格重合无重影
            let eIn = e + inset
            let rIn = max(0, r - inset)
            let topY = e + inset
            let botY = h - e - inset
            path.move(to: CGPoint(x: w - inset, y: 0))
            path.addCurve(
                to: CGPoint(x: w - e, y: topY),
                control1: CGPoint(x: w - inset, y: eIn * k),
                control2: CGPoint(x: w - e + (e - inset) * k, y: topY)
            )
            path.addLine(to: CGPoint(x: inset + rIn, y: topY))
            path.addCurve(
                to: CGPoint(x: inset, y: topY + rIn),
                control1: CGPoint(x: inset + rIn * (1 - k), y: topY),
                control2: CGPoint(x: inset, y: topY + rIn * (1 - k))
            )
            path.addLine(to: CGPoint(x: inset, y: botY - rIn))
            path.addCurve(
                to: CGPoint(x: inset + rIn, y: botY),
                control1: CGPoint(x: inset, y: botY - rIn * (1 - k)),
                control2: CGPoint(x: inset + rIn * (1 - k), y: botY)
            )
            path.addLine(to: CGPoint(x: w - e, y: botY))
            path.addCurve(
                to: CGPoint(x: w - inset, y: h),
                control1: CGPoint(x: w - e + (e - inset) * k, y: botY),
                control2: CGPoint(x: w - inset, y: h - eIn * k)
            )

        case .left:
            let e = min(earRadius, min(w * 0.45, h * 0.28))
            let r = min(outerRadius, min(max(0, w - e), max(0, (h - e * 2) * 0.5)))
            let eIn = e + inset
            let rIn = max(0, r - inset)
            let topY = e + inset
            let botY = h - e - inset
            path.move(to: CGPoint(x: inset, y: 0))
            path.addCurve(
                to: CGPoint(x: e, y: topY),
                control1: CGPoint(x: inset, y: eIn * k),
                control2: CGPoint(x: e - (e - inset) * k, y: topY)
            )
            path.addLine(to: CGPoint(x: w - inset - rIn, y: topY))
            path.addCurve(
                to: CGPoint(x: w - inset, y: topY + rIn),
                control1: CGPoint(x: w - inset - rIn * (1 - k), y: topY),
                control2: CGPoint(x: w - inset, y: topY + rIn * (1 - k))
            )
            path.addLine(to: CGPoint(x: w - inset, y: botY - rIn))
            path.addCurve(
                to: CGPoint(x: w - inset - rIn, y: botY),
                control1: CGPoint(x: w - inset, y: botY - rIn * (1 - k)),
                control2: CGPoint(x: w - inset - rIn * (1 - k), y: botY)
            )
            path.addLine(to: CGPoint(x: e, y: botY))
            path.addCurve(
                to: CGPoint(x: inset, y: h),
                control1: CGPoint(x: e - (e - inset) * k, y: botY),
                control2: CGPoint(x: inset, y: h - eIn * k)
            )

        case .top:
            let e = min(earRadius, min(h * 0.45, w * 0.22))
            let r = min(outerRadius, min(max(0, h - e), max(0, (w - e * 2) * 0.5)))
            let eIn = e + inset
            let rIn = max(0, r - inset)
            let leftX = e + inset
            let rightX = w - e - inset
            path.move(to: CGPoint(x: 0, y: inset))
            path.addCurve(
                to: CGPoint(x: leftX, y: e),
                control1: CGPoint(x: eIn * k, y: inset),
                control2: CGPoint(x: leftX, y: e - (e - inset) * k)
            )
            path.addLine(to: CGPoint(x: leftX, y: h - inset - rIn))
            path.addCurve(
                to: CGPoint(x: leftX + rIn, y: h - inset),
                control1: CGPoint(x: leftX, y: h - inset - rIn * (1 - k)),
                control2: CGPoint(x: leftX + rIn * (1 - k), y: h - inset)
            )
            path.addLine(to: CGPoint(x: rightX - rIn, y: h - inset))
            path.addCurve(
                to: CGPoint(x: rightX, y: h - inset - rIn),
                control1: CGPoint(x: rightX - rIn * (1 - k), y: h - inset),
                control2: CGPoint(x: rightX, y: h - inset - rIn * (1 - k))
            )
            path.addLine(to: CGPoint(x: rightX, y: e))
            path.addCurve(
                to: CGPoint(x: w, y: inset),
                control1: CGPoint(x: rightX, y: e - (e - inset) * k),
                control2: CGPoint(x: w - eIn * k, y: inset)
            )
        }
        return path
    }
}

// MARK: - 8-Bit / Apple Micro-Pixel Shimmer Strip (100% GPU CoreAnimation)

enum TodoPixelStripMood: Equatable {
    case idle
    case active
    case attention
    case overdue
    case dragHover
}

/// 高级简约 8-bit 像素点阵微光条：完全由 CoreAnimation `CALayer` 离屏合成，
/// 无 Timer、无 TimelineView、0% 主线程 CPU 唤醒，同时支持 Apple 强调色与深浅色自适应。
struct PixelMatrixShimmerView: NSViewRepresentable {
    var orientation: PixelMatrixOrientation
    var mood: TodoPixelStripMood
    var isAnimating: Bool
    var sparkleToken: UInt64

    enum PixelMatrixOrientation: Equatable {
        case vertical   // 2 × 7（右侧 / 左侧贴片）
        case horizontal // 6 × 2（顶部灵动岛）
    }

    func makeNSView(context: Context) -> PixelMatrixLayerView {
        let view = PixelMatrixLayerView()
        view.configure(
            orientation: orientation,
            mood: mood,
            isAnimating: isAnimating,
            sparkleToken: sparkleToken
        )
        return view
    }

    func updateNSView(_ nsView: PixelMatrixLayerView, context: Context) {
        nsView.configure(
            orientation: orientation,
            mood: mood,
            isAnimating: isAnimating,
            sparkleToken: sparkleToken
        )
    }

    var intrinsicSize: CGSize {
        PixelMatrixLayerView.gridSize(for: orientation)
    }
}

final class PixelMatrixLayerView: NSView {
    private static let pixelSize: CGFloat = 2.5
    private static let pixelGap: CGFloat = 1.5
    private static let pixelCornerRadius: CGFloat = 0.55

    private var orientation: PixelMatrixShimmerView.PixelMatrixOrientation = .vertical
    private var mood: TodoPixelStripMood = .idle
    private var isAnimating = false
    private var lastSparkleToken: UInt64 = 0
    private var pixelLayers: [CALayer] = []

    static func gridSize(for orientation: PixelMatrixShimmerView.PixelMatrixOrientation) -> CGSize {
        let (cols, rows) = dimensions(for: orientation)
        let w = CGFloat(cols) * pixelSize + CGFloat(max(0, cols - 1)) * pixelGap
        let h = CGFloat(rows) * pixelSize + CGFloat(max(0, rows - 1)) * pixelGap
        return CGSize(width: w, height: h)
    }

    private static func dimensions(for orientation: PixelMatrixShimmerView.PixelMatrixOrientation) -> (Int, Int) {
        switch orientation {
        case .vertical: (2, 7)
        case .horizontal: (6, 2)
        }
    }

    override var intrinsicContentSize: NSSize {
        Self.gridSize(for: orientation)
    }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyPixelColors()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let scale = window?.backingScaleFactor {
            for dot in pixelLayers {
                dot.contentsScale = scale
            }
        }
        applyPixelColors()
    }

    override func layout() {
        super.layout()
        layoutPixelLayers()
    }

    func configure(
        orientation: PixelMatrixShimmerView.PixelMatrixOrientation,
        mood: TodoPixelStripMood,
        isAnimating: Bool,
        sparkleToken: UInt64
    ) {
        let orientationChanged = self.orientation != orientation || pixelLayers.isEmpty
        let stateChanged = orientationChanged || self.mood != mood || self.isAnimating != isAnimating
        let shouldSparkle = sparkleToken != lastSparkleToken && sparkleToken > 0

        self.orientation = orientation
        self.mood = mood
        self.isAnimating = isAnimating
        self.lastSparkleToken = sparkleToken

        if orientationChanged {
            rebuildPixelLayers()
            invalidateIntrinsicContentSize()
        }
        if stateChanged {
            applyPixelColors()
            applyAnimations()
        }
        if shouldSparkle {
            triggerSparkleWave()
        }
    }

    private func rebuildPixelLayers() {
        pixelLayers.forEach { $0.removeFromSuperlayer() }
        pixelLayers.removeAll(keepingCapacity: true)
        guard let root = layer else { return }

        let (cols, rows) = Self.dimensions(for: orientation)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        for _ in 0..<(cols * rows) {
            let dot = CALayer()
            dot.cornerRadius = Self.pixelCornerRadius
            dot.contentsScale = scale
            dot.actions = [
                "position": NSNull(),
                "bounds": NSNull(),
                "backgroundColor": NSNull(),
                "opacity": NSNull()
            ]
            root.addSublayer(dot)
            pixelLayers.append(dot)
        }
        layoutPixelLayers()
    }

    private func layoutPixelLayers() {
        let (cols, rows) = Self.dimensions(for: orientation)
        let gridSize = Self.gridSize(for: orientation)
        let originX = ((bounds.width - gridSize.width) * 0.5).rounded(.toNearestOrAwayFromZero)
        let originY = ((bounds.height - gridSize.height) * 0.5).rounded(.toNearestOrAwayFromZero)
        let step = Self.pixelSize + Self.pixelGap

        for row in 0..<rows {
            for col in 0..<cols {
                let idx = row * cols + col
                guard idx < pixelLayers.count else { continue }
                pixelLayers[idx].frame = CGRect(
                    x: originX + CGFloat(col) * step,
                    y: originY + CGFloat(row) * step,
                    width: Self.pixelSize,
                    height: Self.pixelSize
                )
            }
        }
    }

    private func resolvedPixelCGColor() -> CGColor {
        let color: NSColor = switch mood {
        case .idle: .labelColor
        case .active: .controlAccentColor
        case .attention: .systemOrange
        case .overdue: .systemRed
        case .dragHover: .controlAccentColor
        }
        var cgColor = color.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            cgColor = color.cgColor
        }
        return cgColor
    }

    private func applyPixelColors() {
        let color = resolvedPixelCGColor()
        for dot in pixelLayers {
            dot.backgroundColor = color
        }
    }

    private func applyAnimations() {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let (cols, rows) = Self.dimensions(for: orientation)

        for row in 0..<rows {
            for col in 0..<cols {
                let idx = row * cols + col
                guard idx < pixelLayers.count else { continue }
                let dot = pixelLayers[idx]
                dot.removeAnimation(forKey: "pixelShimmer")

                // 主轴推进索引 + 副轴错相，形成细腻的 8-bit 像素波纹扫光
                let primaryIndex = orientation == .vertical ? row : col
                let secondaryIndex = orientation == .vertical ? col : row
                let primaryCount = max(1, orientation == .vertical ? rows : cols)

                let staticOpacity: Float = {
                    switch mood {
                    case .idle:
                        return (primaryIndex + secondaryIndex).isMultiple(of: 2) ? 0.30 : 0.16
                    case .active, .attention, .overdue:
                        return (primaryIndex + secondaryIndex).isMultiple(of: 2) ? 0.85 : 0.45
                    case .dragHover:
                        return 0.96
                    }
                }()
                dot.opacity = staticOpacity

                guard isAnimating, !reduceMotion else { continue }

                let (values, duration): ([NSNumber], CFTimeInterval) = switch mood {
                case .idle:
                    // 静默闲置态：极克制的阶梯像素微呼吸，亮暗毛玻璃上皆保持清晰点阵感
                    ([0.18, 0.22, 0.32, 0.46, 0.32, 0.22, 0.18, 0.18], 3.8)
                case .active:
                    // 有待办态：高级简约的 Apple 强调色 8-bit 阶梯流光
                    ([0.30, 0.44, 0.70, 0.98, 0.68, 0.38, 0.30, 0.30], 2.5)
                case .attention:
                    ([0.32, 0.48, 0.78, 1.00, 0.72, 0.40, 0.32, 0.32], 2.2)
                case .overdue:
                    ([0.34, 0.54, 0.84, 1.00, 0.78, 0.44, 0.34, 0.34], 1.9)
                case .dragHover:
                    ([0.50, 0.84, 1.00, 0.84, 0.50], 0.72)
                }

                let animation = CAKeyframeAnimation(keyPath: "opacity")
                animation.values = values
                animation.duration = duration
                animation.calculationMode = .discrete
                animation.repeatCount = .infinity
                animation.isRemovedOnCompletion = false
                // 使用 timeOffset 做相位错开，不依赖图层挂窗时机且休眠唤醒后不漂移
                let phaseFraction = (Double(primaryIndex) / Double(primaryCount)) * 0.72
                    + Double(secondaryIndex) * 0.14
                animation.timeOffset = duration * phaseFraction
                dot.add(animation, forKey: "pixelShimmer")
            }
        }
    }

    private func triggerSparkleWave() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (cols, rows) = Self.dimensions(for: orientation)
        for row in 0..<rows {
            for col in 0..<cols {
                let idx = row * cols + col
                guard idx < pixelLayers.count else { continue }
                let dot = pixelLayers[idx]
                let stepIndex = orientation == .vertical ? row : col
                let burst = CAKeyframeAnimation(keyPath: "opacity")
                burst.values = [0.35, 1.0, 0.78, 1.0, 0.45]
                burst.duration = 0.42
                burst.calculationMode = .discrete
                burst.beginTime = dot.convertTime(CACurrentMediaTime(), from: nil)
                    + Double(stepIndex) * 0.032 + Double(col) * 0.015
                burst.isRemovedOnCompletion = true
                dot.add(burst, forKey: "pixelSparkle")
            }
        }
    }
}

// MARK: - Edge Dock Panel & AppKit Interaction Host

private final class TodoEdgeFloatingPanel: NSPanel {
    var allowsKeyFocus = false
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { allowsKeyFocus }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) {
            return true
        }
        return performStandardEditKeyEquivalent(event)
    }
}

/// 承载 `NSHostingView` 的 AppKit 交互层：负责可靠的跨应用悬停监听（`.activeAlways`）、
/// 收起态的点击与垂直拖动调节停靠高度，以及拖入文字/链接/文件直建待办。
@MainActor
private final class TodoEdgeInteractionView: NSView {
    private let hostingView: NSView
    private var trackingAreaRef: NSTrackingArea?

    var isExpandedProvider: () -> Bool = { false }
    var isDragTargetedProvider: () -> Bool = { false }
    var placementProvider: () -> TodoPanelPlacement = { .right }
    var onHoverChange: ((Bool) -> Void)?
    var onCollapsedMouseDown: (() -> Void)?
    var onCollapsedClick: (() -> Void)?
    var onVerticalDragMoved: ((CGFloat) -> Void)?
    var onVerticalDragEnded: ((CGFloat) -> Void)?
    var onDragEntered: (() -> Void)?
    var onDragExited: (() -> Void)?
    var onDropPayload: ((TodoDragPayloadParser.Draft) -> Bool)?

    private var pointerDownScreenPoint: NSPoint?
    private var pointerDownWindowMidY: CGFloat = 0
    private var isDraggingVertically = false
    private var isAcceptingCurrentDrag = false

    init(hostingView: NSView) {
        self.hostingView = hostingView
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        registerForDraggedTypes([.fileURL, .URL, .string])
    }

    func resetPointerDragState() {
        pointerDownScreenPoint = nil
        isDraggingVertically = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        // 收起态或拖放悬停态由自身接管，避免内部 NSTextField 抢走 NSDraggingDestination 引起闪烁。
        if !isExpandedProvider() || isDragTargetedProvider() {
            return self
        }
        return super.hitTest(point) ?? self
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChange?(false)
    }

    override func mouseDown(with event: NSEvent) {
        guard !isExpandedProvider() else {
            super.mouseDown(with: event)
            return
        }
        onCollapsedMouseDown?()
        pointerDownScreenPoint = NSEvent.mouseLocation
        pointerDownWindowMidY = window?.frame.midY ?? 0
        isDraggingVertically = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isExpandedProvider(),
              placementProvider().isVerticalEdge,
              let startPoint = pointerDownScreenPoint else {
            super.mouseDragged(with: event)
            return
        }
        let current = NSEvent.mouseLocation
        let deltaY = current.y - startPoint.y
        if !isDraggingVertically && abs(deltaY) >= 4 {
            isDraggingVertically = true
        }
        if isDraggingVertically {
            onVerticalDragMoved?(pointerDownWindowMidY + deltaY)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard !isExpandedProvider() else {
            super.mouseUp(with: event)
            return
        }
        defer {
            pointerDownScreenPoint = nil
            isDraggingVertically = false
        }
        if isDraggingVertically, let startPoint = pointerDownScreenPoint {
            let deltaY = NSEvent.mouseLocation.y - startPoint.y
            onVerticalDragEnded?(pointerDownWindowMidY + deltaY)
        } else if pointerDownScreenPoint != nil {
            let localPoint = convert(event.locationInWindow, from: nil)
            if bounds.contains(localPoint) {
                onCollapsedClick?()
            }
        }
    }

    // MARK: NSDraggingDestination

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let accepted = hasSupportedDragPayload(sender.draggingPasteboard)
        isAcceptingCurrentDrag = accepted
        guard accepted else { return [] }
        onDragEntered?()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        isAcceptingCurrentDrag ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isAcceptingCurrentDrag = false
        onDragExited?()
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        isAcceptingCurrentDrag = false
        onDragExited?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isAcceptingCurrentDrag = false
        defer { onDragExited?() }
        guard let draft = extractDraft(from: sender.draggingPasteboard) else {
            return false
        }
        return onDropPayload?(draft) ?? false
    }

    private func hasSupportedDragPayload(_ pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.availableType(from: [.fileURL, .URL, .string]) != nil else {
            return false
        }
        return extractDraft(from: pasteboard) != nil
    }

    private func extractDraft(from pasteboard: NSPasteboard) -> TodoDragPayloadParser.Draft? {
        let fileURLs = (pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL]) ?? []

        let allURLs = (pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: nil
        ) as? [URL]) ?? []
        let webURLs = allURLs.filter { !$0.isFileURL }

        let text = pasteboard.string(forType: .string)
        return TodoDragPayloadParser.parse(
            fileURLs: fileURLs,
            urls: webURLs,
            text: text
        )
    }
}

// MARK: - Observable State & SwiftUI Shell

@MainActor
final class TodoEdgeDockViewModel: ObservableObject {
    @Published var placement: TodoPanelPlacement = .right
    @Published var isExpanded = false
    @Published var isPinned = false
    @Published var isHoveringCollapsed = false
    @Published var isDragTargeted = false
    @Published var pendingQuickAddFocus = false
    @Published var hardwareNotchWidth: CGFloat = 0
    @Published var topHardwareNotchInset: CGFloat = 8
    @Published var sparkleToken: UInt64 = 0
    @Published var dropFeedbackToken: UInt64 = 0
    @Published var dropFeedbackTitle: String?

    func triggerSparkle() {
        sparkleToken &+= 1
    }
}

private struct TodoEdgeDockShellView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var dockState: TodoEdgeDockViewModel
    @ObservedObject private var theme = PanelThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var onTogglePinned: (Bool) -> Void
    var onCollapse: () -> Void
    var onAutoHideSuspensionChange: (Bool) -> Void

    private var openTodos: [TodoItem] {
        appState.todos.filter { !$0.isCompleted }
    }

    private var pixelMood: TodoPixelStripMood {
        if dockState.isDragTargeted { return .dragHover }
        guard !openTodos.isEmpty else { return .idle }
        if openTodos.contains(where: { $0.dueState() == .overdue }) { return .overdue }
        if openTodos.contains(where: { $0.dueState() == .today || $0.priority == .high }) { return .attention }
        return .active
    }

    private var earRadius: CGFloat {
        dockState.isExpanded
            ? CGFloat(TodoEdgeDockGeometry.expandedEarRadius)
            : CGFloat(TodoEdgeDockGeometry.collapsedEarRadius)
    }

    private var outerRadius: CGFloat {
        if dockState.isExpanded {
            return 18
        }
        return dockState.placement == .top ? 11 : 10
    }

    var body: some View {
        let _ = theme.revision
        let shape = TodoEdgeNotchShape(
            placement: dockState.placement,
            earRadius: earRadius,
            outerRadius: outerRadius
        )
        let rimShape = TodoEdgeNotchExposedRimShape(
            placement: dockState.placement,
            earRadius: earRadius,
            outerRadius: outerRadius
        )

        ZStack {
            if dockState.isExpanded {
                TodoPanelView(
                    appState: appState,
                    placement: dockState.placement,
                    isPinned: dockState.isPinned,
                    isDragTargeted: dockState.isDragTargeted,
                    pendingQuickAddFocus: dockState.pendingQuickAddFocus,
                    dropFeedbackToken: dockState.dropFeedbackToken,
                    dropFeedbackTitle: dockState.dropFeedbackTitle,
                    onConsumeQuickAddFocus: { dockState.pendingQuickAddFocus = false },
                    onTogglePinned: onTogglePinned,
                    onClose: onCollapse,
                    onAutoHideSuspensionChange: onAutoHideSuspensionChange,
                    onTodoCreated: { dockState.triggerSparkle() }
                )
                .padding(expandedContentPadding)
                .transition(.opacity)
            } else {
                collapsedEdgeContent
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .background {
            shellMaterial(in: shape)
        }
        .overlay {
            let usesNativeGlassRim: Bool = {
                if #available(macOS 26.0, *) {
                    return PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency)
                }
                return false
            }()
            if dockState.isDragTargeted || !usesNativeGlassRim {
                rimShape
                    .stroke(
                        dockState.isDragTargeted
                            ? PanelDesign.accent.opacity(0.85)
                            : (PanelDesign.isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.08)),
                        lineWidth: dockState.isDragTargeted ? 1.5 : 0.5
                    )
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: dockState.isExpanded
        )
        .animation(
            reduceMotion ? nil : PanelDesign.quickAnimation,
            value: dockState.isDragTargeted
        )
        .appColorScheme()
    }

    private var expandedContentPadding: EdgeInsets {
        let ear = CGFloat(TodoEdgeDockGeometry.expandedEarRadius)
        switch dockState.placement {
        case .right:
            return EdgeInsets(top: ear, leading: 0, bottom: ear, trailing: 2)
        case .left:
            return EdgeInsets(top: ear, leading: 2, bottom: ear, trailing: 0)
        case .top:
            return EdgeInsets(top: dockState.topHardwareNotchInset, leading: ear, bottom: 4, trailing: ear)
        }
    }

    @ViewBuilder
    private var collapsedEdgeContent: some View {
        let openCount = openTodos.count
        switch dockState.placement {
        case .right, .left:
            VStack(spacing: 5) {
                PixelMatrixShimmerView(
                    orientation: .vertical,
                    mood: pixelMood,
                    isAnimating: !dockState.isExpanded,
                    sparkleToken: dockState.sparkleToken
                )
                .frame(width: 7, height: 27)

                if openCount > 0 {
                    Text(openCount > 99 ? "99+" : "\(openCount)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(PanelDesign.textPrimary.opacity(0.88))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.vertical, CGFloat(TodoEdgeDockGeometry.collapsedEarRadius) + 2)
            .padding(.horizontal, 2)
            .opacity(dockState.isHoveringCollapsed || openCount > 0 || dockState.isDragTargeted ? 1.0 : 0.82)
            .accessibilityLabel(
                openCount > 0
                    ? L("待办贴片，\(openCount) 项未完成", "Todo Dock, \(openCount) open")
                    : L("待办贴片", "Todo Dock")
            )

        case .top:
            HStack(spacing: 7) {
                PixelMatrixShimmerView(
                    orientation: .horizontal,
                    mood: pixelMood,
                    isAnimating: !dockState.isExpanded,
                    sparkleToken: dockState.sparkleToken
                )
                .frame(width: 23, height: 7)

                if dockState.hardwareNotchWidth > 1 {
                    Spacer(minLength: dockState.hardwareNotchWidth + 10)
                }

                Text(L("待办", "Todos"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(PanelDesign.textPrimary.opacity(openCount > 0 ? 0.92 : 0.66))
                    .lineLimit(1)

                if openCount > 0 {
                    Text(openCount > 99 ? "99+" : "\(openCount)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(PanelDesign.isDark ? Color.white : PanelDesign.accent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            PanelDesign.isDark ? PanelDesign.accent.opacity(0.85) : PanelDesign.accent.opacity(0.14),
                            in: Capsule()
                        )
                }
            }
            .padding(.horizontal, CGFloat(TodoEdgeDockGeometry.collapsedEarRadius) + 6)
            .frame(maxHeight: .infinity)
            .accessibilityLabel(
                openCount > 0
                    ? L("顶部待办灵动岛，\(openCount) 项未完成", "Top Todo Island, \(openCount) open")
                    : L("顶部待办灵动岛", "Top Todo Island")
            )
        }
    }

    @ViewBuilder
    private func shellMaterial(in shape: TodoEdgeNotchShape) -> some View {
        if reduceTransparency {
            shape.fill(Color(nsColor: .windowBackgroundColor))
        } else if #available(macOS 26.0, *), PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency) {
            ZStack {
                Color.clear
                    .glassEffect(.regular, in: shape)
                // 在 Apple 原生液态玻璃上叠加极轻的中性柔雾，保证浅/深色壁纸上文字与像素点阵皆清晰通透
                shape.fill(
                    PanelDesign.isDark
                        ? Color(nsColor: .windowBackgroundColor).opacity(dockState.isExpanded ? 0.50 : 0.56)
                        : Color(nsColor: .windowBackgroundColor).opacity(dockState.isExpanded ? 0.24 : 0.30)
                )
            }
        } else {
            ZStack {
                TodoEdgeNotchVisualEffectBackground(
                    placement: dockState.placement,
                    earRadius: earRadius,
                    outerRadius: outerRadius,
                    material: PanelDesign.isDark ? .hudWindow : .popover,
                    appearance: PanelTheme.nsAppearance
                )
                shape.fill(
                    PanelDesign.isDark
                        ? Color(nsColor: .windowBackgroundColor).opacity(dockState.isExpanded ? 0.50 : 0.56)
                        : Color(nsColor: .windowBackgroundColor).opacity(dockState.isExpanded ? 0.28 : 0.38)
                )
            }
        }
    }
}

// MARK: - Concave-Ear Masked NSVisualEffectView (macOS 15 Behind-Window Vibrancy)

/// `NSVisualEffectView` 在 `.behindWindow` 混合模式下不受 SwiftUI `.clipShape` 裁剪，
/// 必须通过与 `TodoEdgeNotchShape` 逐像素一致的 `maskImage` 才能裁出无矩形溢出的内凹耳廓毛玻璃与阴影。
private struct TodoEdgeNotchVisualEffectBackground: NSViewRepresentable {
    var placement: TodoPanelPlacement
    var earRadius: CGFloat
    var outerRadius: CGFloat
    var material: NSVisualEffectView.Material
    var appearance: NSAppearance?

    func makeNSView(context: Context) -> TodoEdgeNotchVibrancyNSView {
        let view = TodoEdgeNotchVibrancyNSView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        view.material = material
        view.appearance = appearance
        view.placement = placement
        view.earRadius = earRadius
        view.outerRadius = outerRadius
        return view
    }

    func updateNSView(_ nsView: TodoEdgeNotchVibrancyNSView, context: Context) {
        if nsView.material != material { nsView.material = material }
        if nsView.appearance != appearance { nsView.appearance = appearance }
        nsView.placement = placement
        nsView.earRadius = earRadius
        nsView.outerRadius = outerRadius
    }
}

private final class TodoEdgeNotchVibrancyNSView: NSVisualEffectView {
    var placement: TodoPanelPlacement = .right {
        didSet { if oldValue != placement { updateMaskIfNeeded(force: true) } }
    }
    var earRadius: CGFloat = 10 {
        didSet { if abs(oldValue - earRadius) > 0.1 { updateMaskIfNeeded(force: true) } }
    }
    var outerRadius: CGFloat = 10 {
        didSet { if abs(oldValue - outerRadius) > 0.1 { updateMaskIfNeeded(force: true) } }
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
            || abs(size.height - lastMaskedSize.height) > 0.5 else {
            return
        }
        lastMaskedSize = size
        let shape = TodoEdgeNotchShape(
            placement: placement,
            earRadius: earRadius,
            outerRadius: outerRadius
        )
        let cgPath = shape.path(in: CGRect(origin: .zero, size: size)).cgPath
        maskImage = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setFill()
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.addPath(cgPath)
                ctx.fillPath()
            }
            return true
        }
    }
}

// MARK: - TodoEdgeDockController

@MainActor
final class TodoEdgeDockController: NSObject, NSWindowDelegate {
    private static let hoverExpandDelay: Duration = .milliseconds(200)
    private static let hoverCollapseGraceDelay: Duration = .milliseconds(320)

    private let appState: AppState
    private let dockState = TodoEdgeDockViewModel()
    private let panel: TodoEdgeFloatingPanel
    private let interactionView: TodoEdgeInteractionView
    private let hostingView: NSHostingView<TodoEdgeDockShellView>

    private var edgeDockEnabled = true
    private var verticalRatio: Double = 0.50
    private var autoHideEnabled = true
    private var isAutoHideSuspended = false
    private var isMenuTracking = false
    private var isPointerInside = false
    private var activeScreen: NSScreen?
    private var previouslyActiveApp: NSRunningApplication?

    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCollapseTask: Task<Void, Never>?
    private var transitionID: UInt64 = 0

    nonisolated(unsafe) private var globalMouseMonitor: Any?
    nonisolated(unsafe) private var localMouseMonitor: Any?
    nonisolated(unsafe) private var screenChangeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var spaceChangeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var menuBeginObserver: NSObjectProtocol?
    nonisolated(unsafe) private var menuEndObserver: NSObjectProtocol?
    private var todosCancellable: AnyCancellable?
    private var lastOpenTodoCount = 0

    var onVerticalRatioCommitted: ((Double) -> Void)?
    var onExpandedChange: ((Bool) -> Void)?

    var isExpanded: Bool {
        dockState.isExpanded && panel.isVisible
    }

    var isPinned: Bool {
        dockState.isPinned
    }

    #if KEYLEAP_DEBUG_TOOLS
    var windowNumber: Int { panel.windowNumber }
    var windowFrame: NSRect { panel.frame }
    var windowLevel: Int { panel.level.rawValue }
    var isPanelVisible: Bool { panel.isVisible }

    func setFrameOrigin(_ origin: NSPoint) {
        panel.setFrameOrigin(origin)
    }
    #endif

    init(appState: AppState) {
        self.appState = appState
        self.edgeDockEnabled = appState.settings.todoEdgeDockEnabled
        self.verticalRatio = TodoEdgeDockGeometry.clampedVerticalRatio(appState.settings.todoEdgeDockVerticalRatio)
        self.autoHideEnabled = appState.settings.autoHidePanels
        self.lastOpenTodoCount = appState.todos.filter { !$0.isCompleted }.count
        self.dockState.placement = appState.settings.todoPanelPlacement

        let createdPanel = TodoEdgeFloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 26, height: 94),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        createdPanel.isReleasedWhenClosed = false
        createdPanel.isOpaque = false
        createdPanel.backgroundColor = .clear
        createdPanel.hasShadow = true
        createdPanel.isMovable = false
        createdPanel.hidesOnDeactivate = false
        createdPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        createdPanel.setAccessibilityIdentifier("keyleap.todo.edgeDock")
        self.panel = createdPanel

        var placeholderCollapse: (() -> Void)?
        var placeholderPin: ((Bool) -> Void)?
        var placeholderSuspend: ((Bool) -> Void)?

        let rootView = TodoEdgeDockShellView(
            appState: appState,
            dockState: dockState,
            onTogglePinned: { pinned in placeholderPin?(pinned) },
            onCollapse: { placeholderCollapse?() },
            onAutoHideSuspensionChange: { suspended in placeholderSuspend?(suspended) }
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.appearance = PanelTheme.nsAppearance
        self.hostingView = hosting
        self.interactionView = TodoEdgeInteractionView(hostingView: hosting)

        super.init()

        placeholderCollapse = { [weak self] in self?.collapse(reason: "close") }
        placeholderPin = { [weak self] pinned in self?.setPinned(pinned) }
        placeholderSuspend = { [weak self] suspended in self?.setAutoHideSuspended(suspended) }

        hosting.rootView = TodoEdgeDockShellView(
            appState: appState,
            dockState: dockState,
            onTogglePinned: { [weak self] pinned in self?.setPinned(pinned) },
            onCollapse: { [weak self] in self?.collapse(reason: "close") },
            onAutoHideSuspensionChange: { [weak self] suspended in self?.setAutoHideSuspended(suspended) }
        )

        interactionView.isExpandedProvider = { [weak self] in self?.dockState.isExpanded == true }
        interactionView.isDragTargetedProvider = { [weak self] in self?.dockState.isDragTargeted == true }
        interactionView.placementProvider = { [weak self] in self?.dockState.placement ?? .right }
        interactionView.onHoverChange = { [weak self] hovering in self?.handleHoverChange(hovering) }
        interactionView.onCollapsedMouseDown = { [weak self] in
            self?.hoverOpenTask?.cancel()
        }
        interactionView.onCollapsedClick = { [weak self] in
            self?.expand(on: nil, focusQuickAdd: true, activateApp: true)
        }
        interactionView.onVerticalDragMoved = { [weak self] centerY in
            self?.handleVerticalDrag(centerY: centerY, commit: false)
        }
        interactionView.onVerticalDragEnded = { [weak self] centerY in
            self?.handleVerticalDrag(centerY: centerY, commit: true)
        }
        interactionView.onDragEntered = { [weak self] in
            self?.handleDragEntered()
        }
        interactionView.onDragExited = { [weak self] in
            self?.handleDragExited()
        }
        interactionView.onDropPayload = { [weak self] draft in
            self?.handleDropPayload(draft) ?? false
        }

        panel.delegate = self
        panel.contentView = interactionView
        panel.onCancel = { [weak self] in
            self?.collapse(reason: "escape")
        }

        installSystemObservers()
        applyWindowLevel()
        applyTheme()
        setShowDuringScreenSharing(appState.settings.showDuringScreenSharing)
        syncWindowFrameAndVisibility(animated: false)
    }

    deinit {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
        }
        if let spaceChangeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceChangeObserver)
        }
        if let menuBeginObserver {
            NotificationCenter.default.removeObserver(menuBeginObserver)
        }
        if let menuEndObserver {
            NotificationCenter.default.removeObserver(menuEndObserver)
        }
    }

    func tearDown() {
        hoverOpenTask?.cancel()
        hoverCollapseTask?.cancel()
        todosCancellable?.cancel()
        todosCancellable = nil
        removeOutsideClickMonitors()
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
            self.screenChangeObserver = nil
        }
        if let spaceChangeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceChangeObserver)
            self.spaceChangeObserver = nil
        }
        if let menuBeginObserver {
            NotificationCenter.default.removeObserver(menuBeginObserver)
            self.menuBeginObserver = nil
        }
        if let menuEndObserver {
            NotificationCenter.default.removeObserver(menuEndObserver)
            self.menuEndObserver = nil
        }
        panel.delegate = nil
        panel.orderOut(nil)
        panel.close()
    }

    // MARK: - Public Controls

    func applySettings(
        placement: TodoPanelPlacement,
        edgeDockEnabled: Bool,
        verticalRatio: Double
    ) {
        let clampedRatio = TodoEdgeDockGeometry.clampedVerticalRatio(verticalRatio)
        let changed = dockState.placement != placement
            || self.edgeDockEnabled != edgeDockEnabled
            || abs(self.verticalRatio - clampedRatio) > 0.0005
        guard changed else { return }
        dockState.placement = placement
        self.edgeDockEnabled = edgeDockEnabled
        self.verticalRatio = clampedRatio
        applyWindowLevel()
        syncWindowFrameAndVisibility(animated: false)
    }

    func setAutoHide(_ enabled: Bool) {
        autoHideEnabled = enabled
        if dockState.isExpanded {
            refreshOutsideClickMonitors()
        }
    }

    func setPinned(_ pinned: Bool) {
        guard dockState.isPinned != pinned else { return }
        dockState.isPinned = pinned
        if pinned {
            hoverCollapseTask?.cancel()
        }
        refreshOutsideClickMonitors()
    }

    func setAutoHideSuspended(_ suspended: Bool) {
        isAutoHideSuspended = suspended
        if suspended {
            hoverCollapseTask?.cancel()
        }
    }

    func setTitle(_ title: String) {
        panel.title = title
    }

    func applyTheme() {
        let nsAppearance = PanelTheme.nsAppearance
        panel.appearance = nsAppearance
        panel.contentView?.appearance = nsAppearance
        hostingView.appearance = nsAppearance
        panel.invalidateShadow()
    }

    func setShowDuringScreenSharing(_ show: Bool) {
        panel.sharingType = show ? .readOnly : .none
    }

    func expand(
        on preferredScreen: NSScreen? = nil,
        focusQuickAdd: Bool = true,
        activateApp: Bool = true,
        animated: Bool = true
    ) {
        transitionID &+= 1
        hoverOpenTask?.cancel()
        hoverCollapseTask?.cancel()
        interactionView.resetPointerDragState()
        if let preferredScreen, NSScreen.screens.contains(where: { $0 === preferredScreen }) {
            activeScreen = preferredScreen
        } else if activeScreen == nil || !NSScreen.screens.contains(where: { $0 === activeScreen }) {
            activeScreen = resolvedDockScreen()
        }

        let screen = activeScreen ?? resolvedDockScreen()
        guard let screen else { return }
        updateScreenNotchMetrics(for: screen)
        let targetFrame = expandedRect(on: screen)

        let wasExpanded = dockState.isExpanded
        if activateApp && !NSApp.isActive {
            if let front = NSWorkspace.shared.frontmostApplication,
               front != NSRunningApplication.current {
                previouslyActiveApp = front
            }
        }
        dockState.isExpanded = true
        dockState.isHoveringCollapsed = false
        dockState.pendingQuickAddFocus = focusQuickAdd
        panel.allowsKeyFocus = true
        applyWindowLevel()

        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !wasExpanded {
            if !panel.isVisible || panel.screen !== screen {
                panel.setFrame(collapsedRect(on: screen), display: false)
                panel.orderFrontRegardless()
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.panel.invalidateShadow()
                }
            }
        } else {
            panel.setFrame(targetFrame, display: true)
            panel.invalidateShadow()
        }

        if activateApp {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }

        refreshOutsideClickMonitors()
        if !wasExpanded {
            onExpandedChange?(true)
        }
    }

    func collapse(
        on preferredScreen: NSScreen? = nil,
        animated: Bool = true,
        reason: String = "-",
        forceShowCollapsed: Bool = false
    ) {
        hoverOpenTask?.cancel()
        hoverCollapseTask?.cancel()
        if let preferredScreen, NSScreen.screens.contains(where: { $0 === preferredScreen }) {
            activeScreen = preferredScreen
        }
        let shouldShowCollapsed = edgeDockEnabled || forceShowCollapsed
        if !dockState.isExpanded && panel.isVisible == shouldShowCollapsed && preferredScreen == nil {
            return
        }

        transitionID &+= 1
        let currentToken = transitionID
        removeOutsideClickMonitors()

        let wasKey = panel.isKeyWindow
        let wasExpanded = dockState.isExpanded
        let appToRestore = previouslyActiveApp
        previouslyActiveApp = nil

        dockState.isExpanded = false
        dockState.isDragTargeted = false
        dockState.pendingQuickAddFocus = false
        panel.allowsKeyFocus = false
        panel.makeFirstResponder(nil)

        if !shouldShowCollapsed {
            panel.orderOut(nil)
            if wasKey, reason != "outsideClick", reason != "localOutsideClick" {
                restorePreviousApplicationIfAppropriate(appToRestore)
            }
            if wasExpanded {
                onExpandedChange?(false)
            }
            return
        }

        guard let screen = resolvedDockScreen() else {
            panel.orderOut(nil)
            if wasExpanded { onExpandedChange?(false) }
            return
        }
        updateScreenNotchMetrics(for: screen)
        let targetFrame = collapsedRect(on: screen)
        applyWindowLevel()

        // 立刻释放 key 焦点，避免 170ms 收起动画期间吞掉用户回原应用的键盘输入。
        if wasKey {
            panel.orderOut(nil)
            panel.orderFrontRegardless()
            if reason != "outsideClick", reason != "localOutsideClick" {
                restorePreviousApplicationIfAppropriate(appToRestore)
            }
        }

        if animated && wasExpanded && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.17
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
                panel.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.transitionID == currentToken else { return }
                    self.panel.invalidateShadow()
                }
            }
        } else {
            panel.setFrame(targetFrame, display: true)
            panel.orderFrontRegardless()
            panel.invalidateShadow()
        }

        if wasExpanded {
            onExpandedChange?(false)
        }
    }

    private func restorePreviousApplicationIfAppropriate(_ app: NSRunningApplication?) {
        guard let app, !app.isTerminated, NSApp.isActive else { return }
        let hasOtherVisibleKeyWindow = NSApp.windows.contains {
            $0 !== panel && $0.isVisible && $0.canBecomeKey
        }
        guard !hasOtherVisibleKeyWindow else { return }
        app.activate()
    }

    // MARK: - Hover, Drag-Reposition, and Drag-Drop

    private func handleHoverChange(_ hovering: Bool) {
        isPointerInside = hovering
        if !dockState.isExpanded {
            dockState.isHoveringCollapsed = hovering
            hoverOpenTask?.cancel()
            guard hovering else { return }
            let token = transitionID
            hoverOpenTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: Self.hoverExpandDelay)
                guard let self, !Task.isCancelled, self.transitionID == token,
                      self.isPointerInside, !self.dockState.isExpanded else { return }
                // 悬停展开不抢夺前台应用焦点，用户点击输入框时才自然聚焦打字
                self.expand(on: nil, focusQuickAdd: false, activateApp: false)
            }
        } else {
            if hovering {
                hoverCollapseTask?.cancel()
            } else {
                scheduleHoverCollapseIfAllowed()
            }
        }
    }

    private func scheduleHoverCollapseIfAllowed() {
        hoverCollapseTask?.cancel()
        guard dockState.isExpanded,
              shouldAutoCollapseOnHoverExit else { return }
        let token = transitionID
        hoverCollapseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.hoverCollapseGraceDelay)
            guard let self, !Task.isCancelled, self.transitionID == token,
                  self.dockState.isExpanded, !self.isPointerInside,
                  !self.panel.frame.contains(NSEvent.mouseLocation),
                  self.shouldAutoCollapseOnHoverExit else { return }
            self.collapse(animated: true, reason: "hoverExit")
        }
    }

    private var shouldAutoCollapseOnHoverExit: Bool {
        guard autoHideEnabled,
              !dockState.isPinned,
              !isAutoHideSuspended,
              !isMenuTracking,
              !dockState.isDragTargeted else {
            return false
        }
        // 用户正在待办输入框里打字时，光标移出边界也绝不误收起
        if panel.isKeyWindow, panel.firstResponder is NSTextView {
            return false
        }
        return true
    }

    private func handleVerticalDrag(centerY: CGFloat, commit: Bool) {
        hoverOpenTask?.cancel()
        guard dockState.placement.isVerticalEdge,
              let screen = resolvedDockScreen() else { return }
        let visible = PanelScreenFrame(
            x: screen.visibleFrame.origin.x,
            y: screen.visibleFrame.origin.y,
            width: screen.visibleFrame.width,
            height: screen.visibleFrame.height
        )
        let nextRatio = TodoEdgeDockGeometry.verticalRatio(forCenterY: Double(centerY), in: visible)
        verticalRatio = nextRatio
        panel.setFrame(collapsedRect(on: screen), display: true)
        if commit {
            onVerticalRatioCommitted?(nextRatio)
        }
    }

    private func handleDragEntered() {
        dockState.isDragTargeted = true
        hoverCollapseTask?.cancel()
        hoverOpenTask?.cancel()
        if !dockState.isExpanded {
            expand(on: nil, focusQuickAdd: false, activateApp: false)
        }
    }

    private func handleDragExited() {
        dockState.isDragTargeted = false
        // 拖拽会话期间 AppKit 会抑制 mouseExited，结束时按真实鼠标坐标重新同步。
        isPointerInside = panel.frame.contains(NSEvent.mouseLocation)
        if dockState.isExpanded && !isPointerInside {
            scheduleHoverCollapseIfAllowed()
        }
    }

    private func handleDropPayload(_ draft: TodoDragPayloadParser.Draft) -> Bool {
        guard let created = appState.createTodo(
            title: draft.title,
            detail: draft.detail,
            categoryPath: TodoFactory.defaultCategoryPath,
            externalLinkString: draft.externalLinkString,
            dueDate: nil,
            priority: .normal
        ) else {
            return false
        }
        dockState.triggerSparkle()
        dockState.dropFeedbackTitle = created.title
        dockState.dropFeedbackToken &+= 1
        SoundFeedbackManager.shared.play(.clipboardCopy)
        return true
    }

    // MARK: - Window Geometry & System Observers

    private func installSystemObservers() {
        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.activeScreen = nil
                self?.syncWindowFrameAndVisibility(animated: false)
            }
        }

        spaceChangeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncWindowFrameAndVisibility(animated: false)
            }
        }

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

        todosCancellable = appState.$todos
            .sink { [weak self] todos in
                guard let self else { return }
                let openCount = todos.filter { !$0.isCompleted }.count
                let wasEmpty = self.lastOpenTodoCount == 0
                let isEmpty = openCount == 0
                let added = openCount > self.lastOpenTodoCount
                self.lastOpenTodoCount = openCount
                if added {
                    self.dockState.triggerSparkle()
                }
                if wasEmpty != isEmpty, !self.dockState.isExpanded {
                    self.syncWindowFrameAndVisibility(animated: true)
                }
            }
    }

    private func applyWindowLevel() {
        // 顶部灵动岛需贴合菜单栏高度显示（.statusBar），侧边贴片保持 .floating 不遮系统菜单与截图层
        panel.level = dockState.placement == .top ? .statusBar : .floating
    }

    private func syncWindowFrameAndVisibility(animated: Bool) {
        if !edgeDockEnabled && !dockState.isExpanded {
            panel.orderOut(nil)
            return
        }
        guard let screen = resolvedDockScreen() else {
            panel.orderOut(nil)
            return
        }
        updateScreenNotchMetrics(for: screen)
        let target = dockState.isExpanded ? expandedRect(on: screen) : collapsedRect(on: screen)
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && panel.isVisible {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
                panel.animator().setFrame(target, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.panel.invalidateShadow()
                }
            }
        } else {
            panel.setFrame(target, display: true)
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
            panel.invalidateShadow()
        }
    }

    private func resolvedDockScreen() -> NSScreen? {
        if let activeScreen, NSScreen.screens.contains(where: { $0 === activeScreen }) {
            return activeScreen
        }
        let mouse = NSEvent.mouseLocation
        if let hovered = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return hovered
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func updateScreenNotchMetrics(for screen: NSScreen) {
        dockState.hardwareNotchWidth = CGFloat(hardwareNotchWidth(for: screen))
        // 顶部灵动岛展开时，在有硬件刘海的 MacBook 上完全避让刘海高度；外接屏留出舒展顶边距。
        if screen.safeAreaInsets.top > 0 {
            dockState.topHardwareNotchInset = screen.safeAreaInsets.top + 4
        } else {
            dockState.topHardwareNotchInset = 10
        }
    }

    private func hardwareNotchWidth(for screen: NSScreen) -> Double {
        guard screen.safeAreaInsets.top > 0,
              let leftArea = screen.auxiliaryTopLeftArea,
              let rightArea = screen.auxiliaryTopRightArea else {
            return 0
        }
        return max(0, Double(rightArea.minX - leftArea.maxX))
    }

    private func collapsedRect(on screen: NSScreen) -> NSRect {
        let full = PanelScreenFrame(
            x: screen.frame.origin.x,
            y: screen.frame.origin.y,
            width: screen.frame.width,
            height: screen.frame.height
        )
        let visible = PanelScreenFrame(
            x: screen.visibleFrame.origin.x,
            y: screen.visibleFrame.origin.y,
            width: screen.visibleFrame.width,
            height: screen.visibleFrame.height
        )
        // 使用已在 $todos.sink 更新过的 lastOpenTodoCount，避免 Combine willSet 阶段读到旧数组。
        let hasPending = lastOpenTodoCount > 0
        let rect = TodoEdgeDockGeometry.collapsedFrame(
            fullFrame: full,
            visibleFrame: visible,
            placement: dockState.placement,
            verticalRatio: verticalRatio,
            hasPendingTodos: hasPending,
            hardwareNotchWidth: hardwareNotchWidth(for: screen)
        )
        return NSRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }

    private func expandedRect(on screen: NSScreen) -> NSRect {
        let full = PanelScreenFrame(
            x: screen.frame.origin.x,
            y: screen.frame.origin.y,
            width: screen.frame.width,
            height: screen.frame.height
        )
        let visible = PanelScreenFrame(
            x: screen.visibleFrame.origin.x,
            y: screen.visibleFrame.origin.y,
            width: screen.visibleFrame.width,
            height: screen.visibleFrame.height
        )
        let rect = TodoEdgeDockGeometry.expandedFrame(
            fullFrame: full,
            visibleFrame: visible,
            placement: dockState.placement,
            verticalRatio: verticalRatio
        )
        return NSRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }

    // MARK: - Outside Click Monitors

    private func refreshOutsideClickMonitors() {
        let shouldMonitor = dockState.isExpanded && autoHideEnabled && !dockState.isPinned
        if shouldMonitor {
            installOutsideClickMonitorsIfNeeded()
        } else {
            removeOutsideClickMonitors()
        }
    }

    private func installOutsideClickMonitorsIfNeeded() {
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                let clickPoint = NSEvent.mouseLocation
                let capturedToken = MainActor.assumeIsolated { self?.transitionID }
                Task { @MainActor [weak self] in
                    guard let self,
                          let capturedToken,
                          self.transitionID == capturedToken,
                          self.dockState.isExpanded,
                          !self.dockState.isPinned,
                          !self.isAutoHideSuspended,
                          !self.isMenuTracking,
                          NSApp.modalWindow == nil,
                          !self.panel.frame.contains(clickPoint),
                          !PanelEventRouting.hasMarkedText(in: self.panel) else { return }
                    self.collapse(animated: true, reason: "outsideClick")
                }
            }
        }
        if localMouseMonitor == nil {
            localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, self.dockState.isExpanded,
                      !self.dockState.isPinned,
                      !self.isAutoHideSuspended,
                      !self.isMenuTracking,
                      NSApp.modalWindow == nil,
                      !PanelEventRouting.hasMarkedText(in: self.panel) else {
                    return event
                }
                if let eventWindow = event.window {
                    if eventWindow === self.panel || eventWindow.level.rawValue > self.panel.level.rawValue {
                        return event
                    }
                }
                self.collapse(animated: true, reason: "localOutsideClick")
                return event
            }
        }
    }

    private func removeOutsideClickMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // 如果鼠标也不在面板内，且不再聚焦输入框，按常规宽限延迟收起
        if dockState.isExpanded && !isPointerInside {
            scheduleHoverCollapseIfAllowed()
        }
    }
}
