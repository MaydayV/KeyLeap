import Foundation

/// Public links for KeyLeap documentation and release notes.
public enum AppLinks {
    public static var changelogURL: URL {
        changelogURL(for: AppLocalization.current)
    }

    public static func changelogURL(for language: ResolvedAppLanguage) -> URL {
        _ = language
        return AppIdentity.releasesURL
    }

    public static var userGuideURL: URL {
        userGuideURL(for: AppLocalization.current)
    }

    public static func userGuideURL(for language: ResolvedAppLanguage) -> URL {
        _ = language
        return URL(string: "\(AppIdentity.userGuideBaseURLString)/README.md")!
    }
}
