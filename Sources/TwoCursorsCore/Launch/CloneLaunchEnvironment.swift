import Foundation

public enum CloneLaunchEnvironment {
    public static func make(
        profile: Profile,
        store: ProfileStore,
        recipe: any AppRecipe,
        base: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> [String: String] {
        var env = base
        env.removeValue(forKey: "ELECTRON_RUN_AS_NODE")
        if profile.isolation == .fullHomeOverlay {
            let overlay = store.overlayHomeURL(for: profile)
            try HomeOverlay.prepare(
                overlayRoot: overlay,
                realHome: TwoCursorsPaths.accountHome(fileManager: store.fileManager),
                recipeID: profile.recipeID,
                fileManager: store.fileManager
            )
            env["HOME"] = overlay.path
            env["CURSOR_DATA_DIR"] = overlay.appendingPathComponent(".cursor").path
        }
        if recipe.id == GrokRecipe().id {
            // Grok Bot settles its own user-data dir at startup and ignores --user-data-dir, so
            // the clone hit the main app's single-instance lock and quit silently (exit 0).
            // SAND_USER_DATA_DIR is Grok Bot's own isolation switch; it also moves the data root
            // (normally ~/.grokbot) into <user-data>/sand-data.
            env[GrokRecipe.userDataEnvironmentKey] = store.userDataURL(for: profile).path
        }
        if recipe.id == ChatGPTRecipe().id {
            let home = profile.isolation == .fullHomeOverlay
                ? store.overlayHomeURL(for: profile)
                : TwoCursorsPaths.accountHome(fileManager: store.fileManager)
            env["CODEX_HOME"] = home.appendingPathComponent(".codex").path
            env["CODEX_ELECTRON_USER_DATA_PATH"] = store.userDataURL(for: profile).path
        }
        return env
    }

    /// `--user-data-dir` to hand the app. For recipes with `needsShortUserDataPath`, a short symlink
    /// (`~/.lotsofagents/<recipe>-<slug>`) to the real profile folder.
    public static func userDataArgumentURL(profile: Profile, store: ProfileStore, recipe: any AppRecipe) throws -> URL {
        let real = store.userDataURL(for: profile)
        guard recipe.needsShortUserDataPath, !profile.adoptsDefaultData else { return real }
        let fm = store.fileManager
        let dir = TwoCursorsPaths.accountHome(fileManager: fm).appendingPathComponent(".lotsofagents", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let link = dir.appendingPathComponent("\(profile.recipeID)-\(profile.slug)")
        if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != real.path {
            try? fm.removeItem(at: link)
            try fm.createSymbolicLink(at: link, withDestinationURL: real)
        }
        return link
    }

    public static func seedIfNeeded(recipe: any AppRecipe, profile: Profile, store: ProfileStore) throws {
        if recipe.seedsMarketplace {
            try ProfileSeeder.seedUserData(at: store.userDataURL(for: profile), icon: profile.icon)
        } else if recipe.seedsUpdateDisabled {
            try ProfileSeeder.seedUpdateDisabled(at: store.userDataURL(for: profile))
        }
    }
}
