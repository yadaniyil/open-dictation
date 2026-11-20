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
