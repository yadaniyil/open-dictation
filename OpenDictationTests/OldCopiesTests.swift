import Foundation
import Testing
@testable import OpenDictation

/// iOS leaves every earlier install's prepared copies in the caches. After a good load only the
/// ones this install can no longer use go.
struct OldCopiesTests {
    private let installedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private let root = URL(filePath: "/caches/e5bundlecache", directoryHint: .isDirectory)

    private func copy(_ build: String, _ hash: String) -> URL {
        root.appending(path: build, directoryHint: .isDirectory).appending(path: hash, directoryHint: .isDirectory)
    }

    @Test func aGoodLoadMakesTheCopiesOfEarlierInstallsAndOtherIOSVersionsOld() {
        let earlierInstall = copy("24A5408d", "old-encoder")
        let otherModelThisInstall = copy("24A5408d", "whisper-encoder")
        let olderIOS = copy("23F79", "encoder")
        let new = copy("24A5408d", "new-encoder")
        let touched = [
            earlierInstall: installedAt.addingTimeInterval(-86_400),
            otherModelThisInstall: installedAt.addingTimeInterval(60),
            olderIOS: installedAt.addingTimeInterval(-90 * 86_400),
            new: installedAt.addingTimeInterval(120),
        ]

        let old = PreparedCopies.outdated(
            before: [earlierInstall, otherModelThisInstall, olderIOS],
            after: [earlierInstall, otherModelThisInstall, olderIOS, new],
            installedAt: installedAt, lastTouched: { touched[$0] })

        #expect(old == [earlierInstall, olderIOS.deletingLastPathComponent()])
    }

    @Test func aLoadThatMadeNoNewCopyDeletesNothing() {
        // It read copies that were already there, so none of them is known to be old.
        let copies: Set = [copy("24A5408d", "a"), copy("23F79", "b")]
        let old = PreparedCopies.outdated(
            before: copies, after: copies, installedAt: installedAt,
            lastTouched: { _ in installedAt.addingTimeInterval(-86_400) })

        #expect(old.isEmpty)
    }

    @Test func aCopyOfUnknownAgeOrAnUnknownInstallStays() {
        let unknownAge = copy("24A5408d", "a")
        let new = copy("24A5408d", "b")

        #expect(PreparedCopies.outdated(
            before: [unknownAge], after: [unknownAge, new], installedAt: installedAt, lastTouched: { _ in nil }).isEmpty)
        #expect(PreparedCopies.outdated(
            before: [unknownAge], after: [unknownAge, new], installedAt: nil,
            lastTouched: { _ in installedAt.addingTimeInterval(-86_400) }).isEmpty)
    }

    @Test func theOldCopiesAreDeletedFromTheDisk() throws {
        let files = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: "e5bundlecache-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? files.removeItem(at: folder) }

        func make(_ path: String, bytes: Int, touched: Date) throws -> URL {
            let url = folder.appending(path: path, directoryHint: .isDirectory)
            try files.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(count: bytes).write(to: url.appending(path: "model.bin"))
            try files.setAttributes([.creationDate: touched, .modificationDate: touched], ofItemAtPath: url.path(percentEncoded: false))
            return url
        }
        let earlier = installedAt.addingTimeInterval(-86_400)
        let earlierInstall = try make("24A5408d/OLD", bytes: 300_000, touched: earlier)
        let olderIOS = try make("23F79/OLDER", bytes: 200_000, touched: earlier)
        let before = PreparedCopies.list(in: folder)
        #expect(before.count == 2)

        // The load after the update.
        let new = try make("24A5408d/NEW", bytes: 100_000, touched: installedAt.addingTimeInterval(60))
        let removed = PreparedCopies.removeOutdated(before: before, in: folder, installedAt: installedAt)

        #expect(removed.folders == 2)
        #expect(removed.bytes >= 500_000)
        #expect(!files.fileExists(atPath: earlierInstall.path(percentEncoded: false)))
        #expect(!files.fileExists(atPath: olderIOS.deletingLastPathComponent().path(percentEncoded: false)))
        #expect(files.fileExists(atPath: new.path(percentEncoded: false)))
        #expect(PreparedCopies.arePresent(in: folder))
    }

    @Test func nothingIsDeletedWhereThereIsNoFolder() {
        let missing = URL.temporaryDirectory.appending(path: "no-such-cache-\(UUID().uuidString)")
        #expect(PreparedCopies.list(in: missing).isEmpty)
        #expect(PreparedCopies.removeOutdated(before: [], in: missing, installedAt: installedAt).folders == 0)
    }

    @Test func theInstallDateIsKnownAndInThePast() throws {
        let date = try #require(PreparedCopies.installDate)
        #expect(date <= .now)
    }
}
