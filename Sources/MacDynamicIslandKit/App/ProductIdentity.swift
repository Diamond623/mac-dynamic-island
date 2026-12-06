import Foundation

enum ProductIdentity {
    static let displayName = "MAC灵动岛"
    static let bundleIdentifier = "org.macdynamicisland.app"
    static let supportDirectoryName = "MacDynamicIsland"
    static let screenshotDirectoryName = "MacDynamicIsland"
    static let helperResourceName = "libmacdynamicislandmedia"
    static let internalPasteboardType = "org.macdynamicisland.app.internal"
    /// Said out loud to the one service MacDynamicIsland talks to, so its operators can
    /// tell this app's traffic from anything else. Read from the bundle where
    /// there is one, so a release identifies itself as the version it is.
    static var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
    }
    nonisolated static let repository: String? = {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "MacDynamicIslandRepository") as? String,
              value.range(of: #"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$"#, options: .regularExpression) != nil else { return nil }
        return value
    }()
    static var homepage: String { repository.map { "https://github.com/\($0)" } ?? "https://github.com" }
}
