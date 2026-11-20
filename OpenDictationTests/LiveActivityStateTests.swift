import Foundation
import Testing
@testable import OpenDictation

/// What the app hands the Live Activity.
struct LiveActivityStateTests {
    typealias State = DictationActivityAttributes.ContentState

    @Test func aStateFromBeforeTheFirstLoadNoteStillReads() throws {
        // Written by build 11, which had no `isFirstLoad`.
        let old = Data(#"{"phase":"transcribing","startedAt":785000000}"#.utf8)
        let state = try JSONDecoder().decode(State.self, from: old)

        #expect(state.phase == .transcribing)
        #expect(state.detail == nil)
        #expect(!state.isFirstLoad)
    }

    @Test func theFirstLoadNoteSurvivesTheTripToTheWidget() throws {
        let state = State(phase: .transcribing, startedAt: Date(timeIntervalSinceReferenceDate: 785_000_000), isFirstLoad: true)
        let read = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(state))

        #expect(read == state)
        #expect(!State(phase: .recording, startedAt: .now).isFirstLoad)
    }

    @Test func theNoteSaysWhyItTakesLonger() {
        #expect(State.firstLoadNote == "The first use after an update takes longer.")
    }
}
