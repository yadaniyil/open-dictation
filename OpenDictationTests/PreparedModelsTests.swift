import Foundation
import Testing
@testable import OpenDictation

/// The notes that say which models were loaded since the app or iOS last changed.
struct PreparedModelsTests {
    private let defaults: UserDefaults

    init() {
        defaults = ScratchDefaults("PreparedModelsTests")
    }

    /// The same phone's notes, read by an app with this build, install folder and iOS.
    private func notes(appBuild: String = "5", install: String = "/Bundle/A/App.app", system: String = "Version 26.0 (Build 23A341)") -> PreparedModels {
        PreparedModels(
            defaults: defaults,
            stamp: PreparedModels.stamp(appBuild: appBuild, install: install, system: system))
    }

    @Test func aFreshInstallHasEverythingAheadOfIt() {
        for model in SpeechModel.allCases {
            #expect(notes().needsPreparing(model))
        }
    }

    @Test func aPreparedModelStaysPreparedOnTheSameBuild() {
        notes().markPrepared(.parakeetV3)

        // Also at the next launch, which reads the same notes.
        #expect(!notes().needsPreparing(.parakeetV3))
        // Each model has a note of its own.
        #expect(notes().needsPreparing(.whisperLargeTurbo))
    }

    @Test func aNewBuildOfTheAppNeedsItAgain() {
        notes().markPrepared(.parakeetV3)
        #expect(notes(appBuild: "6").needsPreparing(.parakeetV3))
    }

    @Test func theSameBuildInstalledAgainNeedsItAgain() {
        notes().markPrepared(.parakeetV3)
        #expect(notes(install: "/Bundle/B/App.app").needsPreparing(.parakeetV3))
    }

    @Test func aNewIOSNeedsItAgain() {
        notes().markPrepared(.whisperLargeTurbo)
        #expect(notes(system: "Version 26.1 (Build 23B85)").needsPreparing(.whisperLargeTurbo))
    }

    @Test func preparingAgainAfterAnUpdateBringsTheNoteUpToDate() {
        notes().markPrepared(.parakeetV3)
        let updated = notes(appBuild: "6")
        updated.markPrepared(.parakeetV3)

        #expect(!updated.needsPreparing(.parakeetV3))
        // Going back to the old build would mean a new install, and a new load.
        #expect(notes().needsPreparing(.parakeetV3))
    }

    @Test func aDeletedModelIsForgotten() {
        notes().markPrepared(.parakeetV3)
        notes().markPrepared(.whisperLargeTurbo)
        notes().forget(.parakeetV3)

        #expect(notes().needsPreparing(.parakeetV3))
        #expect(!notes().needsPreparing(.whisperLargeTurbo))
    }

    // MARK: - When iOS clears the prepared copy

    /// iOS's prepared copies, which a test can clear as iOS does when the phone is low on space.
    private let shelf = CopyShelf()

    private func notesWithCopies() -> PreparedModels {
        PreparedModels(defaults: defaults, stamp: "5 | /A | 26.1", copiesArePresent: { [shelf] in shelf.isFull })
    }

    @Test func aClearedCopyNeedsPreparingAgain() {
        notesWithCopies().markPrepared(.parakeetV3)
        #expect(!notesWithCopies().needsPreparing(.parakeetV3))

        shelf.isFull = false
        #expect(notesWithCopies().needsPreparing(.parakeetV3))

        // Preparing again builds a new copy, and the note is good again.
        shelf.isFull = true
        notesWithCopies().markPrepared(.parakeetV3)
        #expect(!notesWithCopies().needsPreparing(.parakeetV3))
    }

    @Test func aPhoneThatKeepsItsCopiesElsewhereIsNotSentIntoPreparingAtEveryLaunch() {
        // No copy in the caches right after a good load: nothing there to watch.
        shelf.isFull = false
        notesWithCopies().markPrepared(.parakeetV3)

        #expect(!notesWithCopies().needsPreparing(.parakeetV3))
    }

    @Test func aCopyIsAModelFolderUnderAnIOSBuildsFolder() throws {
        let files = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: "e5bundlecache-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }

        // Not there at all, as after iOS emptied the caches.
        #expect(!PreparedCopies.arePresent(in: folder))
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(!PreparedCopies.arePresent(in: folder))
        // An iOS build's folder with nothing in it yet.
        let build = folder.appending(path: "23A341")
        try files.createDirectory(at: build, withIntermediateDirectories: true)
        #expect(!PreparedCopies.arePresent(in: folder))

        try files.createDirectory(at: build.appending(path: "0f3c9a"), withIntermediateDirectories: true)
        #expect(PreparedCopies.arePresent(in: folder))
    }

    @Test func theAppLooksForCopiesInItsOwnCaches() {
        #expect(PreparedCopies.folder.path().contains("/Library/Caches/"))
        #expect(PreparedCopies.folder.lastPathComponent == "com.apple.e5rt.e5bundlecache")
    }

    @Test func theAppsOwnStampNamesTheBuildAndTheSystem() throws {
        let build = try #require(Bundle.main.infoDictionary?["CFBundleVersion"] as? String)
        let stamp = PreparedModels.standard.stamp

        #expect(stamp.hasPrefix("\(build) | "))
        #expect(stamp.contains(Bundle.main.bundlePath))
        #expect(stamp.hasSuffix(" | \(ProcessInfo.processInfo.operatingSystemVersionString)"))
    }
}

/// Whether iOS's prepared copies are there, for one test.
final class CopyShelf: @unchecked Sendable {
    private let lock = NSLock()
    private var full = true

    var isFull: Bool {
        get { lock.withLock { full } }
        set { lock.withLock { full = newValue } }
    }
}
