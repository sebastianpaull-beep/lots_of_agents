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

    /// SHA-1 of the signing certificate (the "certificate leaf" hash), or nil for ad hoc or when
    /// the certificate cannot be found.
    public static func leafSHA1(of identity: String) -> String? {
        guard identity != adHoc else { return nil }
        if identity.count == 40, identity.allSatisfy(\.isHexDigit) { return identity.uppercased() }
        guard let out = runTool("/usr/bin/security", ["find-certificate", "-c", identity, "-Z"]) else { return nil }
        for line in out.split(separator: "\n") where line.hasPrefix("SHA-1 hash:") {
            return line.replacingOccurrences(of: "SHA-1 hash:", with: "").trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// Explicit designated requirement `identifier "<id>" and certificate leaf = H"<sha1>"`, so the
    /// requirement never depends on how macOS derives an implicit one. macOS privacy (TCC) stores a
    /// grant against the DR of the bundle's main executable (the launcher stub). With this DR the
    /// grant survives every rebuild; with an ad-hoc stub it was stored by cdhash and lost on the
    /// next rebuild (server, 1 Dec 2026). Keep the certificate and the stub identifier unchanged.
    public static func designatedRequirement(identifier: String, identity: String) -> String? {
        guard let sha1 = leafSHA1(of: identity) else { return nil }
        return "designated => identifier \"\(identifier)\" and certificate leaf = H\"\(sha1)\""
    }

    private static func runTool(_ tool: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let out = Pipe()
        process.standardOutput = out
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(data: data, encoding: .utf8) : nil
    }
}
