import Foundation

/// Centralized brand, bundle, storage, and distribution identity for KeyLeap.
public enum AppIdentity {
    public static let displayName = "KeyLeap"
    public static let debugDisplayName = "KeyLeap Debug"
    public static let filePrefix = "KeyLeap"

    public static let bundleIdentifier = "com.maydayv.keyleap"
    public static let debugBundleIdentifier = "com.maydayv.keyleap.debug"

    public static let supportDirectoryName = "KeyLeap"
    public static let debugSupportDirectoryName = "KeyLeap Debug"
    public static let protectedProductionFolderNames = ["KeyLeap"]

    public static let repositoryURL = URL(string: "https://github.com/MaydayV/KeyLeap")!
    public static let releasesURL = URL(string: "https://github.com/MaydayV/KeyLeap/releases")!
    public static let issuesURL = URL(string: "https://github.com/MaydayV/KeyLeap/issues")!
    public static let userGuideBaseURLString = "https://github.com/MaydayV/KeyLeap/blob/main/docs/user-guide"
    public static let appcastURLString = "https://github.com/MaydayV/KeyLeap/releases/latest/download/appcast.xml"

    /// Carbon hot key signature (`KLEP`).
    public static let hotKeySignature: OSType = 0x4B4C4550
    public static let identifierPrefix = "com.maydayv.keyleap"

    public static func identifier(_ suffix: String) -> String {
        "\(identifierPrefix).\(suffix)"
    }
}
