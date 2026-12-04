import Foundation
import Testing
@testable import OpenDictation

/// Core ML crashes the app when it opens a model part with a file missing, so the engine must
/// never hand it one. These tests build the folders by hand: no download, no Core ML.
struct ParakeetEngineTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("ParakeetEngineTests-\(UUID().uuidString)")

    private var engine: ParakeetEngine { ParakeetEngine(folder: folder) }

    /// Lays out a model as FluidAudio leaves it after a full download, then the marker.
    private func makeWholeModel() throws {
        let model = engine.modelFolder
        for part in ParakeetEngine.parts {
            for file in ParakeetEngine.partFiles + ["metadata.json", "analytics/coremldata.bin"] {
                let url = model.appendingPathComponent(part).appendingPathComponent(file)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data("x".utf8).write(to: url)
            }
        }
        for file in ["config.json", "parakeet_v3_vocab.json", "parakeet_vocab.json"] {
            try Data("{}".utf8).write(to: model.appendingPathComponent(file))
        }
        try Data().write(to: folder.appendingPathComponent("downloaded"))
    }

    private func remove(_ path: String) throws {
        try FileManager.default.removeItem(at: engine.modelFolder.appendingPathComponent(path))
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: engine.modelFolder.appendingPathComponent(path).path)
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func aWholeModelIsDownloaded() throws {
        defer { cleanUp() }
        try makeWholeModel()
        #expect(ParakeetEngine.missingFiles(in: engine.modelFolder).isEmpty)
        #expect(engine.isDownloaded)
    }

    @Test func aMissingWeightFileIsFound() throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Encoder.mlmodelc/weights/weight.bin")
        #expect(ParakeetEngine.missingFiles(in: engine.modelFolder) == ["Encoder.mlmodelc/weights/weight.bin"])
    }

    /// The marker and every part folder are there, so the old check said yes.
    @Test func aModelWithAFileMissingIsNotDownloaded() throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Encoder.mlmodelc/weights/weight.bin")
        #expect(!engine.isDownloaded)
    }

    /// Before the fix this reached Core ML, which crashed the app.
    @Test func preparingAModelWithAFileMissingThrows() async throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Preprocessor.mlmodelc/model.mil")
        await #expect(throws: LocalSpeechError.notDownloaded) {
            try await engine.prepare()
        }
    }

    @Test func transcribingWithAFileMissingThrows() async throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Decoder.mlmodelc/coremldata.bin")
        await #expect(throws: LocalSpeechError.notDownloaded) {
            _ = try await engine.transcribe(fileURL: folder.appendingPathComponent("none.m4a"), languageCode: "")
        }
    }

    /// FluidAudio would count this model as downloaded and load the broken part.
    @Test func aBrokenPartGoesOnceEveryFolderIsThere() throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Encoder.mlmodelc/weights/weight.bin")
        ParakeetEngine.removeBrokenParts(in: engine.modelFolder)
        #expect(!exists("Encoder.mlmodelc"))
        #expect(exists("Decoder.mlmodelc/weights/weight.bin"))
        #expect(exists("JointDecisionv3.mlmodelc/weights/weight.bin"))
        #expect(exists("Preprocessor.mlmodelc/weights/weight.bin"))
        #expect(exists("parakeet_v3_vocab.json"))
    }

    /// A download that stopped halfway while a part folder is still missing: FluidAudio downloads
    /// again anyway, so nothing is removed and the half-done file stays.
    @Test func aDownloadUnderWayIsLeftAlone() throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Preprocessor.mlmodelc")
        try remove("Encoder.mlmodelc/weights/weight.bin")
        try Data("half".utf8).write(to: engine.modelFolder.appendingPathComponent("Encoder.mlmodelc/weights/weight.bin.partial"))
        ParakeetEngine.removeBrokenParts(in: engine.modelFolder)
        #expect(exists("Encoder.mlmodelc/weights/weight.bin.partial"))
    }

    /// A download that stopped halfway once every part folder is there: the cut-off part goes
    /// whole, its half-done file too, so FluidAudio fetches that part again from zero.
    @Test func aCutOffPartStartsAgainOnceEveryFolderIsThere() throws {
        defer { cleanUp() }
        try makeWholeModel()
        try remove("Encoder.mlmodelc/weights/weight.bin")
        try Data("half".utf8).write(to: engine.modelFolder.appendingPathComponent("Encoder.mlmodelc/weights/weight.bin.partial"))
        ParakeetEngine.removeBrokenParts(in: engine.modelFolder)
        #expect(!exists("Encoder.mlmodelc"))
        #expect(exists("Decoder.mlmodelc/weights/weight.bin"))
    }

    @Test func aWholeModelIsLeftAlone() throws {
        defer { cleanUp() }
        try makeWholeModel()
        ParakeetEngine.removeBrokenParts(in: engine.modelFolder)
        #expect(ParakeetEngine.missingFiles(in: engine.modelFolder).isEmpty)
    }
}
