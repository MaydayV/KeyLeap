import AppKit
import KeyLeapCore
import SwiftUI
import UniformTypeIdentifiers

/// macOS ⌘⇧4 / CleanShot-style floating post-capture quick-drag thumbnail shelf.
/// Displays the most recent copied/saved capture in the bottom-right corner with native
/// file drag-out plus one-click Copy, Pin, Save, and Close actions.
@MainActor
final class ScreenshotThumbnailShelf {
    static let shared = ScreenshotThumbnailShelf()

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var tempFileURL: URL?
    private var currentPNGData: Data?
    private var currentImage: NSImage?
    private weak var currentScreen: NSScreen?
    private var isHovered = false
    private let state = ShelfState()

    @MainActor
    final class ShelfState: ObservableObject {
        @Published var image: NSImage?
        @Published var copiedFeedback = false
        var dragURL: URL?
    }

    private init() {}

    func present(pngData: Data, screen: NSScreen?) {
        guard let image = NSImage(data: pngData) else { return }
        dismiss(clearFileOnly: false)

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(AppIdentity.filePrefix)-Capture-\(UUID().uuidString).png")
        do {
            try pngData.write(to: tempURL, options: [.atomic])
        } catch {
            return
        }

        currentPNGData = pngData
        currentImage = image
        currentScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        tempFileURL = tempURL
        state.image = image
        state.copiedFeedback = false
        state.dragURL = tempURL
        isHovered = false

        let shelfSize = NSSize(width: 224, height: 158)
        let targetFrame = (currentScreen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800))
        let panelOrigin = NSPoint(
            x: targetFrame.maxX - shelfSize.width - 16,
            y: targetFrame.minY + 16
        )
        let contentRect = NSRect(origin: panelOrigin, size: shelfSize)

        let panel = NSPanel(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false

        let hosting = NSHostingView(
            rootView: ScreenshotThumbnailShelfView(
                state: state,
                onHoverChanged: { [weak self] hovering in
                    self?.handleHoverChanged(hovering)
                },
                onCopy: { [weak self] in
                    self?.copyToPasteboard()
                },
                onPin: { [weak self] in
                    self?.pinAndDismiss()
                },
                onSave: { [weak self] in
                    self?.saveAndDismiss()
                },
                onDismiss: { [weak self] in
                    self?.dismiss()
                }
            )
        )
        hosting.frame = NSRect(origin: .zero, size: shelfSize)
        panel.contentView = hosting
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 1
        }

        self.panel = panel
        scheduleAutoDismiss(after: 6.0)
    }

    func dismiss(clearFileOnly: Bool = false) {
        dismissTask?.cancel()
        dismissTask = nil
        if let panel {
            panel.orderOut(nil)
            panel.close()
        }
        panel = nil
        if let tempFileURL {
            try? FileManager.default.removeItem(at: tempFileURL)
        }
        tempFileURL = nil
        if !clearFileOnly {
            currentPNGData = nil
            currentImage = nil
            currentScreen = nil
            state.image = nil
            state.dragURL = nil
            state.copiedFeedback = false
        }
    }

    private func handleHoverChanged(_ hovering: Bool) {
        isHovered = hovering
        if hovering {
            dismissTask?.cancel()
            dismissTask = nil
        } else if panel != nil {
            scheduleAutoDismiss(after: 2.5)
        }
    }

    private func scheduleAutoDismiss(after seconds: Double) {
        dismissTask?.cancel()
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, !self.isHovered else { return }
            self.dismiss()
        }
    }

    private func copyToPasteboard() {
        guard let data = currentPNGData else { return }
        if ClipboardCoordinator.shared.writePNG(
            data,
            policy: .ingestOnce(.image(data: data, fileExtension: "png"))
        ) {
            state.copiedFeedback = true
            SoundFeedbackManager.shared.play(.screenshotComplete)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                self?.state.copiedFeedback = false
            }
        }
    }

    private func pinAndDismiss() {
        guard let image = currentImage, let data = currentPNGData else {
            dismiss()
            return
        }
        let targetScreen = currentScreen ?? NSScreen.main ?? NSScreen.screens.first
        let scale = max(1, targetScreen?.backingScaleFactor ?? 2)
        let rep = image.representations.first
        let pixelW = CGFloat(rep?.pixelsWide ?? Int(image.size.width * scale))
        let pixelH = CGFloat(rep?.pixelsHigh ?? Int(image.size.height * scale))
        var pointW = max(80, pixelW / scale)
        var pointH = max(60, pixelH / scale)
        if let visible = targetScreen?.visibleFrame {
            let maxW = visible.width * 0.55
            let maxH = visible.height * 0.55
            if pointW > maxW || pointH > maxH {
                let ratio = min(maxW / max(pointW, 1), maxH / max(pointH, 1))
                pointW *= ratio
                pointH *= ratio
            }
        }
        let displaySize = NSSize(width: pointW.rounded(), height: pointH.rounded())
        let anchor = NSPoint(
            x: (targetScreen?.visibleFrame.midX ?? 640),
            y: (targetScreen?.visibleFrame.midY ?? 400)
        )
        _ = ScreenshotPinBoard.shared.pin(
            image: image,
            displaySize: displaySize,
            anchorCenter: anchor,
            preferredScreen: targetScreen,
            isImageContent: true,
            fallbackPNGData: data
        )
        SoundFeedbackManager.shared.play(.screenshotComplete)
        dismiss()
    }

    private func saveAndDismiss() {
        guard let data = currentPNGData else {
            dismiss()
            return
        }
        dismiss()
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        savePanel.canCreateDirectories = true
        savePanel.isExtensionHidden = false
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        savePanel.nameFieldStringValue = "\(AppIdentity.filePrefix)-\(formatter.string(from: Date())).png"
        savePanel.directoryURL = ClipboardRecordExport.resolvedDirectory(configuredPath: "")
        savePanel.begin { response in
            guard response == .OK, let url = savePanel.url else { return }
            Task.detached(priority: .userInitiated) {
                try? data.write(to: url, options: [.atomic])
            }
            SoundFeedbackManager.shared.play(.screenshotComplete)
        }
    }
}

private struct ScreenshotThumbnailShelfView: View {
    @ObservedObject var state: ScreenshotThumbnailShelf.ShelfState
    let onHoverChanged: (Bool) -> Void
    let onCopy: () -> Void
    let onPin: () -> Void
    let onSave: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                if let image = state.image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .onDrag {
                            guard let url = state.dragURL else { return NSItemProvider() }
                            return NSItemProvider(contentsOf: url) ?? NSItemProvider()
                        }
                        .help(L("拖拽截图到其他应用", "Drag screenshot to another app"))
                }
            }
            .frame(height: 108)
            .padding(.horizontal, 8)
            .padding(.top, 8)

            HStack(spacing: 6) {
                shelfButton(
                    icon: state.copiedFeedback ? "checkmark" : "doc.on.doc",
                    help: L("复制", "Copy"),
                    action: onCopy
                )
                shelfButton(
                    icon: "pin.fill",
                    help: L("贴图到屏幕", "Pin to Screen"),
                    action: onPin
                )
                shelfButton(
                    icon: "square.and.arrow.down",
                    help: L("保存为 PNG", "Save PNG"),
                    action: onSave
                )
                Spacer(minLength: 0)
                shelfButton(
                    icon: "xmark",
                    help: L("关闭", "Close"),
                    action: onDismiss
                )
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
        }
        .frame(width: 224, height: 158)
        .background {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                shape.fill(.ultraThinMaterial)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
        )
        .onHover(perform: onHoverChanged)
    }

    private func shelfButton(icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(appSymbol: icon)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 26, height: 22)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
