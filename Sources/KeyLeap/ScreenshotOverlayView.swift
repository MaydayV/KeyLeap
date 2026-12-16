import AppKit
import KeyLeapCore
import SwiftUI

private enum ScreenshotOverlayGeometry {
    static func localRect(_ rect: ScreenshotRect, origin: CGPoint, screenHeight: Double) -> CGRect {
        let x = rect.minX - Double(origin.x)
        let yFromBottom = rect.minY - Double(origin.y)
        let y = screenHeight - yFromBottom - rect.height
        return CGRect(x: x, y: y, width: rect.width, height: rect.height)
    }

    static func previewCornerRadius(style: ScreenshotStyle, content: CGRect) -> CGFloat {
        let maxR = min(content.width, content.height) / 2
        return CGFloat(min(max(style.cornerRadius, 0), Double(maxR)))
    }

    static func previewPadding(style: ScreenshotStyle) -> CGFloat {
        CGFloat(max(0, style.contentPadding))
    }
}

/// Isolated `.selecting` hover layer observing only `ScreenshotHoverState`,
/// keeping the full-screen frozen screenshot `Image` out of 60–120 Hz hover diffs.
private struct ScreenshotSelectingHoverOverlay: View {
    @ObservedObject var hoverState: ScreenshotHoverState
    let displayID: CGDirectDisplayID
    let showsHintOnDisplay: (ScreenshotRect) -> Bool
    let size: CGSize
    let origin: CGPoint
    let screenHeight: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !hoverState.isAnimating)) { _ in
            let sample = hoverState.sample() ?? hoverState.snapTarget.map {
                ScreenshotSnapMorph.Sample(
                    rect: $0.rect,
                    cornerRadius: ScreenshotHoverPolicy.cornerRadius(for: $0.kind),
                    settled: true
                )
            }
            let _ = {
                if hoverState.isAnimating, sample?.settled ?? true {
                    hoverState.notifySettledIfNeeded()
                }
            }()
            ZStack(alignment: .topLeading) {
                Canvas { context, canvasSize in
                    if let sample, let occluded = hoverState.occludedPreview {
                        let local = ScreenshotOverlayGeometry.localRect(sample.rect, origin: origin, screenHeight: screenHeight)
                        let windowLocal = ScreenshotOverlayGeometry.localRect(
                            occluded.unclippedRect,
                            origin: origin,
                            screenHeight: screenHeight
                        )
                        if windowLocal.intersects(CGRect(origin: .zero, size: canvasSize)) {
                            let radius = CGFloat(max(0, sample.cornerRadius))
                            let clipPath = radius > 0.01
                                ? Path(roundedRect: local, cornerRadius: radius, style: .continuous)
                                : Path(local)
                            context.drawLayer { layer in
                                layer.clip(to: clipPath)
                                layer.draw(Image(nsImage: occluded.previewImage), in: windowLocal)
                            }
                        }
                    }

                    var maskPath = Path(CGRect(origin: .zero, size: canvasSize))
                    if let sample {
                        let local = ScreenshotOverlayGeometry.localRect(sample.rect, origin: origin, screenHeight: screenHeight)
                        let radius = CGFloat(max(0, sample.cornerRadius))
                        if radius > 0.01 {
                            maskPath.addRoundedRect(
                                in: local,
                                cornerSize: CGSize(width: radius, height: radius),
                                style: .continuous
                            )
                        } else {
                            maskPath.addRect(local)
                        }
                    }
                    context.fill(
                        maskPath,
                        with: .color(.black.opacity(0.50)),
                        style: FillStyle(eoFill: true)
                    )

                    if let sample {
                        let local = ScreenshotOverlayGeometry.localRect(sample.rect, origin: origin, screenHeight: screenHeight)
                        let lineWidth: CGFloat = 2
                        let insetRect = local.width > lineWidth && local.height > lineWidth
                            ? local.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
                            : local
                        let radius = max(0, CGFloat(sample.cornerRadius) - lineWidth / 2)
                        let borderPath = radius > 0.01
                            ? Path(roundedRect: insetRect, cornerRadius: radius, style: .continuous)
                            : Path(insetRect)
                        context.stroke(borderPath, with: .color(PanelDesign.accent), lineWidth: lineWidth)
                    }
                }
                .allowsHitTesting(false)

                if let sample, let hint = hoverState.snapLevelHint, showsHintOnDisplay(sample.rect) {
                    let local = ScreenshotOverlayGeometry.localRect(sample.rect, origin: origin, screenHeight: screenHeight)
                    let clampedX = min(max(local.midX, 90), max(90, size.width - 90))
                    Text(hint)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ScreenshotToolbarChrome.label)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            ScreenshotChromeBackground(
                                shape: PanelChromeShape(role: .capsule, corner: 5),
                                isNativeCapsule: true,
                                opacityMultiplier: 0.92
                            )
                        )
                        .position(x: clampedX, y: max(18, local.minY - 16))
                        .allowsHitTesting(false)
                }
            }
        }
        .onAppear {
            hoverState.setReduceMotion(reduceMotion)
        }
        .onChange(of: reduceMotion) { _, value in
            hoverState.setReduceMotion(value)
        }
    }
}

/// Isolated dim-mask overlay observing `ScreenshotSelectionDragState` during `.selecting` drag.
private struct ScreenshotDimOverlayView: View {
    let phase: CaptureInteractionState
    let selection: ScreenshotRect?
    @ObservedObject var selectionDragState: ScreenshotSelectionDragState
    let origin: CGPoint
    let screenHeight: Double
    let style: ScreenshotStyle

    private var activeSelection: ScreenshotRect? {
        switch phase {
        case .annotating, .exporting, .scrollingCapture:
            return selection
        case .selecting, .idle:
            return selectionDragState.draftSelection ?? selection
        }
    }

    var body: some View {
        Canvas { context, canvasSize in
            let fullBounds = CGRect(origin: .zero, size: canvasSize)
            if let rect = activeSelection {
                let content = ScreenshotOverlayGeometry.localRect(rect, origin: origin, screenHeight: screenHeight)
                let radius = ScreenshotOverlayGeometry.previewCornerRadius(style: style, content: content)
                let padding = ScreenshotOverlayGeometry.previewPadding(style: style)

                if padding > 0.5 {
                    let outer = content.insetBy(dx: -padding, dy: -padding)
                    let outerRadius = radius + padding * 0.15

                    var outerMask = Path(fullBounds)
                    outerMask.addRoundedRect(
                        in: outer,
                        cornerSize: CGSize(width: outerRadius, height: outerRadius),
                        style: .continuous
                    )
                    context.fill(
                        outerMask,
                        with: .color(.black.opacity(0.50)),
                        style: FillStyle(eoFill: true)
                    )

                    var paddingRing = Path(roundedRect: outer, cornerRadius: outerRadius, style: .continuous)
                    paddingRing.addRoundedRect(
                        in: content,
                        cornerSize: CGSize(width: radius, height: radius),
                        style: .continuous
                    )
                    // Matches prior `.destinationOut` white@0.55 over black@0.50: 0.50 * (1 - 0.55) = 0.225.
                    context.fill(
                        paddingRing,
                        with: .color(.black.opacity(0.225)),
                        style: FillStyle(eoFill: true)
                    )
                } else {
                    var mask = Path(fullBounds)
                    mask.addRoundedRect(
                        in: content,
                        cornerSize: CGSize(width: radius, height: radius),
                        style: .continuous
                    )
                    context.fill(
                        mask,
                        with: .color(.black.opacity(0.50)),
                        style: FillStyle(eoFill: true)
                    )
                }
            } else {
                context.fill(Path(fullBounds), with: .color(.black.opacity(0.50)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Switches between the `.selecting` hover-snap overlay and the active-selection dim cutout
/// while keeping `ScreenshotOverlayView`'s background `Image` isolated from drag-selection diffs.
private struct ScreenshotBackdropOverlayView: View {
    let phase: CaptureInteractionState
    let selection: ScreenshotRect?
    let hoverState: ScreenshotHoverState
    @ObservedObject var selectionDragState: ScreenshotSelectionDragState
    let displayID: CGDirectDisplayID
    let showsHintOnDisplay: (ScreenshotRect) -> Bool
    let size: CGSize
    let origin: CGPoint
    let screenHeight: Double
    let style: ScreenshotStyle

    var body: some View {
        if phase == .selecting && selection == nil && selectionDragState.draftSelection == nil {
            ScreenshotSelectingHoverOverlay(
                hoverState: hoverState,
                displayID: displayID,
                showsHintOnDisplay: showsHintOnDisplay,
                size: size,
                origin: origin,
                screenHeight: screenHeight
            )
        } else {
            ScreenshotDimOverlayView(
                phase: phase,
                selection: selection,
                selectionDragState: selectionDragState,
                origin: origin,
                screenHeight: screenHeight,
                style: style
            )
        }
    }
}

/// Isolated shadow canvas so 60–120 Hz hoverTarget changes never re-run the Gaussian shadow filter.
private struct ScreenshotSelectionShadowView: View, Equatable {
    let localSize: CGSize
    let outerSize: CGSize
    let outerMid: CGPoint
    let padding: CGFloat
    let radius: CGFloat
    let blur: CGFloat

    var body: some View {
        let content = Path(
            roundedRect: CGRect(x: padding, y: padding, width: localSize.width, height: localSize.height),
            cornerRadius: radius,
            style: .continuous
        )
        Canvas { context, _ in
            context.drawLayer { layer in
                // SwiftUI 的阴影半径约为 Core Graphics 模糊值的一半。
                layer.addFilter(.shadow(
                    color: .black.opacity(0.42),
                    radius: blur / 2,
                    y: blur * ScreenshotExportLayout.shadowOffsetPerBlur
                ))
                layer.fill(content, with: .color(.black))
            }
            context.blendMode = .destinationOut
            context.fill(content, with: .color(.black))
        }
        .frame(width: max(outerSize.width, 1), height: max(outerSize.height, 1))
        .position(x: outerMid.x, y: outerMid.y)
        .allowsHitTesting(false)
    }
}

/// Isolated selection chrome observing `ScreenshotSelectionDragState` & `ScreenshotAnnotationInteractionState`.
private struct ScreenshotSelectionChromeView: View {
    let phase: CaptureInteractionState
    let selection: ScreenshotRect?
    @ObservedObject var selectionDragState: ScreenshotSelectionDragState
    @ObservedObject var interactionState: ScreenshotAnnotationInteractionState
    let isLongImageSession: Bool
    let isEditingPin: Bool
    let origin: CGPoint
    let screenHeight: Double
    let canvas: CGSize
    let style: ScreenshotStyle
    let toolbarFrame: CGRect?
    @State private var measuredSizeBadgeSize = CGSize(width: 84, height: 22)

    private var activeSelection: ScreenshotRect? {
        switch phase {
        case .annotating, .exporting, .scrollingCapture:
            return selection
        case .selecting, .idle:
            return selectionDragState.draftSelection ?? selection
        }
    }

    var body: some View {
        if let rect = activeSelection {
            let local = ScreenshotOverlayGeometry.localRect(rect, origin: origin, screenHeight: screenHeight)
            let radius = ScreenshotOverlayGeometry.previewCornerRadius(style: style, content: local)
            let padding = ScreenshotOverlayGeometry.previewPadding(style: style)
            let activeBorder: Bool = {
                switch interactionState.hoverTarget {
                case .selection, .resize:
                    return true
                case .none, .annotation:
                    return false
                }
            }()
            let borderWidth: CGFloat = activeBorder ? 2.5 : 1.5

            ZStack {
                if style.canvasBackground != .transparent, phase == .annotating, padding > 0.5 {
                    let outer = local.insetBy(dx: -padding, dy: -padding)
                    let outerRadius = radius + padding * 0.15
                    let stops = style.canvasBackground.gradientStops.map {
                        Color(red: $0.r, green: $0.g, blue: $0.b)
                    }
                    Canvas { context, _ in
                        var framePath = Path(
                            roundedRect: CGRect(origin: .zero, size: outer.size),
                            cornerRadius: outerRadius,
                            style: .continuous
                        )
                        framePath.addRoundedRect(
                            in: CGRect(origin: CGPoint(x: padding, y: padding), size: local.size),
                            cornerSize: CGSize(width: radius, height: radius),
                            style: .continuous
                        )
                        context.fill(
                            framePath,
                            with: .linearGradient(
                                Gradient(colors: stops),
                                startPoint: .zero,
                                endPoint: CGPoint(x: outer.width, y: outer.height)
                            ),
                            style: FillStyle(eoFill: true)
                        )
                    }
                    .frame(width: max(outer.width, 1), height: max(outer.height, 1))
                    .position(x: outer.midX, y: outer.midY)
                    .allowsHitTesting(false)
                }

                if padding > 0.5 {
                    let outer = local.insetBy(dx: -padding, dy: -padding)
                    RoundedRectangle(cornerRadius: radius + padding * 0.15, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(0.35),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                        .frame(width: max(outer.width, 1), height: max(outer.height, 1))
                        .position(x: outer.midX, y: outer.midY)
                }

                if style.shadowEnabled, phase == .annotating, padding > 0.5 {
                    let outer = local.insetBy(dx: -padding, dy: -padding)
                    let blur = ScreenshotExportLayout.shadowBlurPoints(style: style)
                    ScreenshotSelectionShadowView(
                        localSize: local.size,
                        outerSize: outer.size,
                        outerMid: CGPoint(x: outer.midX, y: outer.midY),
                        padding: padding,
                        radius: radius,
                        blur: blur
                    )
                    .equatable()
                }

                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(PanelDesign.accent, lineWidth: borderWidth)
                    .frame(width: max(local.width, 1), height: max(local.height, 1))
                    .position(x: local.midX, y: local.midY)

                if phase == .annotating, !isLongImageSession, !isEditingPin {
                    ForEach(ScreenshotResizeHandle.allCases, id: \.self) { handle in
                        resizeHandle(handle, selection: local)
                    }
                }

                let badgeCenter = ScreenshotToolbarPlacement.sizeBadgeCenter(
                    selection: ScreenshotRect(
                        x: Double(local.minX),
                        y: Double(local.minY),
                        width: Double(local.width),
                        height: Double(local.height)
                    ),
                    previewPadding: Double(padding),
                    badgeWidth: Double(measuredSizeBadgeSize.width),
                    badgeHeight: Double(measuredSizeBadgeSize.height),
                    toolbarFrame: toolbarFrame.map {
                        ScreenshotRect(
                            x: Double($0.minX),
                            y: Double($0.minY),
                            width: Double($0.width),
                            height: Double($0.height)
                        )
                    },
                    canvasWidth: Double(canvas.width),
                    canvasHeight: Double(canvas.height)
                )

                Text("\(Int(rect.width.rounded())) × \(Int(rect.height.rounded()))")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ScreenshotToolbarChrome.label)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        ScreenshotChromeBackground(
                            shape: PanelChromeShape(role: .capsule, corner: 5),
                            isNativeCapsule: true,
                            opacityMultiplier: 0.92
                        )
                    )
                    .onGeometryChange(for: CGSize.self) { geometry in
                        geometry.size
                    } action: { newSize in
                        if abs(measuredSizeBadgeSize.width - newSize.width) > 0.5 ||
                            abs(measuredSizeBadgeSize.height - newSize.height) > 0.5 {
                            measuredSizeBadgeSize = newSize
                        }
                    }
                    .position(
                        x: badgeCenter.x,
                        y: badgeCenter.y
                    )
            }
            .frame(width: canvas.width, height: canvas.height)
            .allowsHitTesting(false)
        }
    }

    private func resizeHandle(_ handle: ScreenshotResizeHandle, selection: CGRect) -> some View {
        let point: CGPoint = switch handle {
        case .top:
            CGPoint(x: selection.midX, y: selection.minY)
        case .bottom:
            CGPoint(x: selection.midX, y: selection.maxY)
        case .left:
            CGPoint(x: selection.minX, y: selection.midY)
        case .right:
            CGPoint(x: selection.maxX, y: selection.midY)
        case .topLeft:
            CGPoint(x: selection.minX, y: selection.minY)
        case .topRight:
            CGPoint(x: selection.maxX, y: selection.minY)
        case .bottomLeft:
            CGPoint(x: selection.minX, y: selection.maxY)
        case .bottomRight:
            CGPoint(x: selection.maxX, y: selection.maxY)
        }
        let isActive = interactionState.hoverTarget == .resize(handle)
        return Circle()
            .fill(isActive ? PanelDesign.accent : Color.white)
            .overlay(Circle().strokeBorder(PanelDesign.accent, lineWidth: 1.5))
            .frame(width: isActive ? 9 : 7, height: isActive ? 9 : 7)
            .position(point)
    }
}

private struct ScreenshotSelectionMoveBadgeView: View {
    @ObservedObject var interactionState: ScreenshotAnnotationInteractionState
    let selection: ScreenshotRect
    let origin: CGPoint
    let screenHeight: Double

    var body: some View {
        if case .selection = interactionState.hoverTarget,
           interactionState.isToolbarDimmedForInteraction {
            let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
            Image(appSymbol: "arrow.up.and.down.and.arrow.left.and.right")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(PanelDesign.accentForeground)
                .padding(8)
                .background(
                    PanelChromeShape(role: .control, corner: 7)
                        .fill(PanelDesign.accent.opacity(0.94))
                )
                .overlay(
                    PanelChromeBorder(
                        role: .control,
                        color: PanelDesign.accentSecondary.opacity(0.72),
                        calibrationColor: PanelDesign.danger,
                        corner: 7
                    )
                )
                .shadow(
                    color: ScreenshotToolbarChrome.shadowColor(regularOpacity: 0.25),
                    radius: 4,
                    x: 0,
                    y: 1
                )
                .position(x: local.midX, y: local.midY)
                .allowsHitTesting(false)
        }
    }
}

private struct ScreenshotColorPickHUDView: View {
    @ObservedObject var colorPickerState: ScreenshotColorPickerState
    let size: CGSize
    let origin: CGPoint
    let screenHeight: Double

    var body: some View {
        let pointer = colorPickerState.pickPointerLocation
        let localX = pointer.x - origin.x
        let localY = (origin.y + screenHeight) - pointer.y
        let text = colorPickerState.pickedPreview.map {
            PickedColorFormatting.string($0, format: colorPickerState.pickedFormat)
        } ?? "—"
        let swatch = colorPickerState.pickedPreview.map {
            Color(
                red: Double($0.r) / 255,
                green: Double($0.g) / 255,
                blue: Double($0.b) / 255
            )
        } ?? Color.gray
        let side = ScreenshotCaptureController.pickLoupeRadius * 2 + 1
        let pixels = colorPickerState.pickLoupePixels

        HStack(spacing: 8) {
            colorPickLoupe(side: side, pixels: pixels)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(swatch)
                .frame(width: 18, height: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(Color.white.opacity(0.55), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 1) {
                Text(text)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ScreenshotToolbarChrome.label)
                Text(L("单击复制 · ⇧ 切换格式 · Esc 取消", "Click to copy · ⇧ Switch format · Esc Cancel"))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            ScreenshotChromeBackground(shape: PanelChromeShape(role: .panel, corner: 10), nativeCornerRadius: 10)
                .shadow(
                    color: ScreenshotToolbarChrome.shadowColor(regularOpacity: 0.35),
                    radius: 10,
                    x: 0,
                    y: 4
                )
        )
        .overlay(
            PanelChromeBorder(
                role: .panel,
                color: ScreenshotToolbarChrome.panelStroke,
                calibrationColor: PanelDesign.accent,
                corner: 10
            )
        )
        .position(
            x: min(max(localX + 72, 90), size.width - 90),
            y: min(max(localY + 68, 56), size.height - 48)
        )
        .allowsHitTesting(false)
        .zIndex(200)
    }

    private func colorPickLoupe(side: Int, pixels: [PickedColor]) -> some View {
        let cell: CGFloat = 7
        return Canvas { context, _ in
            guard pixels.count == side * side, side > 0 else { return }
            for row in 0..<side {
                for col in 0..<side {
                    let color = pixels[row * side + col]
                    let rect = CGRect(
                        x: CGFloat(col) * cell,
                        y: CGFloat(row) * cell,
                        width: cell,
                        height: cell
                    )
                    context.fill(
                        Path(rect),
                        with: .color(
                            Color(
                                red: Double(color.r) / 255,
                                green: Double(color.g) / 255,
                                blue: Double(color.b) / 255
                            )
                        )
                    )
                }
            }
            let mid = CGFloat(side / 2) * cell
            context.stroke(
                Path(CGRect(x: mid, y: mid, width: cell, height: cell)),
                with: .color(.white),
                lineWidth: 1.5
            )
            context.stroke(
                Path(CGRect(x: mid, y: mid, width: cell, height: cell)),
                with: .color(.black),
                lineWidth: 0.8
            )
        }
        .frame(width: cell * CGFloat(side), height: cell * CGFloat(side))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(Color.white.opacity(0.55), lineWidth: 1)
        )
    }
}

/// Caches baked committed annotations as a Retina `CGImage` plus per-annotation stroke `Path`
/// and rasterized text `NSImage`s so 60–120 Hz hover/drag never re-rasterizes committed strokes.
@MainActor
private final class ScreenshotAnnotationRenderCache: ObservableObject {
    struct BakeKey: Equatable {
        let annotations: [ScreenshotAnnotation]
        let localSize: CGSize
        let localOriginIfSpatialSourcesUsed: CGPoint?
        let canvasSize: CGSize
        let cornerRadius: CGFloat
        let mosaicBlockSize: Double?
        let mosaicPreviewID: ObjectIdentifier?
        let blurPreviewID: ObjectIdentifier?
        let restoreSourceID: ObjectIdentifier?
        let isScopedRestoreSource: Bool
        let scale: CGFloat
    }

    private struct PathKey: Hashable {
        let id: UUID
        let pointCount: Int
        let firstX: Double
        let firstY: Double
        let lastX: Double
        let lastY: Double
        let localWidth: Double
        let localHeight: Double
        let lineWidth: Double
        let lineStyle: ScreenshotLineStyle
        let kind: ScreenshotAnnotationKind
    }

    private struct TextKey: Hashable {
        let id: UUID
        let text: String
        let sequenceNumber: Int?
        let fontSize: Double
        let fontFamily: ScreenshotTextFontFamily
        let isBold: Bool
        let hasBackground: Bool
        let colorHex: UInt32
        let width: Double
        let height: Double
    }

    private var bakedKey: BakeKey?
    private var bakedImage: CGImage?
    private var bakedScale: CGFloat = 2
    private var pathCache: [PathKey: Path] = [:]
    private var textImageCache: [TextKey: NSImage] = [:]

    deinit {
        bakedImage = nil
        pathCache.removeAll()
        textImageCache.removeAll()
    }

    func invalidateAll() {
        bakedKey = nil
        bakedImage = nil
        pathCache.removeAll()
        textImageCache.removeAll()
    }

    func invalidateBakedImage() {
        bakedKey = nil
        bakedImage = nil
    }

    func bakedCGImage(
        for key: BakeKey,
        allowRebake: Bool,
        renderView: () -> AnyView
    ) -> (image: CGImage, scale: CGFloat)? {
        if key.annotations.isEmpty || key.localSize.width < 1 || key.localSize.height < 1 {
            invalidateBakedImage()
            return nil
        }
        if bakedKey == key, let bakedImage {
            return (bakedImage, bakedScale)
        }
        guard allowRebake else {
            return nil
        }
        let renderer = ImageRenderer(content: renderView())
        renderer.scale = key.scale
        renderer.proposedSize = ProposedViewSize(key.localSize)
        guard let cgImage = renderer.cgImage else {
            return nil
        }
        bakedKey = key
        bakedImage = cgImage
        bakedScale = key.scale
        return (cgImage, key.scale)
    }

    func cachedStrokePath(
        for annotation: ScreenshotAnnotation,
        in local: CGRect,
        geometryWidth: CGFloat,
        isCacheable: Bool,
        builder: () -> Path
    ) -> Path {
        guard isCacheable, let first = annotation.points.first, let last = annotation.points.last else {
            return builder()
        }
        let key = PathKey(
            id: annotation.id,
            pointCount: annotation.points.count,
            firstX: first.x,
            firstY: first.y,
            lastX: last.x,
            lastY: last.y,
            localWidth: Double(local.width),
            localHeight: Double(local.height),
            lineWidth: Double(geometryWidth),
            lineStyle: annotation.lineStyle,
            kind: annotation.kind
        )
        if let cached = pathCache[key] {
            return cached
        }
        if pathCache.count >= 256 {
            pathCache.removeAll(keepingCapacity: true)
        }
        let path = builder()
        pathCache[key] = path
        return path
    }

    func cachedTextImage(
        for annotation: ScreenshotAnnotation,
        textRect: CGRect,
        fontSize: CGFloat,
        isCacheable: Bool,
        builder: () -> NSImage
    ) -> NSImage {
        guard isCacheable else {
            return builder()
        }
        let key = TextKey(
            id: annotation.id,
            text: annotation.text,
            sequenceNumber: annotation.sequenceNumber,
            fontSize: Double(fontSize),
            fontFamily: annotation.textFontFamily,
            isBold: annotation.textBold,
            hasBackground: annotation.textHasBackground,
            colorHex: annotation.color.hex,
            width: Double(textRect.width),
            height: Double(textRect.height)
        )
        if let cached = textImageCache[key] {
            return cached
        }
        if textImageCache.count >= 128 {
            textImageCache.removeAll(keepingCapacity: true)
        }
        let img = builder()
        textImageCache[key] = img
        return img
    }
}

private struct ScreenshotAnnotationLayerView: View {
    let annotations: [ScreenshotAnnotation]
    let textDraftAnnotationID: UUID?
    let selectedAnnotationID: UUID?
    let annotationSelectionFeedbackID: UUID?
    let isDraggingMove: Bool
    let isScopedRestoreSource: Bool
    let mosaicPreview: NSImage?
    let blurPreview: NSImage?
    let mosaicBlockSize: Double
    let restoreSource: NSImage
    let displayScale: CGFloat
    let selection: ScreenshotRect
    let origin: CGPoint
    let screenHeight: Double
    let canvasSize: CGSize
    let cornerRadius: CGFloat
    @ObservedObject var interactionState: ScreenshotAnnotationInteractionState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectionPulseOpacity: Double = 1
    @StateObject private var cache = ScreenshotAnnotationRenderCache()

    var body: some View {
        let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
        let committed = annotations.filter { $0.id != textDraftAnnotationID }
        let draft = interactionState.draftAnnotation
        let hoveredID: UUID? = {
            if case let .annotation(id) = interactionState.hoverTarget { return id }
            return nil
        }()
        let isPulsing = selectedAnnotationID != nil && selectionPulseOpacity < 0.999
        let hasActiveHover = hoveredID != nil && hoveredID != selectedAnnotationID
        let draftUsesPixelOverlay = draft?.kind == .mosaic || draft?.kind == .blur
        let committedContainsHighlighter = committed.contains { $0.kind == .highlighter }
        let usesMosaicOrRestore = committed.contains { $0.kind == .mosaic || $0.kind == .blur || $0.kind == .eraser }
        let shouldBake = !isPulsing
            && !hasActiveHover
            && !draftUsesPixelOverlay
            && !committedContainsHighlighter
            && (committed.count >= 12 || (usesMosaicOrRestore && committed.count >= 4))
        let _ = committed.isEmpty ? cache.invalidateBakedImage() : ()
        let bakeKey = ScreenshotAnnotationRenderCache.BakeKey(
            annotations: committed,
            localSize: local.size,
            localOriginIfSpatialSourcesUsed: (usesMosaicOrRestore && !isScopedRestoreSource) ? local.origin : nil,
            canvasSize: canvasSize,
            cornerRadius: cornerRadius,
            mosaicBlockSize: committed.contains(where: { $0.kind == .mosaic || $0.kind == .blur }) ? mosaicBlockSize : nil,
            mosaicPreviewID: committed.contains(where: { $0.kind == .mosaic }) ? mosaicPreview.map(ObjectIdentifier.init) : nil,
            blurPreviewID: committed.contains(where: { $0.kind == .blur }) ? blurPreview.map(ObjectIdentifier.init) : nil,
            restoreSourceID: committed.contains(where: { $0.kind == .eraser }) ? ObjectIdentifier(restoreSource) : nil,
            isScopedRestoreSource: isScopedRestoreSource,
            scale: max(displayScale, 1)
        )

        let baked: (image: CGImage, scale: CGFloat)? = shouldBake
            ? cache.bakedCGImage(for: bakeKey, allowRebake: !isDraggingMove) {
                AnyView(
                    committedContentView(
                        annotations: committed,
                        local: local,
                        hoveredID: nil,
                        applySelectionPulse: false
                    )
                    .frame(width: max(local.width, 1), height: max(local.height, 1))
                )
            }
            : nil

        Group {
            if let baked {
                Canvas { context, _ in
                    let localBounds = CGRect(origin: .zero, size: local.size)
                    context.draw(
                        Image(decorative: baked.image, scale: baked.scale),
                        in: localBounds
                    )
                    if let draft, draft.kind != .highlighter {
                        drawDraftLayer(draft, local: local, context: &context)
                    } else if draft == nil,
                              !isDraggingMove,
                              let selectedID = selectedAnnotationID,
                              let selected = committed.first(where: { $0.id == selectedID }) {
                        drawSelectionOutline(for: selected, in: localBounds, context: &context)
                    }
                }
                .overlay {
                    if let draft, draft.kind == .highlighter {
                        Canvas { context, _ in
                            drawDraftLayer(draft, local: local, context: &context)
                        }
                        .blendMode(.multiply)
                        .allowsHitTesting(false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                let all = committed + (draft.map { [$0] } ?? [])
                committedContentView(
                    annotations: all,
                    local: local,
                    hoveredID: hoveredID,
                    applySelectionPulse: true
                )
            }
        }
        .frame(width: max(local.width, 1), height: max(local.height, 1))
        .overlay {
            if baked == nil, !isDraggingMove, draft == nil,
               let selectedID = selectedAnnotationID,
               let selected = committed.first(where: { $0.id == selectedID }) {
                Canvas { context, size in
                    drawSelectionOutline(
                        for: selected,
                        in: CGRect(origin: .zero, size: size),
                        context: &context
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .allowsHitTesting(false)
            }
        }
        .position(x: local.midX, y: local.midY)
        .allowsHitTesting(false)
        .task(id: annotationSelectionFeedbackID) {
            selectionPulseOpacity = 1
            guard annotationSelectionFeedbackID != nil else { return }
            withAnimation(PanelDesign.quickAnimation) {
                selectionPulseOpacity = reduceMotion ? 0.9 : 0.7
            }
            do {
                try await Task.sleep(for: .milliseconds(120))
            } catch {
                return
            }
            withAnimation(PanelDesign.quickAnimation) {
                selectionPulseOpacity = 1
            }
        }
        .onDisappear {
            cache.invalidateAll()
        }
    }

    @ViewBuilder
    private func committedContentView(
        annotations all: [ScreenshotAnnotation],
        local: CGRect,
        hoveredID: UUID?,
        applySelectionPulse: Bool
    ) -> some View {
        let segments = ScreenshotAnnotationLayering.segments(from: all)
        ZStack {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                if let mosaicPreview, !segment.mosaics.isEmpty {
                    maskedPixelOverlay(
                        segment.mosaics,
                        preview: mosaicPreview,
                        interpolation: .none,
                        canvasSize: canvasSize,
                        local: local
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
                if let blurPreview, !segment.blurs.isEmpty {
                    maskedPixelOverlay(
                        segment.blurs,
                        preview: blurPreview,
                        interpolation: .high,
                        canvasSize: canvasSize,
                        local: local
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }

                if !segment.highlighters.isEmpty {
                    Canvas { context, _ in
                        let localBounds = CGRect(origin: .zero, size: local.size)
                        if cornerRadius > 0 {
                            context.clip(to: Path(roundedRect: localBounds, cornerRadius: cornerRadius, style: .continuous))
                        }
                        for annotation in segment.highlighters {
                            let selected = annotation.id == selectedAnnotationID
                            let needsPulseLayer = applySelectionPulse && selected && selectionPulseOpacity < 0.999
                            let isCacheable = annotation.id != interactionState.draftAnnotation?.id
                            if needsPulseLayer {
                                context.drawLayer { layerCtx in
                                    layerCtx.opacity = selectionPulseOpacity
                                    drawAnnotation(
                                        annotation,
                                        in: localBounds,
                                        context: &layerCtx,
                                        highlighted: !selected && annotation.id == hoveredID,
                                        isCacheable: isCacheable
                                    )
                                }
                            } else {
                                drawAnnotation(
                                    annotation,
                                    in: localBounds,
                                    context: &context,
                                    highlighted: !selected && annotation.id == hoveredID,
                                    isCacheable: isCacheable
                                )
                            }
                        }
                    }
                    .blendMode(.multiply)
                }

                Canvas { context, _ in
                    let localBounds = CGRect(origin: .zero, size: local.size)
                    if cornerRadius > 0 {
                        context.clip(to: Path(roundedRect: localBounds, cornerRadius: cornerRadius, style: .continuous))
                    }

                    for annotation in (segment.mosaics + segment.blurs) {
                        let selected = annotation.id == selectedAnnotationID
                        let highlighted = !selected && annotation.id == hoveredID
                        if selected || highlighted {
                            let bounds = CGRect(
                                x: min(annotation.startX, annotation.endX) * local.width,
                                y: min(annotation.startY, annotation.endY) * local.height,
                                width: abs(annotation.endX - annotation.startX) * local.width,
                                height: abs(annotation.endY - annotation.startY) * local.height
                            )
                            if highlighted {
                                context.stroke(Path(bounds), with: .color(PanelDesign.accent), lineWidth: 2)
                            }
                            if selected && applySelectionPulse {
                                context.fill(
                                    Path(bounds),
                                    with: .color(.white.opacity(0.3 * (1 - selectionPulseOpacity)))
                                )
                            }
                        }
                    }

                    for annotation in segment.foregrounds {
                        let selected = annotation.id == selectedAnnotationID
                        let needsPulseLayer = applySelectionPulse && selected && selectionPulseOpacity < 0.999
                        let isCacheable = annotation.id != interactionState.draftAnnotation?.id
                        if needsPulseLayer {
                            context.drawLayer { layerCtx in
                                layerCtx.opacity = selectionPulseOpacity
                                drawAnnotation(
                                    annotation,
                                    in: localBounds,
                                    context: &layerCtx,
                                    highlighted: !selected && annotation.id == hoveredID,
                                    isCacheable: isCacheable
                                )
                            }
                        } else {
                            drawAnnotation(
                                annotation,
                                in: localBounds,
                                context: &context,
                                highlighted: !selected && annotation.id == hoveredID,
                                isCacheable: isCacheable
                            )
                        }
                    }

                    if let restoreMask = segment.restoreMask {
                        drawRestoreMask(
                            restoreMask,
                            restoreSource: restoreSource,
                            local: local,
                            canvasSize: canvasSize,
                            context: &context
                        )
                    }
                }
            }
        }
    }

    private func drawDraftLayer(
        _ draft: ScreenshotAnnotation,
        local: CGRect,
        context: inout GraphicsContext
    ) {
        let localBounds = CGRect(origin: .zero, size: local.size)
        if draft.kind == .mosaic, let mosaicPreview {
            let minX = min(draft.startX, draft.endX) * local.width
            let maxX = max(draft.startX, draft.endX) * local.width
            let minY = min(draft.startY, draft.endY) * local.height
            let maxY = max(draft.startY, draft.endY) * local.height
            let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            if rect.width > 0, rect.height > 0 {
                context.drawLayer { layerCtx in
                    layerCtx.clip(to: Path(rect))
                    let imageRect = isScopedRestoreSource
                        ? CGRect(origin: .zero, size: local.size)
                        : CGRect(x: -local.minX, y: -local.minY, width: canvasSize.width, height: canvasSize.height)
                    layerCtx.draw(Image(nsImage: mosaicPreview), in: imageRect)
                }
            }
            return
        }
        if draft.kind == .blur, let blurPreview {
            let minX = min(draft.startX, draft.endX) * local.width
            let maxX = max(draft.startX, draft.endX) * local.width
            let minY = min(draft.startY, draft.endY) * local.height
            let maxY = max(draft.startY, draft.endY) * local.height
            let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            if rect.width > 0, rect.height > 0 {
                context.drawLayer { layerCtx in
                    layerCtx.clip(to: Path(rect))
                    let imageRect = isScopedRestoreSource
                        ? CGRect(origin: .zero, size: local.size)
                        : CGRect(x: -local.minX, y: -local.minY, width: canvasSize.width, height: canvasSize.height)
                    layerCtx.draw(Image(nsImage: blurPreview), in: imageRect)
                }
            }
            return
        }
        if draft.kind == .eraser {
            drawRestoreMask(
                draft,
                restoreSource: restoreSource,
                local: local,
                canvasSize: canvasSize,
                context: &context
            )
            return
        }
        drawAnnotation(
            draft,
            in: localBounds,
            context: &context,
            highlighted: false,
            isCacheable: false
        )
    }

    @ViewBuilder
    private func maskedPixelOverlay(
        _ annotations: [ScreenshotAnnotation],
        preview: NSImage,
        interpolation: Image.Interpolation,
        canvasSize: CGSize,
        local: CGRect
    ) -> some View {
        if !annotations.isEmpty {
            Image(nsImage: preview)
                .resizable()
                .interpolation(interpolation)
                .frame(
                    width: isScopedRestoreSource ? local.width : canvasSize.width,
                    height: isScopedRestoreSource ? local.height : canvasSize.height
                )
                .position(
                    x: isScopedRestoreSource ? local.width / 2 : (canvasSize.width / 2 - local.minX),
                    y: isScopedRestoreSource ? local.height / 2 : (canvasSize.height / 2 - local.minY)
                )
                .mask(
                    Canvas { context, _ in
                        for annotation in annotations {
                            let start = CGPoint(
                                x: annotation.startX * local.width,
                                y: annotation.startY * local.height
                            )
                            let end = CGPoint(
                                x: annotation.endX * local.width,
                                y: annotation.endY * local.height
                            )
                            let rect = CGRect(
                                x: min(start.x, end.x),
                                y: min(start.y, end.y),
                                width: abs(end.x - start.x),
                                height: abs(end.y - start.y)
                            )
                            context.fill(Path(rect), with: .color(.white))
                        }
                    }
                )
                .allowsHitTesting(false)
        }
    }

    private func drawRestoreMask(
        _ annotation: ScreenshotAnnotation,
        restoreSource: NSImage,
        local: CGRect,
        canvasSize: CGSize,
        context: inout GraphicsContext
    ) {
        guard !annotation.points.isEmpty else { return }
        let shorter = min(local.width, local.height)
        let lineWidth = max(1, annotation.lineWidthNormalized * shorter)
        let clipPath = cache.cachedStrokePath(
            for: annotation,
            in: local,
            geometryWidth: lineWidth,
            isCacheable: annotation.id != interactionState.draftAnnotation?.id
        ) {
            let localPoints = annotation.points.map {
                ScreenshotPoint(x: $0.x * local.width, y: $0.y * local.height)
            }
            let first = localPoints[0]
            if localPoints.count == 1 {
                let r = lineWidth / 2
                return Path(ellipseIn: CGRect(x: first.x - r, y: first.y - r, width: lineWidth, height: lineWidth))
            }
            let points = ScreenshotPenGeometry.strokePoints(localPoints, lineWidth: Double(lineWidth))
            var rawPath = Path()
            rawPath.addLines(points.map { CGPoint(x: $0.x, y: $0.y) })
            return rawPath.strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        context.drawLayer { layerCtx in
            layerCtx.clip(to: clipPath)
            let imageRect = isScopedRestoreSource
                ? CGRect(origin: .zero, size: local.size)
                : CGRect(x: -local.minX, y: -local.minY, width: canvasSize.width, height: canvasSize.height)
            layerCtx.draw(Image(nsImage: restoreSource), in: imageRect)
        }
    }

    private func drawAnnotation(
        _ annotation: ScreenshotAnnotation,
        in local: CGRect,
        context: inout GraphicsContext,
        highlighted: Bool,
        isCacheable: Bool
    ) {
        let start = CGPoint(
            x: annotation.startX * local.width,
            y: annotation.startY * local.height
        )
        let end = CGPoint(
            x: annotation.endX * local.width,
            y: annotation.endY * local.height
        )
        let shorter = min(local.width, local.height)
        let lineWidth = max(1, annotation.lineWidthNormalized * shorter)
        let rgb = annotation.color.rgb
        let base = Color(red: rgb.r, green: rgb.g, blue: rgb.b)
        let color = highlighted ? base.opacity(0.92) : base
        let drawWidth = highlighted ? lineWidth + 1.0 : lineWidth

        if annotation.kind == .mosaic || annotation.kind == .blur {
            if highlighted {
                let rect = CGRect(
                    x: min(start.x, end.x),
                    y: min(start.y, end.y),
                    width: abs(end.x - start.x),
                    height: abs(end.y - start.y)
                )
                context.stroke(Path(rect), with: .color(PanelDesign.accent), lineWidth: 2)
            }
            return
        }

        // 高亮只加粗笔画；波形、虚线间隔、平滑都按原始线宽计算，悬停时形状不变。
        if annotation.kind == .pen {
            strokePen(
                annotation,
                in: local,
                lineWidth: drawWidth,
                geometryWidth: lineWidth,
                color: color,
                context: &context,
                isCacheable: isCacheable
            )
            return
        }

        strokeAnnotation(
            annotation,
            in: local,
            start: start,
            end: end,
            shorter: shorter,
            lineWidth: drawWidth,
            geometryWidth: lineWidth,
            color: color,
            context: &context,
            isCacheable: isCacheable
        )
        let badgeAnchor: CGPoint = {
            if annotation.kind == .rectangle || annotation.kind == .ellipse {
                return CGPoint(x: min(start.x, end.x), y: min(start.y, end.y))
            }
            return start
        }()
        drawSequenceBadge(
            annotation,
            anchor: badgeAnchor,
            in: local,
            shorter: shorter,
            lineWidth: lineWidth,
            color: color,
            context: &context
        )
    }

    private func drawSelectionOutline(
        for annotation: ScreenshotAnnotation,
        in local: CGRect,
        context: inout GraphicsContext
    ) {
        let shorter = min(local.width, local.height)
        let lineWidth = max(1, annotation.lineWidthNormalized * shorter)
        let outlineRect: CGRect
        if annotation.kind == .stepStamp {
            let center = CGPoint(x: annotation.startX * local.width, y: annotation.startY * local.height)
            let stamp = ScreenshotStepStampGeometry.layout(
                centerX: Double(center.x),
                centerY: Double(center.y),
                diameter: Double(lineWidth),
                pointsToPixels: 1
            )
            outlineRect = CGRect(
                x: stamp.centerX - stamp.radius - 4,
                y: stamp.centerY - stamp.radius - 4,
                width: (stamp.radius + 4) * 2,
                height: (stamp.radius + 4) * 2
            )
        } else {
            let minX = min(annotation.startX, annotation.endX) * local.width
            let maxX = max(annotation.startX, annotation.endX) * local.width
            let minY = min(annotation.startY, annotation.endY) * local.height
            let maxY = max(annotation.startY, annotation.endY) * local.height
            let pad: CGFloat = annotation.kind == .mosaic || annotation.kind == .blur || annotation.kind == .text
                ? 4
                : max(4, lineWidth * 0.5 + 3)
            outlineRect = CGRect(
                x: minX - pad,
                y: minY - pad,
                width: max(8, (maxX - minX) + pad * 2),
                height: max(8, (maxY - minY) + pad * 2)
            )
        }
        context.stroke(
            Path(roundedRect: outlineRect, cornerRadius: 4, style: .continuous),
            with: .color(Color.accentColor.opacity(0.85)),
            style: StrokeStyle(lineWidth: 1, dash: [4, 3])
        )
    }

    /// 矩形、椭圆、直线、箭头的序号徽标，画在规范化左上起点上方；与导出共用同一套几何。
    private func drawSequenceBadge(
        _ annotation: ScreenshotAnnotation,
        anchor: CGPoint,
        in local: CGRect,
        shorter: CGFloat,
        lineWidth: CGFloat,
        color: Color,
        context: inout GraphicsContext
    ) {
        guard annotation.kind.drawsSequenceBadge, let number = annotation.sequenceNumber else { return }
        let badge = ScreenshotSequenceBadgeGeometry.layout(
            startX: Double(anchor.x),
            startY: Double(anchor.y),
            selectionShortSide: Double(shorter),
            lineWidth: Double(lineWidth),
            topEdge: 0,
            yAxisUp: false,
            pointsToPixels: 1,
            minX: 0,
            maxX: Double(local.width)
        )
        let circle = CGRect(
            x: badge.centerX - badge.radius,
            y: badge.centerY - badge.radius,
            width: badge.radius * 2,
            height: badge.radius * 2
        )
        context.fill(Path(ellipseIn: circle), with: .color(color))
        let label = context.resolve(
            Text("\(number)")
                .font(.system(size: badge.fontSize, weight: .bold).monospacedDigit())
                .foregroundStyle(
                    ScreenshotSequenceBadgeGeometry.usesDarkLabel(on: annotation.color) ? Color.black : Color.white
                )
        )
        context.draw(label, at: CGPoint(x: badge.centerX, y: badge.centerY), anchor: .center)
    }

    /// 画笔笔迹：点先换算到本地坐标，再按线型生成折线。
    private func strokePen(
        _ annotation: ScreenshotAnnotation,
        in local: CGRect,
        lineWidth: CGFloat,
        geometryWidth: CGFloat,
        color: Color,
        context: inout GraphicsContext,
        isCacheable: Bool
    ) {
        guard !annotation.points.isEmpty else { return }
        let path = cache.cachedStrokePath(
            for: annotation,
            in: local,
            geometryWidth: geometryWidth,
            isCacheable: isCacheable
        ) {
            let localPoints = annotation.points.map {
                ScreenshotPoint(x: $0.x * local.width, y: $0.y * local.height)
            }
            let first = localPoints[0]
            var built = Path()
            if localPoints.count == 1 {
                // 只有一个点时画一个圆点，按下的瞬间就有反馈。
                built.move(to: CGPoint(x: first.x, y: first.y))
                built.addLine(to: CGPoint(x: first.x, y: first.y))
            } else {
                let points = annotation.lineStyle == .wavy
                    ? ScreenshotPenGeometry.wavePoints(localPoints, lineWidth: Double(geometryWidth))
                    : ScreenshotPenGeometry.strokePoints(localPoints, lineWidth: Double(geometryWidth))
                built.addLines(points.map { CGPoint(x: $0.x, y: $0.y) })
            }
            return built
        }
        let dash = annotation.lineStyle == .dashed
            ? ScreenshotLineGeometry.dashPattern(lineWidth: Double(geometryWidth)).map { CGFloat($0) }
            : []
        context.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: dash)
        )
    }

    private func strokeAnnotation(
        _ annotation: ScreenshotAnnotation,
        in local: CGRect,
        start: CGPoint,
        end: CGPoint,
        shorter: CGFloat,
        lineWidth: CGFloat,
        geometryWidth: CGFloat,
        color: Color,
        context: inout GraphicsContext,
        isCacheable: Bool
    ) {
        switch annotation.kind {
        case .mosaic, .blur, .pen, .eraser:
            break

        case .line:
            var path = Path()
            switch annotation.lineStyle {
            case .solid, .dashed:
                path.move(to: start)
                path.addLine(to: end)
            case .wavy:
                let points = ScreenshotLineGeometry.wavePoints(
                    startX: Double(start.x),
                    startY: Double(start.y),
                    endX: Double(end.x),
                    endY: Double(end.y),
                    lineWidth: Double(geometryWidth)
                )
                path.addLines(points.map { CGPoint(x: $0.x, y: $0.y) })
            }
            let dash = annotation.lineStyle == .dashed
                ? ScreenshotLineGeometry.dashPattern(lineWidth: Double(geometryWidth)).map { CGFloat($0) }
                : []
            context.stroke(
                path,
                with: .color(color),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: dash)
            )

        case .rectangle:
            let rect = CGRect(
                x: min(start.x, end.x),
                y: min(start.y, end.y),
                width: abs(end.x - start.x),
                height: abs(end.y - start.y)
            )
            let radius = annotation.rectangleCornerRadius(
                selectionShortSide: Double(shorter),
                rectWidth: Double(rect.width),
                rectHeight: Double(rect.height)
            )
            let path = radius > 0
                ? Path(roundedRect: rect, cornerRadius: CGFloat(radius), style: .circular)
                : Path(rect)
            context.stroke(path, with: .color(color), lineWidth: lineWidth)

        case .ellipse:
            let rect = CGRect(
                x: min(start.x, end.x),
                y: min(start.y, end.y),
                width: abs(end.x - start.x),
                height: abs(end.y - start.y)
            )
            let path: Path
            if annotation.lineStyle == .wavy {
                let cx = Double(rect.midX)
                let cy = Double(rect.midY)
                let rx = Double(rect.width) / 2
                let ry = Double(rect.height) / 2
                let count = 72
                let ovalPoints = (0...count).map { step -> ScreenshotPoint in
                    let angle = (Double(step) / Double(count)) * (2 * .pi)
                    return ScreenshotPoint(x: cx + rx * cos(angle), y: cy + ry * sin(angle))
                }
                let wave = ScreenshotPenGeometry.wavePoints(ovalPoints, lineWidth: Double(geometryWidth))
                var wavyPath = Path()
                wavyPath.addLines(wave.map { CGPoint(x: $0.x, y: $0.y) })
                wavyPath.closeSubpath()
                path = wavyPath
            } else {
                path = Path(ellipseIn: rect)
            }
            let dash = annotation.lineStyle == .dashed
                ? ScreenshotLineGeometry.dashPattern(lineWidth: Double(geometryWidth)).map { CGFloat($0) }
                : []
            context.stroke(
                path,
                with: .color(color),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: dash)
            )

        case .highlighter:
            let opacity = annotation.highlighterOpacity
            context.drawLayer { layerCtx in
                layerCtx.opacity = opacity
                if annotation.highlighterStyle == .rectangle {
                    let rect = CGRect(
                        x: min(start.x, end.x),
                        y: min(start.y, end.y),
                        width: abs(end.x - start.x),
                        height: abs(end.y - start.y)
                    )
                    layerCtx.fill(Path(rect), with: .color(color))
                } else {
                    guard !annotation.points.isEmpty else { return }
                    let path = cache.cachedStrokePath(
                        for: annotation,
                        in: local,
                        geometryWidth: geometryWidth,
                        isCacheable: isCacheable
                    ) {
                        let localPoints = annotation.points.map {
                            ScreenshotPoint(x: $0.x * local.width, y: $0.y * local.height)
                        }
                        let first = localPoints[0]
                        var built = Path()
                        if localPoints.count == 1 {
                            built.move(to: CGPoint(x: first.x, y: first.y))
                            built.addLine(to: CGPoint(x: first.x, y: first.y))
                        } else {
                            let points = ScreenshotPenGeometry.strokePoints(localPoints, lineWidth: Double(geometryWidth))
                            built.addLines(points.map { CGPoint(x: $0.x, y: $0.y) })
                        }
                        return built
                    }
                    layerCtx.stroke(
                        path,
                        with: .color(color),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                    )
                }
            }

        case .stepStamp:
            let stamp = ScreenshotStepStampGeometry.layout(
                centerX: Double(start.x),
                centerY: Double(start.y),
                diameter: Double(geometryWidth),
                pointsToPixels: 1
            )
            let circle = CGRect(
                x: stamp.centerX - stamp.radius,
                y: stamp.centerY - stamp.radius,
                width: stamp.radius * 2,
                height: stamp.radius * 2
            )
            let usesDark = ScreenshotSequenceBadgeGeometry.usesDarkLabel(on: annotation.color)
            let ringColor = usesDark ? Color.black.opacity(0.45) : Color.white.opacity(0.92)
            let ringRect = circle.insetBy(dx: -stamp.ringWidth / 2, dy: -stamp.ringWidth / 2)
            context.stroke(Path(ellipseIn: ringRect), with: .color(ringColor), lineWidth: stamp.ringWidth)
            context.fill(Path(ellipseIn: circle), with: .color(color))
            let label = context.resolve(
                Text("\(annotation.sequenceNumber ?? 1)")
                    .font(.system(size: stamp.fontSize, weight: .bold).monospacedDigit())
                    .foregroundStyle(usesDark ? Color.black : Color.white)
            )
            context.draw(label, at: CGPoint(x: stamp.centerX, y: stamp.centerY), anchor: .center)

        case .arrow:
            let headLength = max(10, geometryWidth * 3.6)
            let control = ScreenshotCurvedArrowGeometry.controlPoint(
                startX: Double(start.x),
                startY: Double(start.y),
                endX: Double(end.x),
                endY: Double(end.y),
                curvature: annotation.curvature
            )
            let isCurved = annotation.curvature != 0
            // 弧形箭头的箭头头部沿终点切线（控制点 → 终点）方向。
            if let arrow = ScreenshotArrowGeometry.layout(
                startX: isCurved ? control.x : Double(start.x),
                startY: isCurved ? control.y : Double(start.y),
                endX: Double(end.x),
                endY: Double(end.y),
                headLength: headLength
            ) {
                var shaft = Path()
                shaft.move(to: start)
                let shaftEnd = CGPoint(x: arrow.shaftEnd.x, y: arrow.shaftEnd.y)
                if isCurved {
                    shaft.addQuadCurve(to: shaftEnd, control: CGPoint(x: control.x, y: control.y))
                } else {
                    shaft.addLine(to: shaftEnd)
                }
                context.stroke(
                    shaft,
                    with: .color(color),
                    style: StrokeStyle(
                        lineWidth: lineWidth,
                        lineCap: isCurved ? .round : .butt,
                        lineJoin: .miter
                    )
                )

                var headPath = Path()
                headPath.move(to: CGPoint(x: arrow.tip.x, y: arrow.tip.y))
                headPath.addLine(to: CGPoint(x: arrow.left.x, y: arrow.left.y))
                headPath.addLine(to: CGPoint(x: arrow.right.x, y: arrow.right.y))
                headPath.closeSubpath()
                context.fill(headPath, with: .color(color))
            }

        case .text:
            let fontSize = max(10, annotation.lineWidthNormalized * shorter)
            let textRect = CGRect(x: start.x, y: start.y, width: max(1, end.x - start.x), height: max(1, end.y - start.y))
            if annotation.textHasBackground {
                let bgRect = textRect.insetBy(dx: -6, dy: -3)
                let bgColor = ScreenshotSequenceBadgeGeometry.usesDarkLabel(on: annotation.color)
                    ? Color(red: 0.10, green: 0.11, blue: 0.14).opacity(0.84)
                    : Color.white.opacity(0.90)
                context.fill(
                    Path(roundedRect: bgRect, cornerRadius: max(5, fontSize * 0.25), style: .continuous),
                    with: .color(bgColor)
                )
            }
            let image = cache.cachedTextImage(
                for: annotation,
                textRect: textRect,
                fontSize: fontSize,
                isCacheable: isCacheable
            ) {
                let rgb = annotation.color.rgb
                let attributed = ScreenshotTextLayout.attributedText(
                    annotation.text,
                    sequenceNumber: annotation.sequenceNumber,
                    fontSize: fontSize,
                    fontFamily: annotation.textFontFamily,
                    isBold: annotation.textBold,
                    color: NSColor(calibratedRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
                )
                return NSImage(size: textRect.size, flipped: true) { bounds in
                    attributed.draw(with: bounds, options: ScreenshotTextLayout.drawingOptions)
                    return true
                }
            }
            context.draw(
                Image(nsImage: image),
                in: textRect
            )
        }
    }
}

private struct ScreenshotOverlayBackgroundImageView: View, Equatable {
    let image: NSImage
    let size: CGSize
    let snapshotRevision: UInt64
    let isLongImageSession: Bool
    let isEditingPin: Bool
    let editingBasePreviewImage: NSImage?
    let screenPreviewImage: NSImage?
    let selectionLocalRect: CGRect?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.snapshotRevision == rhs.snapshotRevision,
              lhs.size == rhs.size,
              lhs.isLongImageSession == rhs.isLongImageSession,
              lhs.isEditingPin == rhs.isEditingPin,
              lhs.image === rhs.image else {
            return false
        }
        if lhs.isEditingPin || lhs.isLongImageSession {
            return lhs.selectionLocalRect == rhs.selectionLocalRect
                && lhs.editingBasePreviewImage === rhs.editingBasePreviewImage
                && lhs.screenPreviewImage === rhs.screenPreviewImage
        }
        return true
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isEditingPin, let local = selectionLocalRect {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                if let editPreview = editingBasePreviewImage {
                    Image(nsImage: editPreview)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: max(local.width, 1), height: max(local.height, 1))
                        .position(x: local.midX, y: local.midY)
                }
            } else if isLongImageSession, let local = selectionLocalRect {
                Color.black
                    .frame(width: size.width, height: size.height)
                Image(nsImage: screenPreviewImage ?? image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: max(local.width, 1), height: max(local.height, 1))
                    .position(x: local.midX, y: local.midY)
            } else {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
            }
        }
    }
}

struct ScreenshotOverlayView: View {
    @ObservedObject var controller: ScreenshotCaptureController
    let displayID: CGDirectDisplayID
    let displayFrame: CGRect
    let previewImage: NSImage
    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var measuredToolsRowWidth: CGFloat = 0
    @State private var measuredOptionsRowWidth: CGFloat = 0
    @State private var measuredToolbarHeight: CGFloat = 44
    @State private var toolbarDragStartCenter: CGPoint?
    @StateObject private var tooltipState = ScreenshotToolbarTooltipState()

    var body: some View {
        let _ = themeController.revision
        let _ = controller.displaySnapshotRevision
        GeometryReader { geo in
            let origin = CGPoint(x: displayFrame.minX, y: displayFrame.minY)
            let screenHeight = Double(displayFrame.height)
            let style = controller.exportStyle
            let activeToolbarLayout: (width: CGFloat, placement: ScreenshotToolbarPlacement.Result)? = {
                guard controller.phase == .annotating,
                      let selection = controller.selection,
                      controller.shouldRenderToolbar(on: displayID) else {
                    return nil
                }
                return toolbarLayout(
                    in: geo.size,
                    selection: selection,
                    origin: origin,
                    screenHeight: screenHeight
                )
            }()
            ZStack(alignment: .topLeading) {
                EquatableView(
                    content: ScreenshotOverlayBackgroundImageView(
                        image: controller.previewImage(for: displayID) ?? previewImage,
                        size: geo.size,
                        snapshotRevision: controller.displaySnapshotRevision,
                        isLongImageSession: controller.isLongImageSession,
                        isEditingPin: controller.isEditingPin,
                        editingBasePreviewImage: controller.editingBasePreviewImage,
                        screenPreviewImage: controller.screenPreviewImage,
                        selectionLocalRect: controller.selection.map {
                            ScreenshotOverlayGeometry.localRect($0, origin: origin, screenHeight: screenHeight)
                        }
                    )
                )

                ScreenshotBackdropOverlayView(
                    phase: controller.phase,
                    selection: controller.selection,
                    hoverState: controller.hoverState,
                    selectionDragState: controller.selectionDragState,
                    displayID: displayID,
                    showsHintOnDisplay: { rect in
                        controller.shouldRenderHoverHint(on: displayID, rect: rect)
                    },
                    size: geo.size,
                    origin: origin,
                    screenHeight: screenHeight,
                    style: style
                )

                ScreenshotSelectionChromeView(
                    phase: controller.phase,
                    selection: controller.selection,
                    selectionDragState: controller.selectionDragState,
                    interactionState: controller.annotationInteractionState,
                    isLongImageSession: controller.isLongImageSession,
                    isEditingPin: controller.isEditingPin,
                    origin: origin,
                    screenHeight: screenHeight,
                    canvas: geo.size,
                    style: style,
                    toolbarFrame: activeToolbarLayout.map { layout in
                        CGRect(
                            x: layout.placement.frame.x,
                            y: layout.placement.frame.y,
                            width: layout.placement.frame.width,
                            height: layout.placement.frame.height
                        )
                    }
                )

                if controller.phase == .annotating, let selection = controller.selection {
                    let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
                    let restoreSource = controller.isEditingPin
                        ? (controller.editingBasePreviewImage ?? previewImage)
                        : (controller.previewImage(for: displayID) ?? previewImage)
                    ScreenshotAnnotationLayerView(
                        annotations: controller.annotations,
                        textDraftAnnotationID: controller.textDraft?.annotationID,
                        selectedAnnotationID: controller.selectedAnnotationID,
                        annotationSelectionFeedbackID: controller.annotationSelectionFeedbackID,
                        isDraggingMove: controller.isDraggingMove,
                        isScopedRestoreSource: controller.isLongImageSession || controller.isEditingPin,
                        mosaicPreview: controller.mosaicPreviewImage(for: displayID),
                        blurPreview: controller.blurPreviewImage(for: displayID),
                        mosaicBlockSize: controller.mosaicBlockSize,
                        restoreSource: restoreSource,
                        displayScale: displayScale,
                        selection: selection,
                        origin: origin,
                        screenHeight: screenHeight,
                        canvasSize: geo.size,
                        cornerRadius: ScreenshotOverlayGeometry.previewCornerRadius(style: style, content: local),
                        interactionState: controller.annotationInteractionState
                    )
                    if controller.isOCRPresented,
                       let result = controller.ocrResult,
                       result.analysis != nil {
                        liveTextOverlay(
                            result,
                            selection: selection,
                            origin: origin,
                            screenHeight: screenHeight
                        )
                    }
                    if controller.shouldRenderToolbar(on: displayID) {
                        ScreenshotSelectionMoveBadgeView(
                            interactionState: controller.annotationInteractionState,
                            selection: selection,
                            origin: origin,
                            screenHeight: screenHeight
                        )
                    }
                    if let draft = controller.textDraft {
                        textDraftField(
                            draft,
                            selection: selection,
                            origin: origin,
                            screenHeight: screenHeight
                        )
                    }
                    if let activeToolbarLayout {
                        toolbar(
                            in: geo.size,
                            layout: activeToolbarLayout,
                            origin: origin,
                            screenHeight: screenHeight
                        )
                        if let tooltipID = tooltipState.presentedID,
                           let buttonFrame = tooltipState.buttonFrames[tooltipID] {
                            ScreenshotToolbarTooltipView(
                                content: ScreenshotToolbarTooltipContent.content(
                                    for: tooltipID,
                                    isPickingColor: controller.isPickingColor,
                                    isOCRPresented: controller.isOCRPresented,
                                    isTranslationAvailable: controller.isTranslationAvailable,
                                    hotKeys: ScreenshotToolbarHotKeys(
                                        pin: controller.pinHotKeyDisplay,
                                        copy: controller.copyHotKeyDisplay,
                                        save: controller.saveHotKeyDisplay,
                                        longScreenshot: controller.longCaptureHotKeyDisplay,
                                        ocr: controller.ocrHotKeyDisplay,
                                        translate: controller.translateHotKeyDisplay,
                                        record: controller.recordHotKeyDisplay,
                                        colorPicker: controller.colorPickerHotKeyDisplay
                                    )
                                ),
                                buttonFrame: buttonFrame,
                                toolbarFrame: tooltipState.toolbarFrame,
                                canvasSize: geo.size
                            )
                        }
                        if controller.isOCRPresented {
                            ocrPopover(
                                in: geo.size,
                                selection: selection,
                                origin: origin,
                                screenHeight: screenHeight
                            )
                        }
                    }
                    if controller.isPickingColor,
                       controller.shouldRenderColorPickHUD(on: displayID) {
                        ScreenshotColorPickHUDView(
                            colorPickerState: controller.colorPickerState,
                            size: geo.size,
                            origin: origin,
                            screenHeight: screenHeight
                        )
                    }
                }

                // Recording HUD lives in a separate floating panel so the full-screen
                // overlay can be hidden and not block desktop interaction.

                if let message = controller.statusMessage,
                   controller.shouldRenderStatusMessage(on: displayID) {
                    Text(message)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .position(x: geo.size.width / 2, y: geo.size.height - 40)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(name: "screenshotOverlay")
            .contentShape(Rectangle())
            .transaction { $0.animation = nil }
        }
        .ignoresSafeArea()
        .transaction { $0.animation = nil }
        .onChange(of: controller.phase) { _, phase in
            tooltipState.dismissImmediately()
            if phase != .annotating {
                measuredToolsRowWidth = 0
                measuredOptionsRowWidth = 0
                controller.activeToolbarPopover = nil
            }
        }
        .onChange(of: controller.isDragging) { _, dragging in
            if dragging {
                tooltipState.dismissImmediately()
            }
        }
        .onChange(of: controller.showRecordPopover) { _, _ in
            tooltipState.dismissImmediately()
        }
        .onChange(of: controller.isOCRPresented) { _, _ in
            tooltipState.dismissImmediately()
        }
        .onChange(of: controller.isPickingColor) { _, _ in
            tooltipState.dismissImmediately()
        }
        .onDisappear {
            tooltipState.dismissImmediately()
            measuredToolsRowWidth = 0
            measuredOptionsRowWidth = 0
            measuredToolbarHeight = 44
            toolbarDragStartCenter = nil
            controller.activeToolbarPopover = nil
            controller.hoverState.reset()
        }
    }

    private func liveTextOverlay(
        _ result: ScreenshotOCRResult,
        selection: ScreenshotRect,
        origin: CGPoint,
        screenHeight: Double
    ) -> some View {
        let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
        return Group {
            if let analysis = result.analysis {
                ScreenshotLiveTextOverlay(
                    analysis: analysis,
                    translationAvailable: controller.isTranslationAvailable,
                    translationEnabled: !controller.isTranslationInProgress,
                    onCopySelection: controller.copyOCRSelection,
                    onTranslateSelection: controller.requestSelectionTranslation
                )
                .frame(width: max(local.width, 1), height: max(local.height, 1))
                .position(x: local.midX, y: local.midY)
                .zIndex(60)
            }
        }
    }

    private func textDraftField(
        _ draft: ScreenshotCaptureController.TextDraft,
        selection: ScreenshotRect,
        origin: CGPoint,
        screenHeight: Double
    ) -> some View {
        let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
        let fontSize = CGFloat(ScreenshotStyle.textFontPoints(from: draft.fontSizeNormalized))
        let textFrame = ScreenshotTextLayout.frame(
            text: draft.text,
            sequenceNumber: draft.sequenceNumber,
            fontSize: fontSize,
            fontFamily: draft.fontFamily,
            isBold: draft.isBold,
            anchor: CGPoint(x: draft.anchorX * local.width, y: draft.anchorY * local.height),
            selectionSize: local.size,
            isEditing: true
        )
        let prefix = draft.sequenceNumber.map(ScreenshotAnnotation.sequenceLabel(for:))
        let fieldSize = CGSize(
            width: textFrame.width + ScreenshotTextLayout.horizontalPadding * 2,
            height: min(textFrame.height + ScreenshotTextLayout.verticalPadding * 2, local.height)
        )
        return ScreenshotTextDraftField(
            text: Binding(
                get: { controller.textDraft?.text ?? "" },
                set: { controller.updateTextDraft($0) }
            ),
            prefix: prefix,
            fontSize: fontSize,
            fontFamily: draft.fontFamily,
            isBold: draft.isBold,
            hasBackground: draft.hasBackground,
            color: draft.color,
            availableHeight: fieldSize.height
        )
        .id(draft.id)
        .frame(width: fieldSize.width, height: fieldSize.height, alignment: .leading)
        .position(
            x: textFrame.minX - ScreenshotTextLayout.horizontalPadding + fieldSize.width / 2,
            y: textFrame.minY - ScreenshotTextLayout.verticalPadding + fieldSize.height / 2
        )
        .frame(width: local.width, height: local.height, alignment: .topLeading)
        .clipped()
        .position(x: local.midX, y: local.midY)
        .colorScheme(PanelTheme.preferredColorScheme)
        .zIndex(50)
    }

    private func toolbarLayout(
        in size: CGSize,
        selection: ScreenshotRect,
        origin: CGPoint,
        screenHeight: Double
    ) -> (width: CGFloat, placement: ScreenshotToolbarPlacement.Result) {
        let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
        let pad = ScreenshotOverlayGeometry.previewPadding(style: controller.exportStyle)
        let baseMinimumWidth: CGFloat = ScreenshotToolbarLayout.minimumWidth
        let showSubbar = controller.isAnnotationToolArmed && controller.isAnnotationSubbarVisible
        let optionsWidth = showSubbar && measuredOptionsRowWidth > 0
            ? ceil(measuredOptionsRowWidth) + 24
            : 0
        let contentWidth = max(
            measuredToolsRowWidth > 0 ? ceil(measuredToolsRowWidth) + 24 : 0,
            optionsWidth
        )
        let toolbarWidth = CGFloat(
            ScreenshotToolbarPlacement.fitWidth(
                contentWidth: Double(contentWidth),
                minimumWidth: Double(baseMinimumWidth),
                screenWidth: Double(size.width)
            )
        )
        let placement = ScreenshotToolbarPlacement.resolve(
            selection: ScreenshotRect(
                x: Double(local.minX),
                y: Double(local.minY),
                width: Double(local.width),
                height: Double(local.height)
            ),
            previewPadding: Double(pad),
            toolbarWidth: Double(toolbarWidth),
            toolbarHeight: Double(measuredToolbarHeight),
            canvasWidth: Double(size.width),
            canvasHeight: Double(size.height),
            manualCenter: controller.toolbarManualCenter.map { (Double($0.x), Double($0.y)) }
        )
        return (toolbarWidth, placement)
    }

    private func toolbarDragGesture(
        currentCenter: CGPoint,
        toolbarSize: CGSize,
        canvasSize: CGSize
    ) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("screenshotOverlay"))
            .onChanged { value in
                if toolbarDragStartCenter == nil {
                    toolbarDragStartCenter = currentCenter
                }
                tooltipState.dismissImmediately()
                controller.setToolbarDragging(true)
                let start = toolbarDragStartCenter ?? currentCenter
                let clamped = ScreenshotToolbarPlacement.clampCenter(
                    x: Double(start.x + value.translation.width),
                    y: Double(start.y + value.translation.height),
                    toolbarWidth: Double(toolbarSize.width),
                    toolbarHeight: Double(toolbarSize.height),
                    canvasWidth: Double(canvasSize.width),
                    canvasHeight: Double(canvasSize.height)
                )
                controller.setToolbarManualCenter(CGPoint(x: clamped.x, y: clamped.y))
            }
            .onEnded { _ in
                toolbarDragStartCenter = nil
                controller.setToolbarDragging(false)
            }
    }

    private func toolbar(
        in size: CGSize,
        layout: (width: CGFloat, placement: ScreenshotToolbarPlacement.Result),
        origin: CGPoint,
        screenHeight: Double
    ) -> some View {
        guard controller.selection != nil else {
            return AnyView(EmptyView())
        }
        let toolbarWidth = layout.width
        let placement = layout.placement
        let currentCenter = CGPoint(x: placement.centerX, y: placement.centerY)
        let toolbarSize = CGSize(width: toolbarWidth, height: measuredToolbarHeight)
        let dragGesture = toolbarDragGesture(
            currentCenter: currentCenter,
            toolbarSize: toolbarSize,
            canvasSize: size
        )
        let config = controller.screenshotToolbarConfig
        let primaryItems = config.visibleItems.filter { !$0.isTailAction }
        let toolItems = primaryItems.filter(\.isAnnotationTool)
        let activeOverflowTool: ScreenshotToolbarItem? = {
            guard controller.isAnnotationToolArmed else { return nil }
            if toolItems.contains(where: { $0.annotationKind == controller.annotationTool }) {
                return nil
            }
            return ScreenshotToolbarItem.allCases.first { $0.annotationKind == controller.annotationTool }
        }()
        let displayedToolItems = activeOverflowTool.map { toolItems + [$0] } ?? toolItems
        let actionItems = primaryItems.filter(\.isMiddleAction)
        let hasCancel = config.isVisible(.cancel)
        let hiddenItems = config.hiddenItems()
        let showSubbar = controller.isAnnotationToolArmed && controller.isAnnotationSubbarVisible
        let toolbarStack = VStack(alignment: .center, spacing: 6) {
            HStack(alignment: .center, spacing: 2) {
                dragGripHandle
                    .contentShape(Rectangle())
                    .gesture(dragGesture)
                    .onTapGesture(count: 2) {
                        tooltipState.dismissImmediately()
                        controller.resetToolbarManualCenter()
                    }
                    .onGeometryChange(for: CGRect.self) { geometry in
                        geometry.frame(in: .named("screenshotOverlay"))
                    } action: { frame in
                        controller.annotationToolbarDragHandleFrame = CGRect(
                            x: origin.x + frame.minX,
                            y: origin.y + screenHeight - frame.maxY,
                            width: frame.width,
                            height: frame.height
                        )
                    }
                    .help(L("拖动工具栏（双击复位）", "Drag toolbar (double-click to reset)"))

                ForEach(displayedToolItems) { item in
                    toolbarItemView(item)
                }

                if !displayedToolItems.isEmpty && !actionItems.isEmpty {
                    toolbarDivider
                        .padding(.horizontal, 4)
                }

                ForEach(actionItems) { item in
                    toolbarItemView(item)
                }

                toolbarDivider
                    .padding(.horizontal, 4)

                overflowMenuButton(hiddenItems: hiddenItems)
                    .background {
                        if !config.isVisible(.exportStyle) {
                            Color.clear
                                .frame(width: 1, height: 1)
                                .popover(
                                    isPresented: popoverBinding(.exportStyle),
                                    arrowEdge: .bottom
                                ) {
                                    exportStylePopover
                                }
                        }
                    }

                toolbarItemView(.copy)

                if hasCancel {
                    Spacer()
                        .frame(width: 4)
                    toolbarItemView(.cancel)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.width
            } action: { width in
                if abs(measuredToolsRowWidth - width) > 0.5 {
                    measuredToolsRowWidth = width
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                ScreenshotChromeBackground(
                    shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                    nativeCornerRadius: 10
                )
                .shadow(
                    color: ScreenshotToolbarChrome.shadowColor(regularOpacity: 0.26),
                    radius: 12,
                    x: 0,
                    y: 4
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .gesture(dragGesture)
                .onTapGesture(count: 2) {
                    tooltipState.dismissImmediately()
                    controller.resetToolbarManualCenter()
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(ScreenshotToolbarChrome.panelStroke, lineWidth: 0.5)
                    .allowsHitTesting(false)
            )

            if showSubbar {
                HStack(alignment: .center, spacing: 6) {
                    toolSpecificOptions
                }
                .fixedSize(horizontal: true, vertical: false)
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.size.width
                } action: { width in
                    if abs(measuredOptionsRowWidth - width) > 0.5 {
                        measuredOptionsRowWidth = width
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    ScreenshotChromeBackground(
                        shape: RoundedRectangle(cornerRadius: 9, style: .continuous),
                        nativeCornerRadius: 9
                    )
                    .shadow(
                        color: ScreenshotToolbarChrome.shadowColor(regularOpacity: 0.22),
                        radius: 8,
                        x: 0,
                        y: 3
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(ScreenshotToolbarChrome.panelStroke, lineWidth: 0.5)
                        .allowsHitTesting(false)
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }

        return AnyView(ScreenshotToolbarInteractionChrome(interactionState: controller.annotationInteractionState) {
            Group {
                if #available(macOS 26.0, *), PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency) {
                    GlassEffectContainer(spacing: 6) {
                        toolbarStack
                    }
                } else {
                    toolbarStack
                        .compositingGroup()
                }
            }
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .named("screenshotOverlay"))
            } action: { frame in
                if abs(measuredToolbarHeight - frame.height) > 0.5 {
                    measuredToolbarHeight = frame.height
                }
                tooltipState.updateToolbarFrame(frame)
                // SwiftUI 左上坐标转为 AppKit 屏幕坐标，供鼠标监听精确排除工具栏。
                controller.annotationToolbarFrame = CGRect(
                    x: origin.x + frame.minX,
                    y: origin.y + screenHeight - frame.maxY,
                    width: frame.width,
                    height: frame.height
                )
            }
        }
        .zIndex(100)
        .colorScheme(PanelTheme.preferredColorScheme)
        .animation(reduceMotion ? nil : PanelDesign.quickAnimation, value: showSubbar)
        .position(
            x: placement.centerX,
            y: placement.centerY
        ))
    }

    private func popoverBinding(_ popover: ScreenshotToolbarPopover) -> Binding<Bool> {
        Binding(
            get: { controller.activeToolbarPopover == popover },
            set: { presented in
                if presented {
                    controller.activeToolbarPopover = popover
                } else if controller.activeToolbarPopover == popover {
                    controller.activeToolbarPopover = nil
                }
            }
        )
    }

    private func overflowMenuButton(hiddenItems: [ScreenshotToolbarItem]) -> some View {
        Menu {
            let hiddenTools = hiddenItems.filter(\.isAnnotationTool)
            let hiddenActions = hiddenItems.filter { !$0.isAnnotationTool }

            if !hiddenTools.isEmpty {
                Section(L("更多标注工具", "More Annotation Tools")) {
                    ForEach(hiddenTools) { item in
                        Button {
                            tooltipState.dismissImmediately()
                            if let kind = item.annotationKind {
                                controller.toggleOrSelectAnnotationTool(kind)
                            }
                        } label: {
                            Label(item.displayTitle, appSymbol: item.systemImage)
                        }
                    }
                }
            }

            if !hiddenActions.isEmpty {
                Section(L("更多操作", "More Actions")) {
                    ForEach(hiddenActions) { item in
                        Button {
                            tooltipState.dismissImmediately()
                            triggerHiddenToolbarAction(item)
                        } label: {
                            Label(item.displayTitle, appSymbol: item.systemImage)
                        }
                        .disabled(isToolbarItemDisabled(item))
                    }
                }
            }

            if !hiddenTools.isEmpty || !hiddenActions.isEmpty {
                Divider()
            }

            Button {
                tooltipState.dismissImmediately()
                controller.activeToolbarPopover = .customizeToolbar
            } label: {
                Label(L("自定义工具栏…", "Customize Toolbar…"), appSymbol: "slider.horizontal.2.square")
            }
        } label: {
            toolbarIcon(.more, title: L("更多与自定义工具栏", "More & Customize Toolbar"))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.activeToolbarPopover == .customizeToolbar))
        .help(L("更多工具与自定义工具栏", "More tools & customize toolbar"))
        .popover(isPresented: popoverBinding(.customizeToolbar), arrowEdge: .bottom) {
            customizeToolbarPopover
        }
    }

    private func triggerHiddenToolbarAction(_ item: ScreenshotToolbarItem) {
        switch item {
        case .colorPicker: controller.toggleColorPicker()
        case .undo: controller.undo()
        case .redo: controller.redo()
        case .exportStyle: controller.activeToolbarPopover = .exportStyle
        case .save: controller.download()
        case .record: controller.openRecordPopover()
        case .longScreenshot: controller.beginScrollingCapture()
        case .ocr: controller.toggleOCR()
        case .translate: controller.triggerDirectTranslate()
        case .pin: controller.pinToScreen()
        case .copy: controller.copyAndClose()
        case .cancel: controller.cancel()
        default:
            if let kind = item.annotationKind {
                controller.toggleOrSelectAnnotationTool(kind)
            }
        }
    }

    private func isToolbarItemDisabled(_ item: ScreenshotToolbarItem) -> Bool {
        switch item {
        case .undo: !controller.canUndo
        case .redo: !controller.canRedo
        case .record: controller.isLongImageSession || controller.isEditingPin || controller.isRecordingActive
        case .longScreenshot: controller.isLongImageSession || controller.isEditingPin
        case .translate: !controller.isTranslationAvailable
        default: false
        }
    }

    @ViewBuilder
    private func toolbarItemView(_ item: ScreenshotToolbarItem) -> some View {
        if let kind = item.annotationKind, let icon = toolbarIconKind(for: item) {
            toolButton(
                kind,
                icon: icon,
                title: item.displayTitle,
                tooltipID: tooltipID(for: item)
            )
        } else {
            switch item {
            case .colorPicker:
                Button {
                    tooltipState.dismissImmediately()
                    controller.toggleColorPicker()
                } label: {
                    toolbarIcon(.eyedropper, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.isPickingColor))
                .screenshotToolbarTooltip(.colorPicker, state: tooltipState)

            case .undo:
                Button {
                    tooltipState.dismissImmediately()
                    controller.undo()
                } label: {
                    toolbarIcon(.undo, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false))
                .disabled(!controller.canUndo)
                .opacity(controller.canUndo ? 1 : 0.4)
                .screenshotToolbarTooltip(.undo, state: tooltipState)

            case .redo:
                Button {
                    tooltipState.dismissImmediately()
                    controller.redo()
                } label: {
                    toolbarIcon(.redo, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false))
                .disabled(!controller.canRedo)
                .opacity(controller.canRedo ? 1 : 0.4)
                .screenshotToolbarTooltip(.redo, state: tooltipState)

            case .exportStyle:
                Button {
                    tooltipState.dismissImmediately()
                    controller.activeToolbarPopover = controller.activeToolbarPopover == .exportStyle ? nil : .exportStyle
                } label: {
                    toolbarIcon(.exportStyle, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.activeToolbarPopover == .exportStyle))
                .screenshotToolbarTooltip(.exportStyle, state: tooltipState)
                .popover(isPresented: popoverBinding(.exportStyle), arrowEdge: .bottom) {
                    exportStylePopover
                }

            case .save:
                Button {
                    tooltipState.dismissImmediately()
                    controller.download()
                } label: {
                    toolbarIcon(.download, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false))
                .screenshotToolbarTooltip(.save, state: tooltipState)

            case .record:
                Button {
                    tooltipState.dismissImmediately()
                    controller.openRecordPopover()
                } label: {
                    toolbarIcon(.record, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.showRecordPopover))
                .disabled(controller.isLongImageSession || controller.isEditingPin || controller.isRecordingActive)
                .opacity((controller.isLongImageSession || controller.isEditingPin || controller.isRecordingActive) ? 0.4 : 1)
                .screenshotToolbarTooltip(.record, state: tooltipState)

            case .longScreenshot:
                Button {
                    tooltipState.dismissImmediately()
                    controller.beginScrollingCapture()
                } label: {
                    toolbarIcon(.longScreenshot, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false))
                .disabled(controller.isLongImageSession || controller.isEditingPin)
                .opacity((controller.isLongImageSession || controller.isEditingPin) ? 0.4 : 1)
                .screenshotToolbarTooltip(.longScreenshot, state: tooltipState)

            case .ocr:
                Button {
                    tooltipState.dismissImmediately()
                    controller.toggleOCR()
                } label: {
                    toolbarIcon(.ocr, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.isOCRPresented))
                .screenshotToolbarTooltip(.ocr, state: tooltipState)

            case .translate:
                Button {
                    tooltipState.dismissImmediately()
                    controller.triggerDirectTranslate()
                } label: {
                    toolbarIcon(.translate, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.isTranslateSessionActive))
                .disabled(!controller.isTranslationAvailable)
                .opacity(controller.isTranslationAvailable ? 1 : 0.4)
                .screenshotToolbarTooltip(.translate, state: tooltipState)

            case .pin:
                Button {
                    tooltipState.dismissImmediately()
                    controller.pinToScreen()
                } label: {
                    toolbarIcon(
                        .pin,
                        title: controller.isEditingPin ? L("更新贴图", "Update Pin") : item.displayTitle
                    )
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.isEditingPin))
                .screenshotToolbarTooltip(.pin, state: tooltipState)

            case .copy:
                Button {
                    tooltipState.dismissImmediately()
                    controller.copyAndClose()
                } label: {
                    toolbarIcon(.copy, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false, role: .primaryConfirm))
                .screenshotToolbarTooltip(.copy, state: tooltipState)

            case .cancel:
                Button {
                    tooltipState.dismissImmediately()
                    controller.cancel()
                } label: {
                    toolbarIcon(.cancel, title: item.displayTitle)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false, role: .subtleCancel))
                .screenshotToolbarTooltip(.cancel, state: tooltipState)

            default:
                EmptyView()
            }
        }
    }

    private func toolbarIconKind(for item: ScreenshotToolbarItem) -> ScreenshotToolbarIcon? {
        switch item {
        case .line: .line
        case .pen: .pen
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .arrow: .arrow
        case .highlighter: .highlighter
        case .mosaic: .mosaic
        case .blur: .blur
        case .text: .text
        case .stepStamp: .stepStamp
        case .eraser: .eraser
        default: nil
        }
    }

    private func tooltipID(for item: ScreenshotToolbarItem) -> ScreenshotToolbarTooltipID {
        switch item {
        case .line: .line
        case .pen: .pen
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .arrow: .arrow
        case .highlighter: .highlighter
        case .mosaic: .mosaic
        case .blur: .blur
        case .text: .text
        case .stepStamp: .stepStamp
        case .eraser: .eraser
        case .colorPicker: .colorPicker
        case .undo: .undo
        case .redo: .redo
        case .save: .save
        case .record: .record
        case .longScreenshot: .longScreenshot
        case .ocr: .ocr
        case .translate: .translate
        case .pin: .pin
        case .copy: .copy
        case .cancel: .cancel
        case .exportStyle: .exportStyle
        }
    }

    private var customizeToolbarPopover: some View {
        let config = controller.screenshotToolbarConfig

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("自定义截图工具栏", "Customize Toolbar"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button(L("恢复默认", "Reset")) {
                    controller.updateScreenshotToolbarConfig(.default)
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.link)
                .disabled(config == .default)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(ScreenshotToolbarConfiguration.ToolbarGroup.allCases) { group in
                        let items = config.orderedItems(in: group)
                        let visibleInGroup = config.visibleItems(in: group)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.title)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.bottom, 1)

                            ForEach(items) { item in
                                let isVisible = config.isVisible(item)
                                HStack(spacing: 8) {
                                    Toggle(
                                        isOn: Binding(
                                            get: { isVisible },
                                            set: { next in
                                                var updated = controller.screenshotToolbarConfig
                                                updated.setVisible(item, next)
                                                controller.updateScreenshotToolbarConfig(updated)
                                            }
                                        )
                                    ) {
                                        Label(item.displayTitle, appSymbol: item.systemImage)
                                            .font(.system(size: 12))
                                    }
                                    .toggleStyle(.checkbox)
                                    .disabled(item.isRequired)

                                    Spacer()

                                    if isVisible, !item.isTailAction,
                                       let idx = visibleInGroup.firstIndex(of: item) {
                                        HStack(spacing: 2) {
                                            Button {
                                                var updated = controller.screenshotToolbarConfig
                                                updated.move(item, by: -1)
                                                controller.updateScreenshotToolbarConfig(updated)
                                            } label: {
                                                Image(appSymbol: "chevron.up")
                                                    .font(.system(size: 10, weight: .medium))
                                                    .frame(width: 20, height: 20)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(idx == 0)
                                            .opacity(idx == 0 ? 0.3 : 0.85)

                                            Button {
                                                var updated = controller.screenshotToolbarConfig
                                                updated.move(item, by: 1)
                                                controller.updateScreenshotToolbarConfig(updated)
                                            } label: {
                                                Image(appSymbol: "chevron.down")
                                                    .font(.system(size: 10, weight: .medium))
                                                    .frame(width: 20, height: 20)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(idx >= visibleInGroup.count - 1)
                                            .opacity(idx >= visibleInGroup.count - 1 ? 0.3 : 0.85)
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 300)
        }
        .padding(14)
        .frame(width: 270)
        .colorScheme(PanelTheme.preferredColorScheme)
    }

    private var exportStylePopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("导出外观", "Export Appearance"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(L("圆角", "Corner Radius"), appSymbol: "button.roundedtop.horizontal")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(controller.liveCornerRadius.rounded())) pt")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { controller.liveCornerRadius },
                        set: { controller.updateSessionCornerRadius($0) }
                    ),
                    in: ScreenshotCaptureController.cornerRadiusRange
                )
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(L("外边距", "Padding"), appSymbol: "arrow.left.and.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(controller.liveContentPadding.rounded())) pt")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { controller.liveContentPadding },
                        set: { controller.updateSessionContentPadding($0) }
                    ),
                    in: ScreenshotCaptureController.contentPaddingRange
                )
                .controlSize(.small)
            }

            Toggle(
                L("窗口阴影", "Drop Shadow"),
                isOn: Binding(
                    get: { controller.liveShadowEnabled },
                    set: { controller.updateSessionShadowEnabled($0) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12, weight: .medium))

            VStack(alignment: .leading, spacing: 6) {
                Text(L("画布背景", "Canvas Backdrop"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(ScreenshotCanvasBackground.allCases) { bg in
                        let isSelected = controller.liveCanvasBackground == bg
                        Button {
                            controller.updateSessionCanvasBackground(bg)
                        } label: {
                            Group {
                                if bg == .transparent {
                                    Circle()
                                        .fill(Color.primary.opacity(0.08))
                                        .overlay(
                                            Image(appSymbol: "checkerboard.rectangle")
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(.secondary)
                                        )
                                } else {
                                    let colors = bg.gradientStops.map { Color(red: $0.r, green: $0.g, blue: $0.b) }
                                    Circle()
                                        .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                }
                            }
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor : Color.primary.opacity(0.18),
                                        lineWidth: isSelected ? 2 : 0.75
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .help(bg.displayName)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 240)
        .colorScheme(PanelTheme.preferredColorScheme)
    }

    @ViewBuilder
    private var toolSpecificOptions: some View {
        Group {
            if controller.isTextTool {
                HStack(alignment: .center, spacing: 6) {
                    textFontNumericControl
                    textFontFamilyChip
                    textBoldChip
                    textBackgroundChip
                    colorPickerChip
                    subbarDivider
                    numberedTextChip
                }
            } else if controller.isStepStampTool {
                HStack(alignment: .center, spacing: 6) {
                    stepStampNumericControl
                    colorPickerChip
                }
            } else if controller.isMosaicOrBlurTool {
                mosaicBlockNumericControl
            } else if controller.isHighlighterTool {
                HStack(alignment: .center, spacing: 6) {
                    strokeNumericControl
                    colorPickerChip
                    subbarDivider
                    highlighterStyleChip
                    subbarDivider
                    highlighterOpacityNumericControl
                }
            } else if controller.isEraserTool {
                HStack(alignment: .center, spacing: 6) {
                    eraserModeChip
                    if controller.eraserMode == .restoreMask {
                        subbarDivider
                        strokeNumericControl
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 6) {
                    strokeNumericControl
                    colorPickerChip
                    if hasSecondaryStrokeOptions {
                        subbarDivider
                    }
                    if controller.annotationTool == .line
                        || controller.annotationTool == .pen
                        || controller.annotationTool == .ellipse {
                        lineStyleChip
                    }
                    if controller.annotationTool == .arrow {
                        arrowCurveChip
                    }
                    if controller.annotationTool == .rectangle {
                        rectangleCornerNumericControl
                    }
                    if controller.annotationTool.drawsSequenceBadge {
                        numberedTextChip
                    }
                }
            }
        }
        .frame(height: 24, alignment: .leading)
        .animation(reduceMotion ? nil : PanelDesign.panelAnimation, value: controller.annotationTool)
    }

    private var hasSecondaryStrokeOptions: Bool {
        controller.annotationTool == .line
            || controller.annotationTool == .pen
            || controller.annotationTool == .ellipse
            || controller.annotationTool == .arrow
            || controller.annotationTool == .rectangle
            || controller.annotationTool.drawsSequenceBadge
    }

    private var textFontNumericControl: some View {
        let activeNorm = controller.textDraft?.fontSizeNormalized ?? controller.textFontNormalized
        let currentPoints = Int(ScreenshotStyle.textFontPoints(from: activeNorm))
        return ScreenshotNumericControl(
            icon: .fontSize,
            value: currentPoints,
            range: 10...72,
            step: 2,
            helpText: L("字号（10–72 pt · 输入、拖动或滚轮调节）", "Font size (10–72 pt · type, drag, or scroll)")
        ) { next in
            controller.updateTextFontSize(ScreenshotStyle.normalizedTextFont(fromPoints: Double(next)))
        }
    }

    private var stepStampNumericControl: some View {
        let current = Int(controller.stepStampDiameter.rounded())
        return ScreenshotNumericControl(
            icon: .stepStamp,
            value: current,
            range: 16...48,
            step: 2,
            helpText: L("序号圆章大小（16–48 pt · 输入、拖动或滚轮调节）", "Step stamp size (16–48 pt · type, drag, or scroll)")
        ) { next in
            controller.updateStepStampDiameter(Double(next))
        }
    }

    private var textFontFamilyChip: some View {
        let current = controller.textDraft?.fontFamily ?? controller.textFontFamily
        return Menu {
            ForEach(ScreenshotTextFontFamily.allCases) { family in
                Button {
                    controller.updateTextFontFamily(family)
                } label: {
                    if family == current {
                        Label(family.title, systemImage: "checkmark")
                    } else {
                        Text(family.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Text(current.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ScreenshotToolbarChrome.label)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
            }
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(PanelDesign.isDark ? 0.10 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("字体风格", "Font style"))
    }

    private var textBoldChip: some View {
        let isBold = controller.textDraft?.isBold ?? controller.textBold
        return Button {
            controller.updateTextBold(!isBold)
        } label: {
            Image(systemName: "bold")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isBold ? Color.accentColor : ScreenshotToolbarChrome.label)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isBold ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isBold ? Color.accentColor.opacity(0.32) : Color.clear, lineWidth: 0.5)
                )
        }
        .buttonStyle(ScreenshotPlainButtonStyle())
        .help(L("加粗文字", "Bold text"))
    }

    private var textBackgroundChip: some View {
        let hasBackground = controller.textDraft?.hasBackground ?? controller.textHasBackground
        return Button {
            controller.updateTextHasBackground(!hasBackground)
        } label: {
            Text(L("底框", "Bg"))
                .font(.system(size: 11, weight: hasBackground ? .semibold : .medium))
                .foregroundStyle(hasBackground ? Color.accentColor : ScreenshotToolbarChrome.label)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hasBackground ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(hasBackground ? Color.accentColor.opacity(0.32) : Color.clear, lineWidth: 0.5)
                )
        }
        .buttonStyle(ScreenshotPlainButtonStyle())
        .fixedSize()
        .help(L("文字半透明底框（复杂背景下保持清晰）", "Backdrop pill behind text for high contrast"))
    }

    private var strokeNumericControl: some View {
        let currentPoints = Int((controller.strokeWidthNormalized * ScreenshotStyle.strokeReferenceSide).rounded())
        return ScreenshotNumericControl(
            icon: .stroke,
            value: currentPoints,
            range: 1...20,
            step: 1,
            helpText: controller.isStepStampTool
                ? L("序号尺寸（1–20 pt · 输入、拖动或滚轮调节）", "Stamp size (1–20 pt · type, drag, or scroll)")
                : L("线条粗细（1–20 pt · 输入、拖动或滚轮调节）", "Stroke width (1–20 pt · type, drag, or scroll)")
        ) { next in
            controller.updateStrokeWidth(Double(next) / ScreenshotStyle.strokeReferenceSide)
        }
    }

    private var mosaicBlockNumericControl: some View {
        let current = Int(controller.mosaicBlockSize.rounded())
        return ScreenshotNumericControl(
            icon: controller.isBlurTool ? .blur : .particle,
            value: current,
            range: 6...36,
            step: 2,
            helpText: controller.isBlurTool
                ? L("模糊强度（6–36 · 输入、拖动或滚轮调节）", "Blur radius (6–36 · type, drag, or scroll)")
                : L("马赛克颗粒（6–36 · 输入、拖动或滚轮调节）", "Mosaic size (6–36 · type, drag, or scroll)")
        ) { next in
            controller.updateMosaicBlockSize(Double(next))
        }
    }

    private var rectangleCornerNumericControl: some View {
        let current = Int(controller.rectangleCornerRadius.rounded())
        return ScreenshotNumericControl(
            icon: .rectangleCorner,
            value: current,
            range: 0...40,
            step: 2,
            helpText: L("矩形圆角（0–40 pt · 输入或拖动）", "Corner radius (0–40 pt · type or drag)")
        ) { next in
            controller.updateRectangleCornerRadius(Double(next))
        }
    }

    private var highlighterOpacityNumericControl: some View {
        let current = Int((controller.highlighterOpacity * 100).rounded())
        return ScreenshotNumericControl(
            icon: .opacity,
            value: current,
            range: 20...70,
            step: 5,
            suffix: "%",
            helpText: L("不透明度（20%–70% · 输入或拖动）", "Opacity (20%–70% · type or drag)")
        ) { next in
            controller.updateHighlighterOpacity(Double(next) / 100.0)
        }
    }

    private var highlighterStyleChip: some View {
        HStack(spacing: 2) {
            Text(L("模式", "Mode"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                .lineLimit(1)
                .padding(.trailing, 2)
            ForEach(ScreenshotHighlighterStyle.allCases) { style in
                let isSelected = controller.highlighterStyle == style
                Button {
                    controller.updateHighlighterStyle(style)
                } label: {
                    Text(style.title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.accentColor : ScreenshotToolbarChrome.label)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
                        )
                }
                .buttonStyle(ScreenshotPlainButtonStyle())
                .help(style.title)
            }
        }
        .fixedSize()
    }

    private var eraserModeChip: some View {
        HStack(spacing: 2) {
            Text(L("模式", "Mode"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                .lineLimit(1)
                .padding(.trailing, 2)
            ForEach(ScreenshotEraserMode.allCases) { mode in
                let isSelected = controller.eraserMode == mode
                Button {
                    controller.updateEraserMode(mode)
                } label: {
                    Text(mode.title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.accentColor : ScreenshotToolbarChrome.label)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
                        )
                }
                .buttonStyle(ScreenshotPlainButtonStyle())
                .help(
                    mode == .vector
                        ? L("点击或划过整条擦除标注", "Click or sweep to erase annotations")
                        : L("涂抹还原选区原始未标注画面", "Brush to restore original unannotated pixels")
                )
            }
        }
        .fixedSize()
    }

    private var arrowCurveChip: some View {
        Button {
            controller.updateArrowCurved(!controller.arrowCurved)
        } label: {
            HStack(spacing: 4) {
                ScreenshotStrokeSample(kind: .curvedArrow)
                Text(L("弧线", "Curved"))
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(controller.arrowCurved ? Color.accentColor : ScreenshotToolbarChrome.label)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(controller.arrowCurved ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(controller.arrowCurved ? Color.accentColor.opacity(0.32) : Color.clear, lineWidth: 0.5)
            )
        }
        .buttonStyle(ScreenshotPlainButtonStyle())
        .fixedSize()
        .help(L("弧形箭头", "Curved arrow"))
    }

    /// 直线与画笔共用的线型选项。
    private var lineStyleChip: some View {
        HStack(spacing: 2) {
            ForEach(ScreenshotLineStyle.allCases) { style in
                let isSelected = controller.lineStyle == style
                Button {
                    controller.updateLineStyle(style)
                } label: {
                    ScreenshotStrokeSample(kind: .line(style))
                        .foregroundStyle(isSelected ? Color.accentColor : ScreenshotToolbarChrome.label)
                        .frame(width: 24, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScreenshotPlainButtonStyle())
                .help(style.title)
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .fixedSize()
        .help(controller.annotationTool == .pen ? L("画笔线型", "Pen stroke style") : L("直线线型（按住 ⇧ 画水平或竖直线）", "Line style (hold ⇧ for horizontal/vertical)"))
    }

    private var numberedTextChip: some View {
        Button {
            controller.toggleNumberedText()
        } label: {
            HStack(spacing: 3) {
                Text("①")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(L("序号", "Num"))
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(controller.numberedTextEnabled ? Color.accentColor : ScreenshotToolbarChrome.label)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(controller.numberedTextEnabled ? Color.accentColor.opacity(PanelDesign.isDark ? 0.28 : 0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(controller.numberedTextEnabled ? Color.accentColor.opacity(0.32) : Color.clear, lineWidth: 0.5)
            )
        }
        .buttonStyle(ScreenshotPlainButtonStyle())
        .fixedSize()
        .help(L("标注序号：文字、矩形、直线、箭头共用一串序号，换工具后接着往下排", "Sequence numbers: shared across Text, Rectangle, Line, and Arrow tools"))
    }

    /// Apple 原生 ColorWell 单色块按钮：显示当前色与 HEX，点开弹出色板、HEX 输入与色盘。
    private var colorPickerChip: some View {
        let isOpen = controller.activeToolbarPopover == .colorPicker
        return Button {
            controller.activeToolbarPopover = isOpen ? nil : .colorPicker
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(controller.annotationColor.swiftUIColor)
                    .frame(width: 13, height: 13)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.5)
                    )
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
            }
            .padding(.horizontal, 6)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(PanelDesign.isDark ? 0.10 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isOpen ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.10),
                        lineWidth: isOpen ? 1 : 0.5
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(ScreenshotPlainButtonStyle())
        .help(L("颜色与 HEX 数值（\(controller.annotationColor.hexString)）", "Color & HEX (\(controller.annotationColor.hexString))"))
        .accessibilityLabel(L("标注颜色", "Annotation Color"))
        .popover(isPresented: popoverBinding(.colorPicker), arrowEdge: .bottom) {
            ScreenshotColorPopover(controller: controller)
        }
    }

    @ViewBuilder
    private var ocrPopoverContent: some View {
        switch controller.ocrState {
        case .idle, .recognizing:
            if controller.translationState != .idle {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L("正在同步识别原文…", "Recognizing source text…"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                }
                translationResultSection
            } else {
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L("正在识别选区文字…", "Recognizing text in selection…"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.label)
                }
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }

        case .empty:
            if controller.translationState != .idle {
                translationResultSection
            } else {
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    Image(appSymbol: "text.viewfinder")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                    Text(L("未识别到文字", "No text found"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ScreenshotToolbarChrome.label)
                    Button(L("重新识别", "Retry")) {
                        controller.retryOCR()
                    }
                    .buttonStyle(ScreenshotToolButtonStyle(isSelected: false, isSquare: false))
                }
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }

        case let .failed(message):
            if controller.translationState != .idle {
                translationResultSection
            } else {
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    Image(appSymbol: "exclamationmark.triangle")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(PanelDesign.warning)
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.label)
                        .multilineTextAlignment(.center)
                    Button(L("重试", "Retry")) {
                        controller.retryOCR()
                    }
                    .buttonStyle(ScreenshotToolButtonStyle(isSelected: false, isSquare: false))
                }
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }

        case .ready:
            let displayedText = controller.displayedOCRTranscript
            if !displayedText.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(L("识别原文", "Recognized Text"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ScreenshotToolbarChrome.labelMuted)

                        Spacer(minLength: 0)

                        Button {
                            controller.toggleOCRReflow()
                        } label: {
                            Text(controller.ocrReflowParagraphs ? L("已合并换行", "Joined Lines") : L("保留原换行", "Raw Lines"))
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .buttonStyle(ScreenshotOCRHeaderPillButtonStyle(isActive: controller.ocrReflowParagraphs))
                        .help(L("切换段落智能合并换行或保留截图原始换行", "Toggle smart paragraph reflow or keep original line breaks"))

                        ScreenshotOCRCopyPill(
                            disabled: displayedText.isEmpty,
                            helpText: L("复制识别原文", "Copy Recognized Text"),
                            action: controller.copyOCRTranscript
                        )
                    }

                    ScreenshotSelectableTextView(
                        text: displayedText,
                        fontSize: 12.5,
                        textColor: ScreenshotToolbarChrome.label,
                        accessibilityLabel: L("AI 识别原文", "Recognized Text"),
                        onCopySelection: controller.copyOCRSelection
                    )
                    .frame(
                        minHeight: 88,
                        maxHeight: controller.translationState == .idle ? 300 : 172
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .screenshotOCRTextSurface()
                }

                if controller.translationState == .idle {
                    Spacer(minLength: 0)
                    ocrIdleActionRow
                } else {
                    Divider()
                        .overlay(ScreenshotToolbarChrome.panelStroke)
                    translationResultSection
                }
            }
        }
    }

    private var translationBadgeTitle: String {
        switch controller.activeTranslationProvider {
        case .bilibiliIndexTranslate, .customOpenAI:
            return L("AI 翻译", "AI Translation")
        case .appleSystem:
            return L("系统离线翻译", "On-Device Translation")
        case nil:
            return L("翻译", "Translation")
        }
    }

    private var translationTargetMenu: some View {
        let selected = controller.currentTranslationSettings.targetLanguage
        return Menu {
            ForEach(TranslationTargetLanguage.allCases) { target in
                Button {
                    controller.selectTranslationTarget(target)
                } label: {
                    if selected == target {
                        Label(target.title, systemImage: "checkmark")
                    } else {
                        Text(target.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Text(selected.title)
                    .font(.system(size: 10.5, weight: .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(ScreenshotToolbarChrome.label)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(PanelDesign.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(L("切换翻译目标语言并立即重新翻译", "Switch target language and re-translate"))
    }

    @ViewBuilder
    private var translationResultSection: some View {
        switch controller.translationState {
        case .idle:
            EmptyView()

        case let .translating(scope):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(translationBadgeTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                    translationTargetMenu
                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L("正在翻译\(scope.displayName)…", "Translating \(scope.displayName)…"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
                .screenshotOCRTextSurface()
            }

        case let .ready(scope):
            if let result = controller.translationResult {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(translationBadgeTitle)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ScreenshotToolbarChrome.labelMuted)

                        translationTargetMenu

                        if controller.currentTranslationSettings.targetLanguage == .auto {
                            Text("→ \(result.pair.target.displayLabel)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(ScreenshotToolbarChrome.labelMuted.opacity(0.85))
                        }

                        Spacer(minLength: 0)

                        Button {
                            controller.retryTranslation()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .buttonStyle(ScreenshotOCRHeaderPillButtonStyle(isActive: false))
                        .help(L("重新翻译", "Re-translate"))

                        ScreenshotOCRCopyPill(
                            disabled: result.translatedText.isEmpty,
                            helpText: L("复制译文", "Copy Translation"),
                            action: controller.copyTranslation
                        )
                    }

                    if scope == .selection {
                        Text(result.sourceText)
                            .font(.system(size: 10.5))
                            .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                            .lineLimit(2)
                    }

                    ScreenshotSelectableTextView(
                        text: result.translatedText,
                        fontSize: 12.5,
                        textColor: ScreenshotToolbarChrome.label,
                        accessibilityLabel: L("AI 翻译结果", "AI Translation Result"),
                        onCopySelection: controller.copyOCRSelection
                    )
                    .frame(minHeight: 88, maxHeight: 172)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .screenshotOCRTextSurface()
                }
            }

        case let .failed(message):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(translationBadgeTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                    translationTargetMenu
                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    Image(appSymbol: "exclamationmark.triangle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(PanelDesign.warning)
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                        .lineLimit(3)
                    Spacer()
                    Button(L("重试", "Retry")) {
                        controller.retryTranslation()
                    }
                    .buttonStyle(ScreenshotToolButtonStyle(isSelected: false, isSquare: false))
                }
                .padding(10)
                .screenshotOCRTextSurface()
            }
        }
    }

    private var ocrIdleActionRow: some View {
        HStack(spacing: 8) {
            Button {
                controller.requestFullTranslation()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "translate")
                        .font(.system(size: 12, weight: .semibold))
                    Text(L("AI 翻译", "Translate"))
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(PanelDesign.accent, in: Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!controller.isTranslationAvailable || controller.displayedOCRTranscript.isEmpty)
            .opacity(controller.isTranslationAvailable ? 1 : 0.45)

            Text("\(translationBadgeTitle) · \(controller.currentTranslationSettings.targetLanguage.title)")
                .font(.system(size: 11))
                .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var translationTaskHost: some View {
        #if canImport(Translation)
        if #available(macOS 15.0, *),
           controller.activeTranslationProvider == .appleSystem,
           let request = controller.translationRequest,
           case .translating = controller.translationState {
            ScreenshotAppleTranslationTaskHost(
                request: request,
                setPreparingLanguages: controller.setPreparingTranslationLanguages,
                onCompletion: { result in
                    controller.finishTranslation(requestID: request.id, result: result)
                }
            )
            .id(request.id)
        }
        #endif
    }

    private func ocrPopoverPosition(
        selection: CGRect,
        panelSize: CGSize,
        canvasSize: CGSize
    ) -> CGPoint {
        let margin: CGFloat = 12
        let gap: CGFloat = 12
        let halfWidth = panelSize.width / 2
        let halfHeight = panelSize.height / 2
        let clampedY = min(
            max(selection.midY, margin + halfHeight),
            canvasSize.height - margin - halfHeight
        )

        if selection.maxX + gap + panelSize.width <= canvasSize.width - margin {
            return CGPoint(x: selection.maxX + gap + halfWidth, y: clampedY)
        }
        if selection.minX - gap - panelSize.width >= margin {
            return CGPoint(x: selection.minX - gap - halfWidth, y: clampedY)
        }

        let clampedX = min(
            max(selection.midX, margin + halfWidth),
            canvasSize.width - margin - halfWidth
        )
        if selection.minY - gap - panelSize.height >= margin {
            return CGPoint(x: clampedX, y: selection.minY - gap - halfHeight)
        }
        if selection.maxY + gap + panelSize.height <= canvasSize.height - margin {
            return CGPoint(x: clampedX, y: selection.maxY + gap + halfHeight)
        }
        return CGPoint(x: clampedX, y: clampedY)
    }

    private var toolbarDivider: some View {
        Rectangle()
            .fill(ScreenshotToolbarChrome.panelStroke)
            .frame(width: 0.5, height: 16)
    }

    private var subbarDivider: some View {
        Rectangle()
            .fill(ScreenshotToolbarChrome.panelStroke)
            .frame(width: 0.5, height: 14)
    }

    private var dragGripHandle: some View {
        VStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 2) {
                    Circle().frame(width: 1.75, height: 1.75)
                    Circle().frame(width: 1.75, height: 1.75)
                }
            }
        }
        .foregroundStyle(ScreenshotToolbarChrome.labelMuted.opacity(0.45))
        .frame(width: 10, height: 22)
        .accessibilityLabel(L("拖动工具栏", "Drag toolbar"))
    }

    private func toolbarIcon(_ icon: ScreenshotToolbarIcon, title: String) -> some View {
        Image(systemName: icon.resolvedSystemName)
            .font(.system(size: 13.5, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .frame(width: 28, height: 28, alignment: .center)
            .contentShape(Rectangle())
            .accessibilityLabel(title)
    }

    private func toolbarChipIcon(_ icon: ScreenshotToolbarIcon, title: String) -> some View {
        Image(systemName: icon.resolvedSystemName)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
            .frame(width: 14, height: 14, alignment: .center)
            .accessibilityLabel(title)
    }

    private func toolButton(
        _ kind: ScreenshotAnnotationKind,
        icon: ScreenshotToolbarIcon,
        title: String,
        tooltipID: ScreenshotToolbarTooltipID
    ) -> some View {
        Button {
            tooltipState.dismissImmediately()
            controller.toggleOrSelectAnnotationTool(kind)
        } label: {
            toolbarIcon(icon, title: title)
        }
        .buttonStyle(
            ScreenshotToolButtonStyle(
                isSelected: controller.isAnnotationToolArmed
                    && controller.annotationTool == kind
                    && !controller.isOCRPresented
            )
        )
        .screenshotToolbarTooltip(tooltipID, state: tooltipState)
    }

    private func ocrPopover(
        in size: CGSize,
        selection: ScreenshotRect,
        origin: CGPoint,
        screenHeight: Double
    ) -> some View {
        let local = ScreenshotOverlayGeometry.localRect(selection, origin: origin, screenHeight: screenHeight)
        let width = min(440, max(300, size.width - 24))
        let maxHeight = min(500, max(280, size.height - 24))
        let height = controller.translationState == .idle ? min(360, maxHeight) : maxHeight
        let position = ocrPopoverPosition(
            selection: local,
            panelSize: CGSize(width: width, height: height),
            canvasSize: size
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(appSymbol: "text.viewfinder")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(PanelDesign.accent)
                Text(L("AI 识别与翻译", "AI Recognition & Translation"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ScreenshotToolbarChrome.label)
                Spacer()
                Button {
                    controller.closeOCR()
                } label: {
                    Image(appSymbol: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: false))
                .help(L("关闭（Esc）", "Close (Esc)"))
                .accessibilityLabel(L("关闭 AI 识别与翻译", "Close AI Recognition & Translation"))
            }

            ocrPopoverContent

            translationTaskHost
        }
        .padding(14)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(
            ScreenshotChromeBackground(shape: PanelChromeShape(role: .panel, corner: 12), nativeCornerRadius: 12)
                .shadow(
                    color: ScreenshotToolbarChrome.shadowColor(regularOpacity: 0.40),
                    radius: 12,
                    x: 0,
                    y: 5
                )
        )
        .overlay(
            PanelChromeBorder(
                role: .panel,
                color: ScreenshotToolbarChrome.panelStroke,
                calibrationColor: PanelDesign.accent,
                corner: 12
            )
        )
        .colorScheme(PanelTheme.preferredColorScheme)
        .position(position)
        .zIndex(180)
    }
}

private struct ScreenshotOCRHeaderPillButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        let isDark = PanelDesign.isDark
        let fill: Color = if isActive {
            PanelDesign.accent.opacity(isDark ? 0.22 : 0.14)
        } else if configuration.isPressed {
            isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
        } else {
            isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)
        }
        configuration.label
            .foregroundStyle(isActive ? PanelDesign.accent : ScreenshotToolbarChrome.label)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(fill, in: Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
    }
}

private struct ScreenshotOCRCopyPill: View {
    let disabled: Bool
    let helpText: String
    let action: () -> Void

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button {
            action()
            copied = true
            resetTask?.cancel()
            resetTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled else { return }
                copied = false
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                Text(copied ? L("已复制", "Copied") : L("复制", "Copy"))
                    .font(.system(size: 10.5, weight: .medium))
            }
        }
        .buttonStyle(ScreenshotOCRHeaderPillButtonStyle(isActive: copied))
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .help(helpText)
        .onDisappear {
            resetTask?.cancel()
        }
    }
}

private extension View {
    func screenshotOCRTextSurface() -> some View {
        let isDark = PanelDesign.isDark
        return self
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.065) : Color.white.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08), lineWidth: 1)
            )
    }
}

/// 截图工具栏的语义化 Lucide 图标映射，避免业务视图散落图标名称。
private enum ScreenshotToolbarIcon {
    case line
    case pen
    case rectangle
    case ellipse
    case arrow
    case highlighter
    case mosaic
    case blur
    case text
    case stepStamp
    case eraser
    case eyedropper
    case undo
    case redo
    case download
    case record
    case longScreenshot
    case ocr
    case translate
    case pin
    case copy
    case cancel
    case fontSize
    case particle
    case stroke
    case opacity
    case corner
    case exportStyle
    case rectangleCorner
    case padding
    case shadow
    case more

    var resolvedSystemName: String {
        AppSymbols.resolvedSystemName(for: systemName)
    }

    private var systemName: String {
        switch self {
        case .line: "line.diagonal"
        case .stroke: "lineweight"
        case .pen: "pencil"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .arrow: "arrow.up.right"
        case .highlighter: "highlighter"
        case .mosaic, .particle: "checkerboard.rectangle"
        case .blur: "drop.halffull"
        case .text: "t.square"
        case .fontSize: "textformat.size"
        case .stepStamp: "1.circle"
        case .eraser: "eraser"
        case .eyedropper: "eyedropper.halffull"
        case .undo: "arrow.uturn.backward"
        case .redo: "arrow.uturn.forward"
        case .download: "square.and.arrow.down"
        case .record: "record.circle"
        case .longScreenshot: "rectangle.expand.vertical"
        case .ocr: "text.viewfinder"
        case .translate: "translate"
        case .pin: "pin"
        case .copy: "doc.on.doc"
        case .cancel: "xmark"
        case .opacity: "circle.lefthalf.filled"
        case .corner: "button.roundedtop.horizontal"
        case .exportStyle: "slider.horizontal.3"
        case .rectangleCorner: "button.roundedtop.horizontal"
        case .padding: "arrow.left.and.right"
        case .shadow: "shadow"
        case .more: "ellipsis"
        }
    }
}

private struct ScreenshotTextDraftField: View {
    @Binding var text: String
    var prefix: String?
    var fontSize: CGFloat
    var fontFamily: ScreenshotTextFontFamily
    var isBold: Bool
    var hasBackground: Bool
    var color: ScreenshotAnnotationColor
    var availableHeight: CGFloat

    @ObservedObject private var themeController = PanelThemeController.shared

    var body: some View {
        let _ = themeController.revision
        HStack(alignment: .top, spacing: 0) {
            if let prefix {
                Text(prefix + " ")
                    .fixedSize()
                    .frame(maxHeight: max(0, availableHeight - ScreenshotTextLayout.verticalPadding * 2), alignment: .top)
                    .clipped()
            }
            ScreenshotTextEditor(text: $text, fontSize: fontSize, fontFamily: fontFamily, isBold: isBold, color: color)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(L("说明", "Note"))
                            .foregroundStyle(color.swiftUIColor.opacity(0.5))
                            .allowsHitTesting(false)
                    }
                }
        }
            .font(Font(ScreenshotTextLayout.font(size: fontSize, family: fontFamily, isBold: isBold)))
            .foregroundStyle(color.swiftUIColor)
            .padding(.horizontal, ScreenshotTextLayout.horizontalPadding)
            .padding(.vertical, ScreenshotTextLayout.verticalPadding)
            .background(
                PanelChromeShape(role: .control, corner: 7)
                    .fill(fieldFill)
            )
            .overlay(
                PanelChromeBorder(
                    role: .control,
                    color: PanelDesign.accent,
                    calibrationColor: PanelDesign.accent,
                    corner: 7
                )
            )
            .shadow(
                color: ScreenshotToolbarChrome.shadowColor(regularOpacity: 0.25),
                radius: 8,
                x: 0,
                y: 3
            )
    }

    /// 黑白标注或开启底框时提供高对比底色，保证输入清晰可读。
    private var fieldFill: Color {
        if hasBackground {
            return ScreenshotSequenceBadgeGeometry.usesDarkLabel(on: color)
                ? Color(red: 0.10, green: 0.11, blue: 0.14).opacity(0.88)
                : Color.white.opacity(0.92)
        }
        switch color {
        case .black: return .white.opacity(0.96)
        case .white: return Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.96)
        default: return ScreenshotToolbarChrome.panelFill
        }
    }
}

/// 原生多行编辑保留输入法、撤销和光标；内容过高时在截图内滚动。
private struct ScreenshotTextEditor: NSViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let fontFamily: ScreenshotTextFontFamily
    let isBold: Bool
    let color: ScreenshotAnnotationColor

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        let editor = NSTextView(frame: .zero)
        editor.isRichText = false
        editor.allowsUndo = true
        editor.drawsBackground = false
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        editor.textContainer?.widthTracksTextView = true
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.delegate = context.coordinator
        editor.setAccessibilityLabel(L("文字标注", "Text annotation"))
        scrollView.documentView = editor
        DispatchQueue.main.async {
            editor.window?.makeFirstResponder(editor)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let editor = scrollView.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        guard !editor.hasMarkedText() else { return }
        if editor.string != text { editor.string = text }
        let font = ScreenshotTextLayout.font(size: fontSize, family: fontFamily, isBold: isBold)
        if editor.font != font { editor.font = font }
        let rgb = color.rgb
        let textColor = NSColor(calibratedRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
        if editor.textColor != textColor {
            editor.textColor = textColor
            editor.insertionPointColor = textColor
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            text.wrappedValue = editor.string
        }
    }
}

struct RecordSettingsPanelView: View {
    @ObservedObject var controller: ScreenshotCaptureController
    @ObservedObject private var themeController = PanelThemeController.shared
    @State private var showOptionsPopover = false

    var body: some View {
        let _ = themeController.revision
        let isMP4 = controller.recordDraft.exportFormat == .mp4
        HStack(spacing: 8) {
            RecordHUDDragHandle()

            if let selection = controller.selection {
                Text("\(Int(selection.width.rounded())) × \(Int(selection.height.rounded()))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                    .fixedSize()
            }

            Rectangle()
                .fill(ScreenshotToolbarChrome.panelStroke)
                .frame(width: 0.5, height: 18)

            HStack(spacing: 2) {
                ForEach(ScreenRecordFileFormat.allCases, id: \.self) { format in
                    let selected = controller.recordDraft.exportFormat == format
                    Button(format.displayName) {
                        controller.recordDraft.exportFormat = format
                        if format == .gif && controller.recordDraft.durationSeconds == 0 {
                            controller.recordDraft.durationSeconds = ScreenRecordSettings.defaultDurationSeconds
                        }
                    }
                    .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: selected, horizontalPadding: 8))
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.primary.opacity(0.06)))

            if isMP4 {
                Button {
                    controller.setRecordSystemAudio(!controller.recordDraft.recordSystemAudio)
                } label: {
                    Image(appSymbol: controller.recordDraft.recordSystemAudio ? "speaker.wave.2.fill" : "speaker.slash")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.recordDraft.recordSystemAudio))
                .help(L("录制系统声音", "Record System Audio"))

                Button {
                    controller.setRecordMicrophone(!controller.recordDraft.recordMicrophone)
                } label: {
                    Image(appSymbol: controller.recordDraft.recordMicrophone ? "mic.fill" : "mic.slash")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(ScreenshotToolButtonStyle(isSelected: controller.recordDraft.recordMicrophone))
                .help(L("录制麦克风", "Record Microphone"))
            }

            Button {
                showOptionsPopover.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(L("选项", "Options"))
                        .font(.system(size: 11, weight: .medium))
                    Image(appSymbol: "chevron.down")
                        .font(.system(size: 9, weight: .medium))
                }
                .foregroundStyle(ScreenshotToolbarChrome.label)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(
                    Capsule()
                        .fill(showOptionsPopover ? ScreenshotToolbarChrome.buttonFillSelected : Color.primary.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
            .help(L("录屏参数与自动运镜选项", "Recording & Auto Zoom options"))
            .popover(isPresented: $showOptionsPopover, arrowEdge: .bottom) {
                recordOptionsPopover
            }

            Rectangle()
                .fill(ScreenshotToolbarChrome.panelStroke)
                .frame(width: 0.5, height: 18)

            Button {
                showOptionsPopover = false
                controller.beginRecordingFromPopover()
            } label: {
                HStack(spacing: 5) {
                    Image(appSymbol: "record.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(nsColor: .systemRed))
                    Text(L("录制", "Record"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ScreenshotToolbarChrome.label)
                }
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(Capsule().fill(Color.primary.opacity(0.10)))
            }
            .buttonStyle(ScreenshotPlainButtonStyle())
            .help(L("开始录制", "Start Recording"))

            Button {
                showOptionsPopover = false
                controller.dismissRecordPopover()
            } label: {
                Image(appSymbol: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(ScreenshotToolButtonStyle(isSelected: false))
            .help(L("取消（Esc）", "Cancel (Esc)"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .fixedSize()
        .background(
            ZStack {
                RecordHUDWindowDragView()
                ScreenshotChromeBackground(
                    shape: Capsule(),
                    isNativeCapsule: true,
                    blendingMode: .behindWindow
                )
                .allowsHitTesting(false)
            }
            .clipShape(Capsule())
        )
        .overlay(
            Capsule()
                .strokeBorder(ScreenshotToolbarChrome.panelStroke, lineWidth: 0.5)
                .allowsHitTesting(false)
        )
        .onGeometryChange(for: CGSize.self) { geometry in
            geometry.size
        } action: { newSize in
            controller.updateRecordSettingsPanelSize(newSize)
        }
        .colorScheme(PanelTheme.preferredColorScheme)
    }

    private var recordOptionsPopover: some View {
        let isMP4 = controller.recordDraft.exportFormat == .mp4
        let isUnlimited = controller.recordDraft.isUnlimited
        let durationSeconds = Int(controller.recordDraft.durationSeconds.rounded())
        let estimate = storageEstimate

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text(L("时长", "Length"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)
                RecordDurationSecondsField(
                    durationSeconds: durationBinding,
                    isUnlimited: isUnlimited,
                    format: controller.recordDraft.exportFormat
                )
                if isMP4 {
                    Button(L("不限", "Unlimited")) {
                        controller.recordDraft.durationSeconds = isUnlimited
                            ? ScreenRecordSettings.defaultDurationSeconds
                            : ScreenRecordSettings.unlimitedDurationSeconds
                    }
                    .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: isUnlimited, horizontalPadding: 8))
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                ForEach(ScreenRecordSettings.durationPresets, id: \.self) { seconds in
                    let isSelected = !isUnlimited && durationSeconds == seconds
                    Button("\(seconds)s") {
                        controller.recordDraft.durationSeconds = Double(seconds)
                    }
                    .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: isSelected, horizontalPadding: 8))
                }
            }

            Text(estimate.caption)
                .font(.system(size: 11))
                .foregroundStyle(estimate.isLarge ? Color(nsColor: .systemOrange) : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack(spacing: 6) {
                Text(L("帧率", "FPS"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)
                ForEach(ScreenRecordSettings.allowedFrameRates, id: \.self) { fps in
                    let selected = controller.recordDraft.framesPerSecond == fps
                    Button("\(fps)") {
                        controller.recordDraft.framesPerSecond = fps
                    }
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: selected, horizontalPadding: 8))
                }
            }

            HStack(spacing: 6) {
                Text(L("画质", "Quality"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)
                ForEach(ScreenRecordQuality.allCases, id: \.self) { quality in
                    let selected = controller.recordDraft.quality == quality
                    Button(quality.displayName) {
                        controller.recordDraft.quality = quality
                    }
                    .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: selected, horizontalPadding: 10))
                }
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    recordToggle(L("显示光标", "Cursor"), isOn: Binding(
                        get: { controller.recordDraft.showsCursor },
                        set: { controller.recordDraft.showsCursor = $0 }
                    ))
                    recordToggle(L("点击效果", "Click FX"), isOn: Binding(
                        get: { controller.recordDraft.showClickEffects },
                        set: { controller.recordDraft.showClickEffects = $0 }
                    ))
                }
                GridRow {
                    recordToggle(L("按键显示", "Key HUD"), isOn: Binding(
                        get: { controller.recordDraft.showKeyHUD },
                        set: { controller.recordDraft.showKeyHUD = $0 }
                    ))
                    recordToggle(L("倒计时 3-2-1", "3-2-1"), isOn: Binding(
                        get: { controller.recordDraft.countdownEnabled },
                        set: { controller.recordDraft.countdownEnabled = $0 }
                    ))
                }
            }

            if isMP4 {
                Divider()

                recordToggle(L("自动运镜", "Auto Zoom"), isOn: Binding(
                    get: { controller.recordDraft.autoZoomEnabled },
                    set: { controller.setAutoZoomEnabled($0) }
                ))

                if controller.recordDraft.autoZoomEnabled {
                    HStack(spacing: 6) {
                        Text(L("镜头", "Zoom"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 48, alignment: .leading)
                        ForEach(ScreenRecordAutoZoomIntensity.allCases, id: \.self) { intensity in
                            let selected = controller.recordDraft.autoZoomIntensity == intensity
                            Button(intensity.displayName) {
                                controller.setAutoZoomIntensity(intensity)
                            }
                            .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: selected))
                        }
                    }

                    HStack(spacing: 6) {
                        Text(L("灵敏度", "Sens."))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 48, alignment: .leading)
                        ForEach(ScreenRecordAutoZoomSensitivity.allCases, id: \.self) { sensitivity in
                            let selected = controller.recordDraft.autoZoomSensitivity == sensitivity
                            Button(sensitivity.displayName) {
                                controller.setAutoZoomSensitivity(sensitivity)
                            }
                            .buttonStyle(ScreenshotChoiceButtonStyle(isSelected: selected))
                        }
                    }
                }

                if controller.showsAutoZoomTip {
                    RecordAutoZoomTipView(controller: controller)
                }
            }
        }
        .padding(14)
        .frame(width: 320)
        .colorScheme(PanelTheme.preferredColorScheme)
    }

    private func recordToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var durationBinding: Binding<Double> {
        Binding(
            get: { controller.recordDraft.durationSeconds },
            set: {
                controller.recordDraft.durationSeconds = ScreenRecordSettings.clampDuration(
                    $0,
                    format: controller.recordDraft.exportFormat
                )
            }
        )
    }

    private var storageEstimate: ScreenRecordStorageEstimate {
        let selection = controller.selection
        let selCenter = selection.map { NSPoint(x: $0.midX, y: $0.midY) }
        let screen = selCenter.flatMap { center in NSScreen.screens.first(where: { $0.frame.contains(center) }) }
            ?? NSScreen.screens.first(where: { $0.frame == controller.screenFrame })
            ?? NSScreen.screens.first(where: { $0.frame.intersects(controller.screenFrame) })
            ?? NSScreen.main
        return ScreenRecordStorageEstimate.estimate(
            settings: controller.recordDraft,
            pointWidth: selection?.width ?? 0,
            pointHeight: selection?.height ?? 0,
            backingScale: Double(screen?.backingScaleFactor ?? 2)
        )
    }
}

private struct RecordAutoZoomTipView: View {
    @ObservedObject var controller: ScreenshotCaptureController
    @ObservedObject private var themeController = PanelThemeController.shared

    var body: some View {
        let _ = themeController.revision
        HStack(alignment: .top, spacing: 8) {
            Image(appSymbol: "sparkles")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(PanelDesign.accent)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("新功能：自动运镜", "New: Auto Zoom"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ScreenshotToolbarChrome.label)
                Text(L("录完按点击位置自动推拉镜头（仅 MP4），也可在设置中开启。", "Automatically zooms and pans toward clicks after recording (MP4 only). Also configurable in Settings."))
                    .font(.system(size: 10))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(L("试试", "Try")) {
                controller.enableAutoZoomFromTip()
            }
            .buttonStyle(ScreenshotToolButtonStyle(isSelected: true, isSquare: false))
            Button {
                controller.dismissAutoZoomTip()
            } label: {
                Image(appSymbol: "xmark")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
            }
            .buttonStyle(.plain)
            .help(L("不再提示", "Don't show again"))
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
        )
    }
}

private struct RecordDurationSecondsField: View {
    @Binding var durationSeconds: Double
    var isUnlimited: Bool
    var format: ScreenRecordFileFormat
    @ObservedObject private var themeController = PanelThemeController.shared
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let _ = themeController.revision
        HStack(spacing: 4) {
            TextField(L("秒", "sec"), text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(ScreenshotToolbarChrome.label)
                .multilineTextAlignment(.trailing)
                .frame(width: 52)
                .focused($isFocused)
                .onSubmit { commit() }
                .onChange(of: isFocused) { _, focused in
                    if focused && isUnlimited {
                        draft = ""
                    } else if !focused {
                        commit()
                    }
                }
                .onChange(of: draft) { _, _ in
                    applyDraftIfValid()
                }
                .onChange(of: durationSeconds) { _, value in
                    let label = Self.label(for: value, format: format)
                    if !isFocused || Int(draft) != Int(value.rounded()) {
                        draft = label
                    }
                }
            if !isUnlimited {
                Text("s")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            PanelChromeShape(role: .control, corner: 7)
                .fill(ScreenshotToolbarChrome.buttonFill)
        )
        .overlay(
            PanelChromeBorder(
                role: .control,
                color: isFocused ? PanelDesign.accent : ScreenshotToolbarChrome.panelStroke,
                calibrationColor: PanelDesign.accent,
                corner: 7
            )
        )
        .onAppear {
            draft = Self.label(for: durationSeconds, format: format)
        }
    }

    private func applyDraftIfValid() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed) else { return }
        let next = ScreenRecordSettings.clampDuration(Double(value), format: format)
        if durationSeconds != next {
            durationSeconds = next
        }
    }

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Double(trimmed), value.isFinite {
            durationSeconds = ScreenRecordSettings.clampDuration(value.rounded(), format: format)
        }
        draft = Self.label(for: durationSeconds, format: format)
    }

    private static func label(for value: Double, format: ScreenRecordFileFormat) -> String {
        let clamped = ScreenRecordSettings.clampDuration(value, format: format)
        if format == .mp4 && clamped == ScreenRecordSettings.unlimitedDurationSeconds {
            return "∞"
        }
        return "\(Int(clamped.rounded()))"
    }
}

private struct ScreenshotToolbarInteractionChrome<Content: View>: View {
    @ObservedObject var interactionState: ScreenshotAnnotationInteractionState
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .opacity(interactionState.isToolbarDimmedForInteraction ? 0.15 : 1.0)
            .allowsHitTesting(!interactionState.isToolbarDimmedForInteraction)
            .animation(.easeOut(duration: 0.12), value: interactionState.isToolbarDimmedForInteraction)
    }
}

private enum ScreenshotToolbarLayout {
    static let minimumWidth: CGFloat = 340
    static let screenMargin: CGFloat = 12
}

/// 截图/录屏悬浮工具条与 HUD 的统一背景：macOS 26+ 使用无染色原生 `.glassEffect(.regular)`，
/// macOS 15 使用纯正 AppKit `NSVisualEffectView`（`.hudWindow` / `.popover`）。
struct ScreenshotChromeBackground<S: Shape>: View {
    let shape: S
    var nativeCornerRadius: CGFloat? = nil
    var isNativeCapsule: Bool = false
    var opacityMultiplier: Double = 1.0
    var blendingMode: NSVisualEffectView.BlendingMode = .withinWindow

    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let _ = themeController.revision
        if reduceTransparency {
            shape.fill(Color(nsColor: .windowBackgroundColor))
        } else if #available(macOS 26.0, *), PanelTheme.effectiveNativeGlass(reduceTransparency: reduceTransparency) {
            if isNativeCapsule {
                Color.clear
                    .glassEffect(.regular, in: Capsule())
            } else if let radius = nativeCornerRadius {
                Color.clear
                    .glassEffect(
                        .regular,
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                    )
            } else {
                Color.clear
                    .glassEffect(.regular, in: shape)
            }
        } else {
            NativeVisualEffectBackground(
                material: PanelDesign.isDark ? .hudWindow : .popover,
                blendingMode: blendingMode,
                appearance: PanelTheme.nsAppearance
            )
            .clipShape(shape)
        }
    }
}

/// Pure Apple system semantics for screenshot & recording floating chrome.
enum ScreenshotToolbarChrome {
    static var isLight: Bool { !PanelDesign.isDark }
    static var panelFill: Color { Color(nsColor: .windowBackgroundColor) }
    static var panelStroke: Color { Color(nsColor: .separatorColor) }
    static var chipFill: Color { Color.primary.opacity(0.06) }
    static var label: Color { Color.primary }
    static var labelMuted: Color { Color.secondary }
    static var buttonFill: Color { Color.clear }
    static var buttonFillHover: Color { Color.primary.opacity(0.08) }
    static var buttonFillPressed: Color { Color.primary.opacity(0.14) }
    static var buttonFillSelected: Color { Color.primary.opacity(0.14) }
    static var buttonStrokeSelected: Color { Color.primary.opacity(0.14) }
    static var trackIdle: Color { Color.primary.opacity(0.18) }
    static var swatchRing: Color { Color(nsColor: .separatorColor) }
    static var swatchRingSelected: Color { Color.primary }

    static func shadowColor(regularOpacity: Double) -> Color {
        isLight
            ? Color.black.opacity(min(0.16, regularOpacity * 0.45))
            : Color.black.opacity(regularOpacity)
    }

    static func buttonStroke(isSelected: Bool) -> Color {
        isSelected ? buttonStrokeSelected : Color.clear
    }
}

private extension ScreenshotAnnotationColor {
    var swiftUIColor: Color {
        let rgb = self.rgb
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }
}

/// Apple 原生风格紧凑数值调节框：支持直接输入整数、图标左右拖动、微调上下步进与外部滚轮同步。
private struct ScreenshotNumericControl: View {
    let icon: ScreenshotToolbarIcon
    let value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var suffix: String = ""
    let helpText: String
    let onChange: (Int) -> Void

    @State private var textValue: String = ""
    @State private var dragStartValue: Int?
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: icon.resolvedSystemName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                .frame(width: 14, height: 14)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { drag in
                            if dragStartValue == nil {
                                dragStartValue = value
                                isFocused = false
                            }
                            let deltaSteps = Int((drag.translation.width / 4.0).rounded())
                            let base = dragStartValue ?? value
                            let clamped = min(max(base + deltaSteps * step, range.lowerBound), range.upperBound)
                            if clamped != value {
                                onChange(clamped)
                            }
                        }
                        .onEnded { _ in
                            dragStartValue = nil
                        }
                )

            HStack(spacing: 0) {
                TextField("", text: $textValue)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(ScreenshotToolbarChrome.label)
                    .frame(width: suffix.isEmpty ? 22 : 24)
                    .focused($isFocused)
                    .onSubmit {
                        commitText()
                        isFocused = false
                    }
                    .onChange(of: isFocused) { _, focused in
                        if focused {
                            textValue = "\(value)"
                        } else {
                            commitText()
                        }
                    }

                if !suffix.isEmpty {
                    Text(suffix)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                }
            }

            VStack(spacing: 0) {
                Button {
                    isFocused = false
                    onChange(min(value + step, range.upperBound))
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 7.5, weight: .semibold))
                        .frame(width: 14, height: 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScreenshotPlainButtonStyle())
                .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                .disabled(value >= range.upperBound)
                .opacity(value >= range.upperBound ? 0.3 : 1)

                Button {
                    isFocused = false
                    onChange(max(value - step, range.lowerBound))
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .semibold))
                        .frame(width: 14, height: 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScreenshotPlainButtonStyle())
                .foregroundStyle(ScreenshotToolbarChrome.labelMuted)
                .disabled(value <= range.lowerBound)
                .opacity(value <= range.lowerBound ? 0.3 : 1)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 3)
        .frame(height: 22)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(PanelDesign.isDark ? 0.10 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isFocused ? Color.accentColor.opacity(0.8) : Color.primary.opacity(0.10),
                    lineWidth: isFocused ? 1 : 0.5
                )
        )
        .help(helpText)
        .onAppear {
            textValue = "\(value)"
        }
        .onChange(of: value) { _, newValue in
            if !isFocused {
                textValue = "\(newValue)"
            }
        }
    }

    private func commitText() {
        let trimmed = textValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = Int(trimmed) {
            let clamped = min(max(parsed, range.lowerBound), range.upperBound)
            if clamped != value {
                onChange(clamped)
            }
            textValue = "\(clamped)"
        } else {
            textValue = "\(value)"
        }
    }
}

/// ColorWell 弹出面板：上方 8 色预设圆点 + 可编辑 HEX 数值框，下方内嵌色盘与亮度条。
private struct ScreenshotColorPopover: View {
    @ObservedObject var controller: ScreenshotCaptureController
    @ObservedObject private var themeController = PanelThemeController.shared
    @State private var hexInput: String = ""
    @FocusState private var isHexFocused: Bool

    var body: some View {
        let _ = themeController.revision
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 4), count: 8), spacing: 6) {
                ForEach(controller.annotationColorSwatches) { color in
                    let isSelected = controller.annotationColor == color
                    Button {
                        isHexFocused = false
                        controller.updateAnnotationColor(color)
                    } label: {
                        ZStack {
                            if isSelected {
                                Circle()
                                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
                                    .frame(width: 20, height: 20)
                            }
                            Circle()
                                .fill(color.swiftUIColor)
                                .frame(width: 14, height: 14)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5)
                                )
                        }
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(color.title)
                }
            }

            HStack(spacing: 6) {
                Text("HEX")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                TextField("#FF3B30", text: $hexInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .focused($isHexFocused)
                    .onSubmit {
                        commitHex()
                        isHexFocused = false
                    }
                    .onChange(of: isHexFocused) { _, focused in
                        if !focused {
                            commitHex()
                        }
                    }

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(controller.annotationColor.swiftUIColor)
                    .frame(width: 22, height: 18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5)
                    )
            }

            Divider()

            ScreenshotColorWheel(initial: controller.annotationColor) { color in
                isHexFocused = false
                controller.pickCustomAnnotationColor(color)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
        .frame(width: 212)
        .colorScheme(PanelTheme.preferredColorScheme)
        .onAppear {
            hexInput = controller.annotationColor.hexString
        }
        .onChange(of: controller.annotationColor) { _, next in
            if !isHexFocused {
                hexInput = next.hexString
            }
        }
    }

    private func commitHex() {
        var cleaned = hexInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !cleaned.isEmpty, !cleaned.hasPrefix("#") {
            cleaned = "#" + cleaned
        }
        if let parsed = ScreenshotAnnotationColor(string: cleaned) {
            controller.updateAnnotationColor(parsed)
            hexInput = parsed.hexString
        } else {
            hexInput = controller.annotationColor.hexString
        }
    }
}

/// 色盘：圆周方向是色相、半径方向是饱和度，下面一条亮度滑块。
/// 拖动时只更新预览，松手才提交（改色会进撤销记录，不能每动一下记一次）。
private struct ScreenshotColorWheel: View {
    static let hueStops: [Color] = stride(from: 0.0, through: 1.0, by: 1.0 / 6).map {
        Color(hue: $0, saturation: 1, brightness: 1)
    }

    var initial: ScreenshotAnnotationColor
    var commit: (ScreenshotAnnotationColor) -> Void

    @State private var hue: Double = 0
    @State private var saturation: Double = 1
    @State private var brightness: Double = 1

    private let diameter: CGFloat = 148

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(AngularGradient(colors: Self.hueStops, center: .center, angle: .degrees(0)))
                Circle()
                    .fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: diameter / 2))
                Circle()
                    .fill(Color.black.opacity(1 - brightness))
                Circle()
                    .stroke(Color.white, lineWidth: 2)
                    .background(Circle().fill(currentColor))
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.35), radius: 1.5)
                    .offset(knobOffset)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { pick(at: $0.location) }
                    .onEnded { pick(at: $0.location); commit(selectedColor) }
            )

            HStack(spacing: 8) {
                Image(appSymbol: "sun.min")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelDesign.textMuted)
                Slider(value: $brightness, in: 0.05...1) { editing in
                    if !editing { commit(selectedColor) }
                }
                .controlSize(.small)
                .tint(PanelDesign.accent)
            }
            .frame(width: diameter)
        }
        .onAppear {
            sync(from: initial)
        }
        .onChange(of: initial) { _, next in
            sync(from: next)
        }
    }

    private func sync(from color: ScreenshotAnnotationColor) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        let rgb = color.rgb
        NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        hue = h
        saturation = s
        brightness = max(b, 0.05)
    }

    private var currentColor: Color { Color(hue: hue, saturation: saturation, brightness: brightness) }

    private var selectedColor: ScreenshotAnnotationColor {
        let color = NSColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1).usingColorSpace(.sRGB)
            ?? NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        return ScreenshotAnnotationColor(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
    }

    private var knobOffset: CGSize {
        // AngularGradient 从正右方（0°）顺时针走，屏幕 y 向下。
        let angle = hue * 2 * .pi
        let radius = saturation * diameter / 2
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius)
    }

    private func pick(at location: CGPoint) {
        let dx = location.x - diameter / 2
        let dy = location.y - diameter / 2
        var angle = atan2(dy, dx)
        if angle < 0 { angle += 2 * .pi }
        hue = angle / (2 * .pi)
        saturation = min(hypot(dx, dy) / (diameter / 2), 1)
    }
}

/// 线型与弧度按钮里的小样，复用导出时的几何。
private struct ScreenshotStrokeSample: View {
    enum Kind {
        case line(ScreenshotLineStyle)
        case curvedArrow

        var isLine: Bool {
            if case .line = self { return true }
            return false
        }
    }

    var kind: Kind

    var body: some View {
        Canvas { context, size in
            let lineWidth: CGFloat = 1.5
            switch kind {
            case let .line(style):
                let start = CGPoint(x: 3, y: size.height / 2)
                let end = CGPoint(x: size.width - 3, y: size.height / 2)
                var path = Path()
                if style == .wavy {
                    let points = ScreenshotLineGeometry.wavePoints(
                        startX: start.x,
                        startY: start.y,
                        endX: end.x,
                        endY: end.y,
                        lineWidth: 1
                    )
                    path.addLines(points.map { CGPoint(x: $0.x, y: $0.y) })
                } else {
                    path.move(to: start)
                    path.addLine(to: end)
                }
                context.stroke(
                    path,
                    with: .foreground,
                    style: StrokeStyle(
                        lineWidth: lineWidth,
                        lineCap: .round,
                        lineJoin: .round,
                        dash: style == .dashed ? [2, 3] : []
                    )
                )
            case .curvedArrow:
                let start = CGPoint(x: 1.5, y: size.height - 1.5)
                let end = CGPoint(x: size.width - 1, y: size.height - 1.5)
                let control = ScreenshotCurvedArrowGeometry.controlPoint(
                    startX: start.x,
                    startY: start.y,
                    endX: end.x,
                    endY: end.y,
                    curvature: 0.6
                )
                guard let arrow = ScreenshotArrowGeometry.layout(
                    startX: control.x,
                    startY: control.y,
                    endX: end.x,
                    endY: end.y,
                    headLength: 4.5
                ) else { return }
                var shaft = Path()
                shaft.move(to: start)
                shaft.addQuadCurve(
                    to: CGPoint(x: arrow.shaftEnd.x, y: arrow.shaftEnd.y),
                    control: CGPoint(x: control.x, y: control.y)
                )
                context.stroke(shaft, with: .foreground, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                var head = Path()
                head.move(to: CGPoint(x: arrow.tip.x, y: arrow.tip.y))
                head.addLine(to: CGPoint(x: arrow.left.x, y: arrow.left.y))
                head.addLine(to: CGPoint(x: arrow.right.x, y: arrow.right.y))
                head.closeSubpath()
                context.fill(head, with: .foreground)
            }
        }
        .frame(width: kind.isLine ? 18 : 16, height: 10)
    }
}

private struct ScreenshotCompactToggle: View {
    @Binding var isOn: Bool
    var accessibilityTitle = ""
    @ObservedObject private var themeController = PanelThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let width: CGFloat = 20
    private let height: CGFloat = 12
    private let knob: CGFloat = 8

    var body: some View {
        let _ = themeController.revision
        Button {
            isOn.toggle()
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? PanelDesign.accent : ScreenshotToolbarChrome.trackIdle)
                    .frame(width: width, height: height)
                Circle()
                    .fill(Color.white)
                    .frame(width: knob, height: knob)
                    .padding(.horizontal, 2)
            }
            .frame(width: width, height: height)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(ScreenshotPlainButtonStyle())
        .frame(width: width, height: height)
        .fixedSize()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isOn)
        .accessibilityLabel(accessibilityTitle.isEmpty ? L("阴影", "Shadow") : accessibilityTitle)
        .accessibilityValue(isOn ? L("开", "On") : L("关", "Off"))
    }
}

private struct ScreenshotPlainButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private enum ScreenshotToolButtonRole {
    case standard
    case primaryConfirm
    case subtleCancel
}

private struct ScreenshotToolButtonStyle: ButtonStyle {
    var isSelected: Bool
    var isSquare = true
    var role: ScreenshotToolButtonRole = .standard

    func makeBody(configuration: Configuration) -> some View {
        ScreenshotToolButtonBody(
            configuration: configuration,
            isSelected: isSelected,
            isSquare: isSquare,
            role: role
        )
    }
}

/// 截图工具按钮外观。放进独立视图里订阅主题，避免 ButtonStyle 缓存旧边框和底色。
private struct ScreenshotToolButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let isSquare: Bool
    let role: ScreenshotToolButtonRole

    @ObservedObject private var themeController = PanelThemeController.shared
    @State private var isHovering = false

    var body: some View {
        let _ = themeController.revision
        let isDark = PanelDesign.isDark
        let fill: Color = {
            switch role {
            case .primaryConfirm:
                if configuration.isPressed { return ScreenshotToolbarChrome.buttonFillPressed }
                if isHovering { return ScreenshotToolbarChrome.buttonFillHover }
                return Color.clear
            case .subtleCancel:
                if configuration.isPressed { return ScreenshotToolbarChrome.buttonFillPressed }
                if isHovering { return ScreenshotToolbarChrome.buttonFillHover }
                return Color.clear
            case .standard:
                if configuration.isPressed { return ScreenshotToolbarChrome.buttonFillPressed }
                if isSelected { return Color.accentColor.opacity(isDark ? 0.28 : 0.18) }
                if isHovering { return ScreenshotToolbarChrome.buttonFillHover }
                return Color.clear
            }
        }()

        let foreground: Color = {
            switch role {
            case .primaryConfirm:
                return isHovering ? ScreenshotToolbarChrome.label : ScreenshotToolbarChrome.label.opacity(0.92)
            case .subtleCancel:
                return isHovering ? ScreenshotToolbarChrome.label : ScreenshotToolbarChrome.labelMuted
            case .standard:
                if isSelected { return Color.accentColor }
                return isHovering ? ScreenshotToolbarChrome.label : ScreenshotToolbarChrome.label.opacity(0.88)
            }
        }()

        let stroke: Color = {
            switch role {
            case .primaryConfirm, .subtleCancel:
                return Color.clear
            case .standard:
                return isSelected ? Color.accentColor.opacity(0.42) : Color.clear
            }
        }()

        configuration.label
            .lineLimit(1)
            .fixedSize(horizontal: !isSquare, vertical: false)
            .foregroundStyle(foreground)
            .padding(.horizontal, isSquare ? 0 : 8)
            .frame(width: isSquare ? 28 : nil, height: 28, alignment: .center)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 0.5)
            )
            .onHover { isHovering = $0 }
    }
}

private struct ScreenshotChoiceButtonStyle: ButtonStyle {
    var isSelected: Bool
    var horizontalPadding: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        ScreenshotChoiceButtonBody(
            configuration: configuration,
            isSelected: isSelected,
            horizontalPadding: horizontalPadding
        )
    }
}

private struct ScreenshotChoiceButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let horizontalPadding: CGFloat

    @State private var isHovering = false

    var body: some View {
        let fill: Color = {
            if configuration.isPressed {
                return ScreenshotToolbarChrome.buttonFillPressed
            }
            if isSelected {
                return ScreenshotToolbarChrome.buttonFillSelected
            }
            if isHovering {
                return ScreenshotToolbarChrome.buttonFillHover
            }
            return Color.clear
        }()

        configuration.label
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? ScreenshotToolbarChrome.label : ScreenshotToolbarChrome.labelMuted)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(fill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected ? ScreenshotToolbarChrome.buttonStrokeSelected : Color.clear,
                        lineWidth: 0.5
                    )
            )
            .onHover { isHovering = $0 }
    }
}

private struct ScreenshotChipSurface: ViewModifier {
    var role: PanelShapeRole = .capsule
    var corner: CGFloat = 6

    func body(content: Content) -> some View {
        content
            .background(
                PanelChromeShape(role: role, corner: corner)
                    .fill(ScreenshotToolbarChrome.chipFill)
            )
            .clipShape(PanelChromeShape(role: role, corner: corner))
    }
}

private extension View {
    func screenshotChipSurface(
        role: PanelShapeRole = .capsule,
        corner: CGFloat = 6
    ) -> some View {
        modifier(ScreenshotChipSurface(role: role, corner: corner))
    }
}
