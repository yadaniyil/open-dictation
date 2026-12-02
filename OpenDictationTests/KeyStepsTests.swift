import Foundation
import Testing
@testable import OpenDictation

struct KeyStepsTests {
    @Test(arguments: [SpeechModel.openAI, .elevenLabs])
    func aCloudProviderSaysHowToGetItsKey(model: SpeechModel) throws {
        let steps = model.keySteps
        #expect(steps.count >= 3)
        // The first step opens the provider's own key page, the last one ends in the app.
        let link = try #require(steps.first?.link)
        #expect(link.url.scheme == "https")
        #expect(link.url.host()?.hasSuffix(model == .openAI ? "openai.com" : "elevenlabs.io") == true)
        #expect(steps.last?.text.contains("Paste it at the top") == true)
    }

    /// The steps lead to the key page and nowhere else. No link to a billing page and no
    /// words that ask the user to pay or add credit (App Review guideline 3.1.1).
    @Test(arguments: [SpeechModel.openAI, .elevenLabs])
    func noStepSendsTheUserToPay(model: SpeechModel) {
        let steps = model.keySteps
        #expect(steps.compactMap(\.link).count == 1)
        for step in steps {
            let text = step.text.lowercased()
            for word in ["billing", "credit", "pay ", "payment", "top up", "buy", "purchase", "pricing"] {
                #expect(!text.contains(word), "\(word) in: \(step.text)")
            }
            if let link = step.link {
                #expect(!link.url.absoluteString.lowercased().contains("billing"))
                #expect(!link.title.lowercased().contains("billing"))
            }
        }
    }

    @Test(arguments: [SpeechModel.parakeetV3, .whisperLargeTurbo])
    func anOnDeviceModelNeedsNoKey(model: SpeechModel) {
        #expect(model.keySteps.isEmpty)
    }

    /// A restricted key that lacks these is saved and then fails on the first dictation.
    @Test func thePermissionsARestrictedKeyNeedsAreNamed() {
        let openAI = SpeechModel.openAI.keySteps.map(\.text).joined(separator: " ")
        #expect(openAI.contains("List models") && openAI.contains("Model capabilities"))
        let elevenLabs = SpeechModel.elevenLabs.keySteps.map(\.text).joined(separator: " ")
        #expect(elevenLabs.contains("Speech to Text"))
    }
}
