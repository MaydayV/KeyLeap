import Foundation
import KeyLeapCore

enum AppPaths {
    private static let productionSupportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(AppIdentity.supportDirectoryName, isDirectory: true)
    }()

    static var supportDirectory: URL {
        #if KEYLEAP_DEBUG_TOOLS
        if let isolated = DebugDataDirectory.url {
            return isolated
        }
        #endif
        return productionSupportDirectory
    }

    static var databaseURL: URL {
        supportDirectory.appendingPathComponent("database.json")
    }

    static var databaseSQLiteURL: URL {
        supportDirectory.appendingPathComponent("database.sqlite3")
    }

    static var imagesDirectory: URL {
        supportDirectory.appendingPathComponent("Images", isDirectory: true)
    }

    static var thumbnailsDirectory: URL {
        supportDirectory.appendingPathComponent("Thumbnails", isDirectory: true)
    }

    static var qrCodesDirectory: URL {
        supportDirectory.appendingPathComponent("QRCodes", isDirectory: true)
    }

    static var screenshotSnapshotsDirectory: URL {
        supportDirectory.appendingPathComponent("ScreenshotSnapshots", isDirectory: true)
    }

    static var customBackdropDirectory: URL {
        supportDirectory.appendingPathComponent("custom-backdrop", isDirectory: true)
    }

    static var pinsDirectory: URL {
        supportDirectory.appendingPathComponent("Pins", isDirectory: true)
    }

    static var runDirectory: URL {
        let dir = supportDirectory.appendingPathComponent("run", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: dir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        return dir
    }

    static var instanceLockURL: URL {
        runDirectory.appendingPathComponent("instance.lock")
    }
}
