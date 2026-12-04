import CoreML
import FluidAudio
import Foundation

/// Nvidia Parakeet TDT 0.6B v3 (25 European languages, Ukrainian and Polish among them),
/// run on the phone through FluidAudio's Core ML build of it.
struct ParakeetEngine: LocalSpeechEngine {
    let folder: URL

    init(folder: URL) {
        self.folder = folder
    }

    /// FluidAudio's own check only looks for the model folders, which are already there halfway
    /// through a download. The marker is written once everything has arrived and loaded.
    var isDownloaded: Bool {
        FileManager.default.fileExists(atPath: marker.path)
            && AsrModels.modelsExist(at: modelFolder, version: .v3)
            && Self.missingFiles(in: modelFolder).isEmpty
    }

    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // FluidAudio would load such a part as it is, and that crashes the app.
            Self.removeBrokenParts(in: modelFolder)
            // Also loads each part once. That makes iOS build the Neural Engine version now, with
            // the app open, and not during the first dictation from the Action Button.
            try await AsrModels.download(to: modelFolder, version: .v3) { update in
                if let fraction = Self.fraction(for: update) { progress(fraction) }
            }
            // FluidAudio skips that load, and says nothing, when it finds the files already there:
            // after a download that was cut off at the very end. Then this is the slow load.
            // Otherwise it is over in a moment.
            progress(0.9)
            try loadOnce()
            try Data().write(to: marker)
            progress(1)
        } catch {
            throw LocalSpeechError.failed("The download did not finish. \(error.localizedDescription)")
        }
    }

    func delete() throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    func prepare() async throws {
        guard isDownloaded else { throw LocalSpeechError.notDownloaded }
        try loadOnce()
    }

    /// Parakeet works out the language by itself and cannot be told which one to expect,
    /// so `languageCode` is not used.
    func transcribe(fileURL: URL, languageCode: String) async throws -> String {
        guard isDownloaded else { throw LocalSpeechError.notDownloaded }
        let text: String
        do {
            // Loaded for this one recording and dropped at the end of this block: the model takes
            // several hundred MB, and iOS is quick to end a background app that holds that much.
            // `loadLocal` never downloads; the other loaders fetch the files again when a load fails.
            let models = try AsrModels.loadLocal(from: modelFolder, version: .v3, configuration: Self.configuration)
            let manager = AsrManager(models: models)
            var state = try TdtDecoderState()
            text = try await manager.transcribe(fileURL, decoderState: &state).text
        } catch {
            throw LocalSpeechError.failed("Parakeet could not turn this into text. \(error.localizedDescription)")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LocalSpeechError.noSpeech }
        return trimmed
    }

    /// Loads the model just as a dictation does and drops it at once. What stays is the Neural
    /// Engine version iOS builds on the way, which is what makes a first load slow.
    private func loadOnce() throws {
        guard Self.missingFiles(in: modelFolder).isEmpty else { throw LocalSpeechError.notDownloaded }
        // `loadLocal` never downloads; the other loaders fetch the files again when a load fails.
        _ = try AsrModels.loadLocal(from: modelFolder, version: .v3, configuration: Self.configuration)
    }

    // MARK: - Every file there

    /// The model's four parts. Each is a folder that Core ML opens as one model.
    static let parts = ModelNames.ASR.requiredModelsV3().sorted()

    /// What Core ML reads from each part. Every part of this model has all three (checked on disk
    /// with FluidAudio 0.17.7). Check again on each FluidAudio update: if a part ships without one
    /// of these files, `isDownloaded` stays false for ever and every try downloads that part again.
    static let partFiles = ["coremldata.bin", "model.mil", "weights/weight.bin"]

    /// The files that Core ML needs and that are not on disk, as paths inside `modelFolder`.
    ///
    /// Core ML does not throw on a part with a file missing: it crashes the app (SIGSEGV in
    /// `makeProgramWithMemoryLayout`, seen 2026-12-04 on an iOS 27 Simulator). FluidAudio's own
    /// checks only look for the part folders. So nothing loads a part before this says it is whole.
    static func missingFiles(in modelFolder: URL) -> [String] {
        parts.flatMap { part in
            partFiles.map { "\(part)/\($0)" }
        }
        .filter { !FileManager.default.fileExists(atPath: modelFolder.appendingPathComponent($0).path) }
    }

    /// Removes each part that has a file missing, but only once every part folder is there. Then
    /// FluidAudio counts the model as downloaded and would load the broken part as it is; without
    /// the folder it fetches that part again. That part starts again from zero: a half-done file
    /// (`weights/weight.bin.partial`, up to 425 MB for the Encoder) goes with its folder. That is
    /// the price of not crashing, because FluidAudio only fetches a part whose folder is gone.
    /// While a folder is still missing, FluidAudio downloads anyway, so nothing is touched.
    static func removeBrokenParts(in modelFolder: URL) {
        let manager = FileManager.default
        guard parts.allSatisfy({ manager.fileExists(atPath: modelFolder.appendingPathComponent($0).path) })
        else { return }
        let broken = Set(missingFiles(in: modelFolder).compactMap { $0.split(separator: "/").first.map(String.init) })
        for part in broken {
            try? manager.removeItem(at: modelFolder.appendingPathComponent(part))
        }
    }

    /// The Action Button runs this while another app is in front, and iOS refuses GPU work in
    /// the background. So: Neural Engine and CPU only, never `.all` or `.cpuAndGPU`.
    private static var configuration: MLModelConfiguration {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndNeuralEngine
        return configuration
    }

    /// FluidAudio saves a model into a subfolder named after it.
    var modelFolder: URL {
        folder.appendingPathComponent(Repo.parakeetV3.folderName)
    }

    private var marker: URL {
        folder.appendingPathComponent("downloaded")
    }

    /// FluidAudio reports the download as the first half of its own scale and starts that scale
    /// again for each part it loads. Here the download is the first 90% and loading is the rest.
    private static func fraction(for update: DownloadProgress) -> Double? {
        switch update.phase {
        case .listing:
            0
        case .downloading(_, let totalFiles):
            // Zero files means "already on disk": nothing new to say.
            totalFiles > 0 ? min(update.fractionCompleted * 2, 1) * 0.9 : nil
        case .compiling(let part):
            switch part {
            case ModelNames.ASR.preprocessorFile: 0.9
            case ModelNames.ASR.encoderFile: 0.92
            case ModelNames.ASR.decoderFile: 0.97
            case ModelNames.ASR.jointV3File: 0.99
            default: nil
            }
        }
    }
}
