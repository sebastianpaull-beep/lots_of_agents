import Foundation

/// Code-signing identity used for cloned bundles.
///
/// Order: `LOTS_OF_AGENTS_SIGN_IDENTITY` env var, then the `SignIdentity` user default of the
/// Lots of Agents app (`defaults write app.lotsofagents.macos SignIdentity "<name>"`, which GUI
/// launches and clone launchers can read), then ad-hoc (`-`).
public enum SigningIdentity {
    public static let adHoc = "-"
    public static let environmentKey = "LOTS_OF_AGENTS_SIGN_IDENTITY"
    public static let defaultsKey = "SignIdentity"

    public static func current(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults? = SigningIdentity.appDefaults()
    ) -> String {
        if let value = environment[environmentKey]?.trimmingCharacters(in: .whitespaces), !value.isEmpty {
            return value
        }
        if let value = defaults?.string(forKey: defaultsKey)?.trimmingCharacters(in: .whitespaces), !value.isEmpty {
            return value
        }
        return adHoc
    }

    /// Lots of Agents' own defaults domain. Inside Lots of Agents itself `suiteName` must not be
    /// the main bundle ID (Foundation returns nil), so use `.standard` there.
    public static func appDefaults() -> UserDefaults? {
        if Bundle.main.bundleIdentifier == TwoCursorsPaths.appBundleIdentifier {
            return .standard
        }
        return UserDefaults(suiteName: TwoCursorsPaths.appBundleIdentifier)
    }
}
