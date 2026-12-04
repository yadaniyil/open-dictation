import Foundation
import Testing

/// The tests' own settings stay in memory and never reach a file.
struct ScratchDefaultsTests {
    @Test func scratchSettingsKeepWhatTheyAreGiven() {
        let defaults = ScratchDefaults("ScratchDefaultsTests")
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        defaults.set("a value", forKey: "text")
        defaults.set(true, forKey: "flag")
        defaults.set(date, forKey: "date")
        defaults.set(3, forKey: "count")

        #expect(defaults.string(forKey: "text") == "a value")
        #expect(defaults.bool(forKey: "flag"))
        #expect(defaults.object(forKey: "date") as? Date == date)
        #expect(defaults.integer(forKey: "count") == 3)

        defaults.removeObject(forKey: "text")
        #expect(defaults.string(forKey: "text") == nil)
        #expect(!defaults.bool(forKey: "missing"))
    }

    @Test func onlyFilesOldTestRunsLeftBehindAreRemoved() throws {
        let files = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: "Preferences-\(UUID().uuidString)")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        let uuid = "6F9619FF-8B86-D011-B42D-00C04FC964FF"
        let old = ["PreparedModels.\(uuid).plist", "FirstModelDownloadTests.\(uuid).plist", "onboarding-\(uuid).plist"]
        // The app's own settings, a sample store's, and look-alikes without a UUID stay.
        let kept = ["dev.yako.open-dictation.plist", "samplePreparing.plist", "PreparedModels.plist",
                    "PreparedModels.not-a-uuid.plist", "onboarding-\(uuid).plist.bak", "Other.\(uuid).plist"]
        for name in old + kept {
            try Data().write(to: folder.appending(path: name))
        }

        #expect(ScratchDefaults.removeOldFiles(in: folder) == old.count)
        #expect(Set(try files.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) == Set(kept))
        // A second pass finds nothing left to do.
        #expect(ScratchDefaults.removeOldFiles(in: folder) == 0)
    }

    @Test func noOldTestSettingsAreLeftInTheApp() {
        _ = ScratchDefaults("ScratchDefaultsTests")
        let folder = URL.libraryDirectory.appending(path: "Preferences")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        #expect(names.filter(ScratchDefaults.isOldTestFile).isEmpty)
    }

    @Test func scratchSettingsLeaveNoFileBehind() async throws {
        let defaults = ScratchDefaults("ScratchDefaultsTests")
        defaults.set("a value", forKey: "key")
        defaults.set(true, forKey: "flag")

        // The settings service writes on its own time: give it that time.
        try await Task.sleep(for: .seconds(1.5))
        #expect(!FileManager.default.fileExists(atPath: ScratchDefaults.file(named: defaults.name).path(percentEncoded: false)))
        // Nothing reached the real suite of that name either.
        #expect(UserDefaults(suiteName: defaults.name)?.string(forKey: "key") == nil)
    }
}
