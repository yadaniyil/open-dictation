import Foundation

/// Remembers which on-device models were loaded since the app or iOS last changed. iOS builds a
/// model's Neural Engine version on the first load after the app was installed or updated, or
/// iOS was, and that load takes half a minute to a few minutes. A model whose note is missing
/// or out of date still has that load ahead of it. So does one whose prepared copy iOS has
/// cleared since (`PreparedCopies`).
///
/// `UserDefaults` can be used from any thread but is not marked `Sendable`, hence `@unchecked`.
struct PreparedModels: @unchecked Sendable {
    /// The app's own notes, for this copy of the app on this iOS.
    static let standard = PreparedModels(defaults: .standard, stamp: currentStamp, copiesArePresent: { PreparedCopies.arePresent() })

    let defaults: UserDefaults
    /// What a model is prepared for. A note with any other stamp is out of date.
    let stamp: String
    /// Whether iOS's prepared copies are in the app's caches right now.
    let copiesArePresent: @Sendable () -> Bool

    /// - Parameter copiesArePresent: tests leave it out, as if iOS never cleared anything.
    init(defaults: UserDefaults, stamp: String, copiesArePresent: @escaping @Sendable () -> Bool = { true }) {
        self.defaults = defaults
        self.stamp = stamp
        self.copiesArePresent = copiesArePresent
    }

    func needsPreparing(_ model: SpeechModel) -> Bool {
        guard defaults.string(forKey: Self.key(for: model)) == stamp else { return true }
        // iOS may empty the app's caches when the phone is low on space, and the prepared copy
        // goes with them: the next load is the slow one again. Looked at only where a copy was
        // there when the note was written, so a phone that keeps its copies elsewhere is not
        // sent into preparing at every launch.
        return defaults.bool(forKey: Self.copyKey(for: model)) && !copiesArePresent()
    }

    /// Call only after the model was loaded without an error.
    func markPrepared(_ model: SpeechModel) {
        defaults.set(stamp, forKey: Self.key(for: model))
        defaults.set(copiesArePresent(), forKey: Self.copyKey(for: model))
    }

    /// For a model whose files were deleted.
    func forget(_ model: SpeechModel) {
        defaults.removeObject(forKey: Self.key(for: model))
        defaults.removeObject(forKey: Self.copyKey(for: model))
    }

    /// - Parameters:
    ///   - appBuild: the app's build number, which every update changes.
    ///   - install: the folder iOS put the app in. Every install gets a new one, also when the
    ///     same build is installed again, as happens during development.
    ///   - system: the iOS version with its build, which every iOS update changes.
    static func stamp(appBuild: String, install: String, system: String) -> String {
        [appBuild, install, system].joined(separator: " | ")
    }

    private static var currentStamp: String {
        stamp(
            appBuild: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "",
            install: Bundle.main.bundlePath,
            system: ProcessInfo.processInfo.operatingSystemVersionString)
    }

    private static func key(for model: SpeechModel) -> String {
        "preparedFor.\(model.rawValue)"
    }

    /// Whether a prepared copy was in the caches when the note was written.
    private static func copyKey(for model: SpeechModel) -> String {
        "preparedCopySeen.\(model.rawValue)"
    }
}

/// Where iOS keeps the copies of the on-device models that it builds on their first load:
/// `Library/Caches/<bundle id>/com.apple.e5rt.e5bundlecache/<iOS build>/<hash>/` (seen in the
/// Simulator, 2026-11-06; not checked on an iPhone yet). Being in Caches, iOS may clear them
/// when the phone is low on space.
enum PreparedCopies {
    static var folder: URL {
        URL.cachesDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "dev.yako.open-dictation", directoryHint: .isDirectory)
            .appending(path: "com.apple.e5rt.e5bundlecache", directoryHint: .isDirectory)
    }

    /// True when the folder holds at least one model copy, one level under an iOS build's folder.
    static func arePresent(in folder: URL = folder) -> Bool {
        let files = FileManager.default
        guard let builds = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            return false
        }
        return builds.contains { build in
            !((try? files.contentsOfDirectory(atPath: build.path(percentEncoded: false))) ?? []).isEmpty
        }
    }
}
