import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Shared downsampling cache for menu/history/collage previews.
enum ImagePreviewCache {
    /// 限流解码：最多同时解 3 张，既不让一屏卡片排成长队，也不会同时展开大量大图占满内存。
    private static let loader = PreviewLoader(maxConcurrentDecodes: 3)
    private static let diskThumbnailWriter = DiskThumbnailWriter()
    nonisolated(unsafe) private static var memoryPressureSource: DispatchSourceMemoryPressure?
    nonisolated(unsafe) private static let pixelSizeCache: NSCache<NSString, NSValue> = {
        let cache = NSCache<NSString, NSValue>()
        cache.countLimit = 256
        return cache
    }()
    nonisolated(unsafe) private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        // 卡片预览统一解码为 320px 以内，20 MB / 80 张足以覆盖 8+ 屏连续滚动并避免常驻内存膨胀。
        cache.totalCostLimit = 20 * 1024 * 1024
        cache.countLimit = 80
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        source.setEventHandler { [weak cache] in
            cache?.removeAllObjects()
            pixelSizeCache.removeAllObjects()
        }
        source.resume()
        memoryPressureSource = source
        return cache
    }()

    private static func bucketedPixelSize(_ requested: Int) -> Int {
        let clamped = max(32, requested)
        switch clamped {
        case ...160: return 160
        case ...320: return 320
        case ...512: return 512
        case ...1024: return 1024
        default: return ((clamped + 255) / 256) * 256
        }
    }

    /// 界面通过后台 actor 取图，缓存失效时也不在主线程读盘。
    static func loadPreview(at path: String, maxPixelSize: Int = 512) async -> NSImage? {
        await loader.preview(at: path, maxPixelSize: maxPixelSize)
    }

    private actor PreviewLoader {
        private let maxConcurrentDecodes: Int
        private var runningDecodes = 0
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var inFlight: [String: Task<NSImage?, Never>] = [:]

        init(maxConcurrentDecodes: Int) {
            self.maxConcurrentDecodes = maxConcurrentDecodes
        }

        func preview(at path: String, maxPixelSize: Int) async -> NSImage? {
            guard !Task.isCancelled else { return nil }
            let limit = ImagePreviewCache.bucketedPixelSize(maxPixelSize)
            if let cached = ImagePreviewCache.cachedPreview(at: path, maxPixelSize: limit) {
                return cached
            }
            let key = "\(path)#\(limit)"
            if let existing = inFlight[key] {
                return await existing.value
            }
            await acquireSlot()
            // 排队期间卡片可能已经滚出视口，或同一张图已被别的请求解好。
            if Task.isCancelled {
                releaseSlot()
                return nil
            }
            if let cached = ImagePreviewCache.cachedPreview(at: path, maxPixelSize: limit) {
                releaseSlot()
                return cached
            }
            if let existing = inFlight[key] {
                releaseSlot()
                return await existing.value
            }
            let decodeTask = Task.detached(priority: .userInitiated) {
                autoreleasepool {
                    ImagePreviewCache.preview(at: path, maxPixelSize: limit)
                }
            }
            inFlight[key] = decodeTask
            let image = await decodeTask.value
            inFlight.removeValue(forKey: key)
            releaseSlot()
            return image
        }

        private func acquireSlot() async {
            if runningDecodes < maxConcurrentDecodes {
                runningDecodes += 1
                return
            }
            await withCheckedContinuation { waiters.append($0) }
        }

        /// 名额直接转交给最近进入视口的等待者，计数保持不变。
        private func releaseSlot() {
            if waiters.isEmpty {
                runningDecodes -= 1
            } else {
                waiters.removeLast().resume()
            }
        }
    }

    /// 只查内存缓存，不读盘。命中时可以在视图构建阶段同步拿到图，
    /// 滚动时重新出现的卡片就不会先闪一下「图片加载中」。
    static func cachedPreview(at path: String, maxPixelSize: Int = 512) -> NSImage? {
        let limit = bucketedPixelSize(maxPixelSize)
        return cache.object(forKey: "\(path)#\(limit)" as NSString)
    }

    static func preview(at path: String, maxPixelSize: Int = 512) -> NSImage? {
        let limit = bucketedPixelSize(maxPixelSize)
        let key = "\(path)#\(limit)" as NSString
        if let image = cache.object(forKey: key) {
            return image
        }
        guard let image = transientPreview(at: path, maxPixelSize: limit),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let cost = max(1, cgImage.width * cgImage.height * 4)
        cache.setObject(image, forKey: key, cost: cost)
        return image
    }

    /// Uncached, eagerly decoded thumbnail for one-shot background rendering.
    static func transientPreview(at path: String, maxPixelSize: Int) -> NSImage? {
        let limit = bucketedPixelSize(maxPixelSize)
        let candidateStem = diskThumbnailStem(forSourcePath: path, limit: limit)
        if let candidateStem, let diskImage = loadDiskThumbnail(stem: candidateStem) {
            return diskImage
        }
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else {
            return nil
        }
        cachePixelSizeIfPresent(from: source, forPath: path)
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(
                source,
                0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCache: false,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: limit
                ] as CFDictionary
              ) else {
            return nil
        }
        if let candidateStem, limit == 320 {
            let captured = cgImage
            Task.detached(priority: .utility) {
                await diskThumbnailWriter.write(image: captured, stem: candidateStem)
            }
        }
        return NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
    }

    private static func diskThumbnailStem(forSourcePath path: String, limit: Int) -> String? {
        guard limit == 320 else { return nil }
        let standardizedSource = URL(fileURLWithPath: path).standardizedFileURL.path
        let imagesPrefix = AppPaths.imagesDirectory.standardizedFileURL.path + "/"
        guard standardizedSource.hasPrefix(imagesPrefix) else { return nil }
        let stem = URL(fileURLWithPath: standardizedSource).deletingPathExtension().lastPathComponent
        guard !stem.isEmpty else { return nil }
        return "\(stem)_\(limit)"
    }

    private static func loadDiskThumbnail(stem: String) -> NSImage? {
        let dir = AppPaths.thumbnailsDirectory
        for ext in ["jpg", "png"] {
            let url = dir.appendingPathComponent("\(stem).\(ext)")
            guard FileManager.default.fileExists(atPath: url.path),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(
                    source,
                    0,
                    [
                        kCGImageSourceShouldCache: false,
                        kCGImageSourceShouldCacheImmediately: true
                    ] as CFDictionary
                  ) else {
                continue
            }
            return NSImage(
                cgImage: cgImage,
                size: NSSize(width: cgImage.width, height: cgImage.height)
            )
        }
        return nil
    }

    private actor DiskThumbnailWriter {
        private var activeStems = Set<String>()
        private var writeCountSincePrune = 0

        func write(image: CGImage, stem: String) {
            guard activeStems.insert(stem).inserted else { return }
            defer { activeStems.remove(stem) }

            let fm = FileManager.default
            let dir = AppPaths.thumbnailsDirectory
            try? fm.createDirectory(
                at: dir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            let jpgURL = dir.appendingPathComponent("\(stem).jpg")
            let pngURL = dir.appendingPathComponent("\(stem).png")
            guard !fm.fileExists(atPath: jpgURL.path),
                  !fm.fileExists(atPath: pngURL.path) else {
                return
            }

            let isOpaque: Bool = switch image.alphaInfo {
            case .none, .noneSkipFirst, .noneSkipLast: true
            default: false
            }
            let targetURL = isOpaque ? jpgURL : pngURL
            let utType = isOpaque ? UTType.jpeg.identifier : UTType.png.identifier
            let tempURL = dir.appendingPathComponent(".\(stem).\(UUID().uuidString).tmp")
            defer { try? fm.removeItem(at: tempURL) }

            guard let dest = CGImageDestinationCreateWithURL(tempURL as CFURL, utType as CFString, 1, nil) else {
                return
            }
            let props: [CFString: Any] = isOpaque
                ? [kCGImageDestinationLossyCompressionQuality: 0.85]
                : [:]
            CGImageDestinationAddImage(dest, image, props as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { return }
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tempURL.path)
            if !fm.fileExists(atPath: targetURL.path) {
                try? fm.moveItem(at: tempURL, to: targetURL)
            }

            writeCountSincePrune += 1
            if writeCountSincePrune >= 40 {
                writeCountSincePrune = 0
                pruneIfNeeded(in: dir, limit: 400)
            }
        }

        private func pruneIfNeeded(in directory: URL, limit: Int) {
            let fm = FileManager.default
            guard let urls = try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ), urls.count > limit else {
                return
            }
            let sorted = urls.sorted { lhs, rhs in
                let d1 = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d2 = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return d1 < d2
            }
            for url in sorted.prefix(urls.count - limit) {
                try? fm.removeItem(at: url)
            }
        }
    }

    static func cachedPixelSize(at path: String) -> CGSize? {
        pixelSizeCache.object(forKey: path as NSString)?.sizeValue
    }

    static func loadPixelSize(at path: String) async -> CGSize? {
        if let cached = cachedPixelSize(at: path) {
            return cached
        }
        return await Task.detached(priority: .utility) {
            guard let tuple = pixelSize(at: path) else { return nil }
            return CGSize(width: tuple.width, height: tuple.height)
        }.value
    }

    static func pixelSize(at path: String) -> (width: Int, height: Int)? {
        if let cached = cachedPixelSize(at: path) {
            return (Int(cached.width), Int(cached.height))
        }
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let size = cachePixelSizeIfPresent(from: source, forPath: path) else {
            return nil
        }
        return size
    }

    @discardableResult
    private static func cachePixelSizeIfPresent(from source: CGImageSource, forPath path: String) -> (width: Int, height: Int)? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              width.intValue > 0,
              height.intValue > 0 else { return nil }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let swapped = (5...8).contains(orientation)
        let w = swapped ? height.intValue : width.intValue
        let h = swapped ? width.intValue : height.intValue
        pixelSizeCache.setObject(NSValue(size: NSSize(width: w, height: h)), forKey: path as NSString)
        return (w, h)
    }

    static func downsample(_ image: NSImage, maxPixelSize: Int) -> NSImage? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let limit = max(32, maxPixelSize)
        guard cgImage.width > limit || cgImage.height > limit else {
            return image
        }
        let scale = min(
            Double(limit) / Double(max(1, cgImage.width)),
            Double(limit) / Double(max(1, cgImage.height))
        )
        let width = max(1, Int((Double(cgImage.width) * scale).rounded()))
        let height = max(1, Int((Double(cgImage.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let resized = context.makeImage() else { return nil }
        return NSImage(cgImage: resized, size: NSSize(width: width, height: height))
    }

    static func clear() {
        cache.removeAllObjects()
        pixelSizeCache.removeAllObjects()
    }
}
