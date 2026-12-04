import Foundation
import os

/// Each install of the app gets its own prepared copies from iOS, and iOS leaves the copies of
/// the installs before it in the caches: one more copy of about 1.2 GB with every update
/// (measured in the Simulator, 2026-12-04: 1.1, 2.3 and 3.4 GB after three installs of the same
/// build). An install never reads another install's copies. So after a good load that made new
/// copies, the ones made before this install are deleted, and so are the copies of other iOS
/// versions.
extension PreparedCopies {
    /// Every copy: one folder per model part, under the folder of the iOS build it was made on.
    static func list(in folder: URL = folder) -> Set<URL> {
        let files = FileManager.default
        let builds = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return Set(builds.flatMap { build in
            (try? files.contentsOfDirectory(at: build, includingPropertiesForKeys: nil)) ?? []
        })
    }

    /// What a good load has made out of date, given the copies before and after it.
    ///
    /// Only when the load made new copies: that shows this install does not read the old ones.
    /// A load that made none used copies that were already there, and then nothing is deleted.
    /// Out of date are:
    /// - the folders of other iOS builds than the one the new copies went into;
    /// - in that build's folder, copies last touched before this install: those of an older
    ///   install. Copies this install made of the other on-device model stay.
    ///
    /// - Parameters:
    ///   - installedAt: when this install began; nil when unknown, and then no copy goes for its age.
    ///   - lastTouched: when a copy was made or last changed, whichever is later; nil when unknown.
    static func outdated(
        before: Set<URL>, after: Set<URL>, installedAt: Date?, lastTouched: (URL) -> Date?
    ) -> Set<URL> {
        let new = after.subtracting(before)
        guard !new.isEmpty else { return [] }
        let currentBuilds = Set(new.map { $0.deletingLastPathComponent() })
        var outdated: Set<URL> = []
        for copy in after.subtracting(new) {
            let build = copy.deletingLastPathComponent()
            if !currentBuilds.contains(build) {
                outdated.insert(build)
            } else if let installedAt, let touched = lastTouched(copy), touched < installedAt {
                outdated.insert(copy)
            }
        }
        return outdated
    }

    /// Deletes what a good load made out of date (`outdated`). Returns how many folders went and
    /// the bytes that freed.
    @discardableResult
    static func removeOutdated(
        before: Set<URL>, in folder: URL = folder, installedAt: Date? = installDate
    ) -> (folders: Int, bytes: Int64) {
        let old = outdated(before: before, after: list(in: folder), installedAt: installedAt, lastTouched: lastTouched)
        var removed = (folders: 0, bytes: Int64(0))
        for url in old {
            let size = bytes(in: url)
            guard (try? FileManager.default.removeItem(at: url)) != nil else { continue }
            removed.folders += 1
            removed.bytes += size
        }
        if removed.folders > 0 {
            log.info("Deleted \(removed.folders, privacy: .public) old prepared copies, \(removed.bytes / 1_000_000, privacy: .public) MB")
        }
        return removed
    }

    /// When iOS put this copy of the app on the phone: the app's folder is made then.
    static var installDate: Date? {
        try? Bundle.main.bundleURL.resourceValues(forKeys: [.creationDateKey]).creationDate
    }

    private static let log = Logger(subsystem: "dev.yako.open-dictation", category: "prepare")

    private static func lastTouched(_ url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return [values?.creationDate, values?.contentModificationDate].compactMap(\.self).max()
    }

    private static func bytes(in folder: URL) -> Int64 {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.totalFileAllocatedSizeKey])
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
        }
        return total
    }
}

/// What the store does with iOS's copies around a load: it looks before, and tidies up after a
/// good one. Tests pass their own.
struct CopyCleanup: Sendable {
    /// The copies there are now.
    let look: @Sendable () -> Set<URL>
    /// Called after a good load with what `look` saw before it.
    let tidy: @Sendable (_ before: Set<URL>) -> Void

    static let standard = CopyCleanup(
        look: { PreparedCopies.list() },
        tidy: { before in
            // Off the main thread: it walks and deletes folders of a gigabyte and more.
            Task.detached(priority: .utility) { PreparedCopies.removeOutdated(before: before) }
        })

    /// Looks at nothing and deletes nothing.
    static let none = CopyCleanup(look: { [] }, tidy: { _ in })
}
