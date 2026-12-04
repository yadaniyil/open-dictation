import Foundation

/// Settings of their own for one test, kept in memory only, so the app's real ones are left
/// alone and nothing is written to disk. Test settings used to be real suites: every run left
/// its files behind in the Simulator's copy of the app, about 170 of them a run, and deleting
/// them at the end of a test did not hold, because the settings service wrote an empty file back
/// a moment later.
final class ScratchDefaults: UserDefaults {
    let name: String
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init(_ label: String) {
        // Once per run, before the first test's settings.
        _ = Self.oldFilesRemoved
        name = "\(label).\(UUID().uuidString)"
        // A suite of its own all the same: a call this class does not cover lands there and shows
        // up as a leftover file, instead of in the app's real settings.
        super.init(suiteName: name)!
    }

    override func object(forKey key: String) -> Any? {
        lock.withLock { values[key] }
    }

    override func set(_ value: Any?, forKey key: String) {
        lock.withLock { values[key] = value }
    }

    override func removeObject(forKey key: String) {
        set(nil as Any?, forKey: key)
    }

    override func set(_ value: Bool, forKey key: String) { set(value as Any?, forKey: key) }
    override func set(_ value: Int, forKey key: String) { set(value as Any?, forKey: key) }
    override func set(_ value: Double, forKey key: String) { set(value as Any?, forKey: key) }
    override func set(_ value: Float, forKey key: String) { set(value as Any?, forKey: key) }
    override func set(_ url: URL?, forKey key: String) { set(url as Any?, forKey: key) }

    override func string(forKey key: String) -> String? { object(forKey: key) as? String }
    override func bool(forKey key: String) -> Bool { (object(forKey: key) as? Bool) ?? false }
    override func integer(forKey key: String) -> Int { (object(forKey: key) as? Int) ?? 0 }
    override func double(forKey key: String) -> Double { (object(forKey: key) as? Double) ?? 0 }
    override func float(forKey key: String) -> Float { (object(forKey: key) as? Float) ?? 0 }
    override func data(forKey key: String) -> Data? { object(forKey: key) as? Data }
    override func url(forKey key: String) -> URL? { object(forKey: key) as? URL }
    override func array(forKey key: String) -> [Any]? { object(forKey: key) as? [Any] }
    override func dictionary(forKey key: String) -> [String: Any]? { object(forKey: key) as? [String: Any] }
    override func stringArray(forKey key: String) -> [String]? { object(forKey: key) as? [String] }

    /// Where a real suite of this name keeps its settings.
    static func file(named name: String) -> URL {
        URL.libraryDirectory.appending(path: "Preferences/\(name).plist")
    }

    // MARK: - What older runs left behind

    /// The names older test runs gave their settings, each followed by a fresh UUID.
    static let oldLabels = ["PreparedModels.", "PreparedModelsTests.", "ModelPreparationTests.",
                            "FirstModelDownloadTests.", "ScratchDefaultsTests.", "onboarding-"]

    /// True for a file one of those runs left behind: an old label, a UUID, ".plist". The app's own
    /// settings, and any other file, never match.
    static func isOldTestFile(_ fileName: String) -> Bool {
        guard fileName.hasSuffix(".plist") else { return false }
        let stem = fileName.dropLast(".plist".count)
        return oldLabels.contains { label in
            stem.hasPrefix(label) && UUID(uuidString: String(stem.dropFirst(label.count))) != nil
        }
    }

    /// Deletes the settings files that test runs from before `ScratchDefaults` left in the
    /// Simulator's copy of the app, up to about 170 a run. Those runs are over, so nothing writes
    /// these files back. Returns how many went.
    @discardableResult
    static func removeOldFiles(in folder: URL = URL.libraryDirectory.appending(path: "Preferences")) -> Int {
        let files = FileManager.default
        let names = (try? files.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        var removed = 0
        for name in names where isOldTestFile(name) {
            if (try? files.removeItem(at: folder.appending(path: name))) != nil { removed += 1 }
        }
        return removed
    }

    private static let oldFilesRemoved = removeOldFiles()
}
