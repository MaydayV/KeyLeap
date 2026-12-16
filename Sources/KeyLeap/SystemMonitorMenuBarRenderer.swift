import AppKit
import KeyLeapCore

/// 将系统监控状态绘制为自适应深浅色菜单栏的 Retina 模板图标（含双行紧凑网速与迷你图表）。
@MainActor
enum SystemMonitorMenuBarRenderer {
    private static let canvasHeight: CGFloat = 22
    private static let brandDimension: CGFloat = 18

    private struct PreparedSymbol: Sendable {
        let cgImage: CGImage
        let size: NSSize
    }

    private static var symbolCache: [String: PreparedSymbol] = [:]

    private enum RenderSegment: Sendable {
        case iconAndText(symbol: PreparedSymbol?, text: String, spacing: CGFloat)
        case miniBarsAndText(samples: [Double], fallbackPercent: Double, text: String)
        case miniRingAndText(progress: Double, text: String)
        case dualLineNetwork(up: String, down: String, width: CGFloat)
        case textOnly(String)
    }

    static func renderImage(
        settings: SystemMonitorSettings,
        snapshot: SystemMonitorSnapshot,
        brandImage: NSImage?
    ) -> NSImage? {
        renderImage(
            payload: SystemMonitorMenuBarPayload(settings: settings, snapshot: snapshot),
            brandImage: brandImage
        )
    }

    static func renderImage(
        payload: SystemMonitorMenuBarPayload,
        brandImage: NSImage?
    ) -> NSImage? {
        guard payload.showCPU || payload.showRAM || payload.showNetwork || payload.showDisk else {
            return nil
        }

        let brandCG: CGImage? = brandImage.flatMap { source in
            var rect = NSRect(x: 0, y: 0, width: brandDimension, height: brandDimension)
            return source.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        }

        let valueAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: NSColor.black
        ]
        let upAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .medium),
            .foregroundColor: NSColor.black
        ]
        let downAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .semibold),
            .foregroundColor: NSColor.black
        ]

        var segments: [RenderSegment] = []

        if payload.showCPU {
            let pctText = "\(payload.cpuPercent)%"
            switch payload.labelStyle {
            case .iconAndValue:
                segments.append(.iconAndText(
                    symbol: prepareSymbol("cpu", pointSize: 11, weight: .medium),
                    text: pctText,
                    spacing: 2.5
                ))
            case .miniCharts:
                segments.append(.miniBarsAndText(
                    samples: payload.cpuBarLevels.map { Double($0) * 5.0 },
                    fallbackPercent: Double(payload.cpuPercent),
                    text: pctText
                ))
            case .compact:
                segments.append(.textOnly(pctText))
            }
        }

        if payload.showRAM {
            let pctText = "\(payload.ramPercent)%"
            switch payload.labelStyle {
            case .iconAndValue:
                segments.append(.iconAndText(
                    symbol: prepareSymbol("memorychip", pointSize: 11, weight: .medium),
                    text: pctText,
                    spacing: 2.5
                ))
            case .miniCharts:
                segments.append(.miniRingAndText(
                    progress: Double(payload.ramRingStep) * 0.05,
                    text: pctText
                ))
            case .compact:
                segments.append(.textOnly(pctText))
            }
        }

        if payload.showNetwork {
            let wUp = (payload.networkUpText as NSString).size(withAttributes: upAttrs).width
            let wDown = (payload.networkDownText as NSString).size(withAttributes: downAttrs).width
            let slotWidth = ceil(max(36, max(wUp, wDown)))
            segments.append(.dualLineNetwork(up: payload.networkUpText, down: payload.networkDownText, width: slotWidth))
        }

        if payload.showDisk {
            switch payload.labelStyle {
            case .iconAndValue:
                segments.append(.iconAndText(
                    symbol: prepareSymbol("internaldrive", pointSize: 11, weight: .medium),
                    text: payload.diskFreeText,
                    spacing: 2.5
                ))
            case .miniCharts:
                segments.append(.miniRingAndText(
                    progress: Double(payload.diskRingStep) * 0.05,
                    text: payload.diskFreeText
                ))
            case .compact:
                segments.append(.textOnly(payload.diskFreeText))
            }
        }

        guard !segments.isEmpty else { return nil }

        let segmentWidths: [CGFloat] = segments.map { segment in
            switch segment {
            case let .iconAndText(symbol, text, spacing):
                let symW = symbol?.size.width ?? 0
                let gap = symbol == nil ? 0 : spacing
                let txtW = ceil((text as NSString).size(withAttributes: valueAttrs).width)
                return ceil(symW + gap + txtW)
            case let .miniBarsAndText(_, _, text):
                let txtW = ceil((text as NSString).size(withAttributes: valueAttrs).width)
                return ceil(16 + 3 + txtW)
            case let .miniRingAndText(_, text):
                let txtW = ceil((text as NSString).size(withAttributes: valueAttrs).width)
                return ceil(13 + 3 + txtW)
            case let .dualLineNetwork(_, _, width):
                return width
            case let .textOnly(text):
                return ceil((text as NSString).size(withAttributes: valueAttrs).width)
            }
        }

        let leadingWidth: CGFloat = brandCG != nil ? (brandDimension + 6) : 0
        let totalSegmentsWidth = segmentWidths.reduce(0, +)
        let gapsWidth = CGFloat(max(0, segments.count - 1)) * 7
        let totalWidth = max(22, leadingWidth + totalSegmentsWidth + gapsWidth)

        let image = NSImage(size: NSSize(width: totalWidth, height: canvasHeight), flipped: false) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            var cursorX: CGFloat = 0

            if let brandCG {
                let brandRect = CGRect(
                    x: cursorX,
                    y: (canvasHeight - brandDimension) * 0.5,
                    width: brandDimension,
                    height: brandDimension
                )
                cg.draw(brandCG, in: brandRect)
                cursorX += brandDimension + 6
            }

            let valFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
            let valAttrs: [NSAttributedString.Key: Any] = [
                .font: valFont,
                .foregroundColor: NSColor.black
            ]
            let upFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .medium)
            let downFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .semibold)
            let upStrAttrs: [NSAttributedString.Key: Any] = [
                .font: upFont,
                .foregroundColor: NSColor.black
            ]
            let downStrAttrs: [NSAttributedString.Key: Any] = [
                .font: downFont,
                .foregroundColor: NSColor.black
            ]

            for (index, segment) in segments.enumerated() {
                if index > 0 {
                    cursorX += 7
                }
                let segW = segmentWidths[index]

                switch segment {
                case let .iconAndText(symbol, text, spacing):
                    var localX = cursorX
                    if let symbol {
                        let symRect = CGRect(
                            x: localX,
                            y: (canvasHeight - symbol.size.height) * 0.5,
                            width: symbol.size.width,
                            height: symbol.size.height
                        )
                        cg.draw(symbol.cgImage, in: symRect)
                        localX += symbol.size.width + spacing
                    }
                    let txtSize = (text as NSString).size(withAttributes: valAttrs)
                    let txtY = (canvasHeight - txtSize.height) * 0.5
                    (text as NSString).draw(at: NSPoint(x: localX, y: txtY), withAttributes: valAttrs)

                case let .miniBarsAndText(samples, fallbackPercent, text):
                    drawMiniBarChart(
                        samples: samples,
                        fallbackPercent: fallbackPercent,
                        in: CGRect(x: cursorX, y: (canvasHeight - 12) * 0.5, width: 16, height: 12),
                        context: cg
                    )
                    let txtSize = (text as NSString).size(withAttributes: valAttrs)
                    let txtY = (canvasHeight - txtSize.height) * 0.5
                    (text as NSString).draw(at: NSPoint(x: cursorX + 19, y: txtY), withAttributes: valAttrs)

                case let .miniRingAndText(progress, text):
                    drawMiniRing(
                        progress: progress,
                        in: CGRect(x: cursorX, y: (canvasHeight - 13) * 0.5, width: 13, height: 13),
                        context: cg
                    )
                    let txtSize = (text as NSString).size(withAttributes: valAttrs)
                    let txtY = (canvasHeight - txtSize.height) * 0.5
                    (text as NSString).draw(at: NSPoint(x: cursorX + 16, y: txtY), withAttributes: valAttrs)

                case let .dualLineNetwork(up, down, width):
                    let upW = (up as NSString).size(withAttributes: upStrAttrs).width
                    let downW = (down as NSString).size(withAttributes: downStrAttrs).width
                    (up as NSString).draw(
                        at: NSPoint(x: cursorX + width - upW, y: 11.2),
                        withAttributes: upStrAttrs
                    )
                    (down as NSString).draw(
                        at: NSPoint(x: cursorX + width - downW, y: 1.2),
                        withAttributes: downStrAttrs
                    )

                case let .textOnly(text):
                    let txtSize = (text as NSString).size(withAttributes: valAttrs)
                    let txtY = (canvasHeight - txtSize.height) * 0.5
                    (text as NSString).draw(at: NSPoint(x: cursorX, y: txtY), withAttributes: valAttrs)
                }

                cursorX += segW
            }

            return true
        }
        image.isTemplate = true
        return image
    }

    private static func prepareSymbol(
        _ name: String,
        pointSize: CGFloat,
        weight: NSFont.Weight
    ) -> PreparedSymbol? {
        let key = "\(name):\(pointSize):\(weight.rawValue)"
        if let cached = symbolCache[key] {
            return cached
        }
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else {
            return nil
        }
        var rect = NSRect(origin: .zero, size: sym.size)
        guard let cg = sym.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        let prepared = PreparedSymbol(cgImage: cg, size: rect.size)
        symbolCache[key] = prepared
        return prepared
    }

    private static func drawMiniBarChart(
        samples: [Double],
        fallbackPercent: Double,
        in rect: CGRect,
        context: CGContext
    ) {
        let barCount = 5
        let recent: [Double] = if samples.count >= barCount {
            Array(samples.suffix(barCount))
        } else {
            Array(repeating: 0.0, count: barCount - samples.count) + (samples.isEmpty ? [fallbackPercent] : samples)
        }
        let spacing: CGFloat = 1
        let barWidth = (rect.width - CGFloat(barCount - 1) * spacing) / CGFloat(barCount)

        context.saveGState()
        context.setFillColor(NSColor.black.withAlphaComponent(0.24).cgColor)
        let border = CGPath(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), cornerWidth: 2, cornerHeight: 2, transform: nil)
        context.setStrokeColor(NSColor.black.withAlphaComponent(0.35).cgColor)
        context.setLineWidth(0.75)
        context.addPath(border)
        context.strokePath()

        context.setFillColor(NSColor.black.cgColor)
        let inner = rect.insetBy(dx: 1.5, dy: 1.5)
        let innerBarW = (inner.width - CGFloat(barCount - 1) * spacing) / CGFloat(barCount)
        for (idx, value) in recent.prefix(barCount).enumerated() {
            let ratio = min(1, max(0.14, value / 100.0))
            let h = inner.height * CGFloat(ratio)
            let x = inner.minX + CGFloat(idx) * (innerBarW + spacing)
            let barRect = CGRect(x: x, y: inner.minY, width: max(1.5, innerBarW), height: h)
            let barPath = CGPath(roundedRect: barRect, cornerWidth: 0.6, cornerHeight: 0.6, transform: nil)
            context.addPath(barPath)
            context.fillPath()
        }
        _ = barWidth
        context.restoreGState()
    }

    private static func drawMiniRing(
        progress: Double,
        in rect: CGRect,
        context: CGContext
    ) {
        let clamped = min(1, max(0, progress.isFinite ? progress : 0))
        let lineWidth: CGFloat = 2.0
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = (min(rect.width, rect.height) - lineWidth) * 0.5

        context.saveGState()
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)

        context.setStrokeColor(NSColor.black.withAlphaComponent(0.24).cgColor)
        context.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.strokePath()

        if clamped > 0.01 {
            context.setStrokeColor(NSColor.black.cgColor)
            let start = CGFloat.pi / 2
            let end = start - CGFloat(clamped) * (.pi * 2)
            context.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: true)
            context.strokePath()
        }
        context.restoreGState()
    }
}
