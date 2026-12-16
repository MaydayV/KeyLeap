import Foundation
import KeyLeapCore

private enum ManagedStorageError: LocalizedError {
    case unsafeDirectory

    var errorDescription: String? {
        L("受管资源目录不是安全的本地文件夹。", "Managed storage directory is not a safe local folder.")
    }
}

/// Applies owner-only permissions and removes only verified, stale, unreferenced managed files.
enum ManagedStorageMaintenance {
    private static let orphanGracePeriod: TimeInterval = 24 * 60 * 60

    /// Coordinates single-file write/reuse metadata updates with orphan unlink so cleanup can never
    /// race an active or just-completed `writeImageData` for the same canonical path.
    private final class PathGuard: @unchecked Sendable {
        private let lock = NSLock()
        private var inFlightCounts: [String: Int] = [:]

        func withLock<T>(_ body: () throws -> T) rethrows -> T {
            lock.lock()
            defer { lock.unlock() }
            return try body()
        }

        func markInFlight(_ path: String) {
            inFlightCounts[path, default: 0] += 1
        }

        func unmarkInFlight(_ path: String) {
            guard let count = inFlightCounts[path] else { return }
            if count <= 1 {
                inFlightCounts.removeValue(forKey: path)
            } else {
                inFlightCounts[path] = count - 1
            }
        }

        func isInFlight(_ path: String) -> Bool {
            (inFlightCounts[path] ?? 0) > 0
        }
    }

    private static let pathGuard = PathGuard()

    static func run(
        imagesDirectory: URL,
        qrCodesDirectory: URL,
        thumbnailsDirectory: URL? = nil,
        referencedImagePaths: Set<String>,
        referencedQRCodePaths: Set<String>,
        secureExistingFiles: Bool = false,
        removeOrphans: Bool,
        isImagePathStillReferenced: ((String) -> Bool)? = nil,
        now: Date = Date()
    ) {
        let imagesAreSafe = secureDirectory(imagesDirectory)
        let qrCodesAreSafe = secureDirectory(qrCodesDirectory)
        let thumbnailsAreSafe = thumbnailsDirectory.map { secureDirectory($0) } ?? false
        if secureExistingFiles {
            if imagesAreSafe {
                secureFiles(referencedImagePaths, under: imagesDirectory)
            }
            if qrCodesAreSafe {
                secureFiles(referencedQRCodePaths, under: qrCodesDirectory)
            }
        }
        guard removeOrphans else { return }
        if imagesAreSafe {
            removeStaleOrphans(
                in: imagesDirectory,
                referencedPaths: referencedImagePaths,
                now: now,
                isGeneratedName: isGeneratedImageName,
                isStillReferenced: isImagePathStillReferenced
            )
        }
        if qrCodesAreSafe {
            removeStaleOrphans(
                in: qrCodesDirectory,
                referencedPaths: referencedQRCodePaths,
                now: now,
                isGeneratedName: isGeneratedQRCodeName,
                isStillReferenced: nil
            )
        }
        if let thumbnailsDirectory, thumbnailsAreSafe {
            removeOrphanThumbnails(
                in: thumbnailsDirectory,
                referencedImagePaths: referencedImagePaths,
                isStillReferenced: isImagePathStillReferenced
            )
        }
    }

    static func writeImageData(_ data: Data, fileName: String, directory: URL) throws -> String {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: directory.path) {
            let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw ManagedStorageError.unsafeDirectory
            }
        }
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try fileManager.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )
        let safeName = URL(fileURLWithPath: fileName).lastPathComponent
        let url = directory.appendingPathComponent(safeName)
        let canonicalPath = directory.resolvingSymlinksInPath().appendingPathComponent(safeName).path

        let reusedExisting: Bool = pathGuard.withLock {
            if fileManager.fileExists(atPath: url.path),
               let attrs = try? fileManager.attributesOfItem(atPath: url.path),
               let existingSize = (attrs[.size] as? NSNumber)?.intValue,
               existingSize == data.count {
                // Refresh mtime atomically under pathGuard so a concurrent orphan sweep cannot
                // unlink a reused content-hash file before SQLite commits the new reference.
                try? fileManager.setAttributes(
                    [.modificationDate: Date(), .posixPermissions: 0o600],
                    ofItemAtPath: url.path
                )
                return true
            }
            pathGuard.markInFlight(canonicalPath)
            return false
        }
        if reusedExisting {
            return url.path
        }

        defer {
            pathGuard.withLock {
                pathGuard.unmarkInFlight(canonicalPath)
            }
        }

        let existed = fileManager.fileExists(atPath: url.path)
        do {
            try data.write(to: url, options: [.atomic])
            try fileManager.setAttributes(
                [.posixPermissions: 0o600, .modificationDate: Date()],
                ofItemAtPath: url.path
            )
            return url.path
        } catch {
            if !existed {
                try? fileManager.removeItem(at: url)
            }
            throw error
        }
    }

    private static func secureDirectory(_ directory: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: directory.path) else { return true }
        guard let values = try? directory.resourceValues(
            forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
        ), values.isDirectory == true, values.isSymbolicLink != true else { return false }
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )
        return true
    }

    private static func secureFiles(_ paths: Set<String>, under root: URL) {
        let resolvedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        let prefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
        for path in paths {
            let resolvedFile = URL(fileURLWithPath: path)
                .standardizedFileURL
                .resolvingSymlinksInPath()
            guard resolvedFile.path.hasPrefix(prefix),
                  FileManager.default.fileExists(atPath: resolvedFile.path) else { continue }
            for url in [resolvedFile, ClipboardImageStorage.pasteboardURL(for: resolvedFile)] {
                guard url.resolvingSymlinksInPath().path.hasPrefix(prefix) else { continue }
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0o600],
                    ofItemAtPath: url.path
                )
            }
        }
    }

    private static func removeStaleOrphans(
        in directory: URL,
        referencedPaths: Set<String>,
        now: Date,
        isGeneratedName: (String) -> Bool,
        isStillReferenced: ((String) -> Bool)?
    ) {
        let resolvedDir = directory.resolvingSymlinksInPath()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: resolvedDir,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return }

        for file in files {
            let resolvedFile = file.resolvingSymlinksInPath()
            let path = resolvedFile.path
            let imagePath = resolvedFile.pathExtension == "pasteboard"
                ? resolvedFile.deletingPathExtension().path : path
            guard !referencedPaths.contains(imagePath), isGeneratedName(resolvedFile.lastPathComponent),
                  let values = try? resolvedFile.resourceValues(
                    forKeys: [.isRegularFileKey, .contentModificationDateKey]
                  ),
                  values.isRegularFile == true,
                  let modifiedAt = values.contentModificationDate,
                  now.timeIntervalSince(modifiedAt) >= orphanGracePeriod else {
                continue
            }
            // Secondary live-DB check closes the snapshot-before-commit TOCTOU window.
            if let isStillReferenced, isStillReferenced(imagePath) {
                continue
            }
            pathGuard.withLock {
                guard !pathGuard.isInFlight(imagePath),
                      !pathGuard.isInFlight(path) else {
                    return
                }
                // Re-stat fresh mtime inside pathGuard so a concurrent reuse bump cancels unlink.
                guard let attrs = try? FileManager.default.attributesOfItem(atPath: resolvedFile.path),
                      let freshModifiedAt = attrs[.modificationDate] as? Date,
                      Date().timeIntervalSince(freshModifiedAt) >= orphanGracePeriod else {
                    return
                }
                try? FileManager.default.removeItem(at: resolvedFile)
            }
        }
    }

    /// Removes cached thumbnail files whose parent image is no longer referenced, and hardens permissions.
    private static func removeOrphanThumbnails(
        in thumbnailsDirectory: URL,
        referencedImagePaths: Set<String>,
        isStillReferenced: ((String) -> Bool)?
    ) {
        let resolvedDir = thumbnailsDirectory.resolvingSymlinksInPath()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: resolvedDir,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return }

        let referencedStems = Set(referencedImagePaths.map {
            URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent
        })
        let recentCutoff = Date().addingTimeInterval(-60)

        for file in files {
            let resolvedFile = file.resolvingSymlinksInPath()
            let ext = resolvedFile.pathExtension.lowercased()
            guard ext == "jpg" || ext == "png",
                  let values = try? resolvedFile.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                  values.isRegularFile == true else {
                continue
            }
            let rawStem = resolvedFile.deletingPathExtension().lastPathComponent
            // Strip ImagePreviewCache bucket suffix (`<stem>_320` -> `<stem>`) before checking references.
            let baseStem: String
            if let underscore = rawStem.lastIndex(of: "_"),
               rawStem[rawStem.index(after: underscore)...].allSatisfy(\.isNumber) {
                baseStem = String(rawStem[..<underscore])
            } else {
                baseStem = rawStem
            }
            if referencedStems.contains(baseStem) {
                continue
            }
            // Leave thumbnails written in the last minute alone in case an image record is mid-commit.
            if let modifiedAt = values.contentModificationDate, modifiedAt > recentCutoff {
                continue
            }
            // Double-check against live DB for common image extensions before unlinking.
            if let isStillReferenced {
                let possible = ["png", "jpg", "jpeg", "tiff", "heic", "webp"].map { "\(baseStem).\($0)" }
                if possible.contains(where: { isStillReferenced($0) }) {
                    continue
                }
            }
            try? FileManager.default.removeItem(at: resolvedFile)
        }
    }

    private static func isGeneratedImageName(_ name: String) -> Bool {
        let imageName = (name as NSString).pathExtension == "pasteboard"
            ? (name as NSString).deletingPathExtension : name
        let imageStem = (imageName as NSString).deletingPathExtension
        let stem = (imageStem as NSString).pathExtension == "source"
            ? (imageStem as NSString).deletingPathExtension : imageStem
        guard stem.count == 64 else { return false }
        return stem.unicodeScalars.allSatisfy {
            (48...57).contains($0.value) || (97...102).contains($0.value)
        }
    }

    private static func isGeneratedQRCodeName(_ name: String) -> Bool {
        guard (name as NSString).pathExtension.lowercased() == "png" else { return false }
        return UUID(uuidString: (name as NSString).deletingPathExtension) != nil
    }
}
