import ActivityKit
import Foundation

/// What the Live Activity (Dynamic Island + Lock Screen) shows while dictating.
struct DictationActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        enum Phase: String, Codable, Hashable, Sendable {
            case recording
            case transcribing
            case copied
            case failed
        }

        var phase: Phase
        var startedAt: Date
        /// A short preview of the text, or the error message.
        var detail: String?
        /// While transcribing: the on-device model is having its slow first load since an update,
        /// so the wait is longer than usual and the Live Activity says so.
        var isFirstLoad = false
    }
}

extension DictationActivityAttributes.ContentState {
    /// What the Live Activity says while `isFirstLoad`.
    static let firstLoadNote = "The first use after an update takes longer."

    /// A state from an older build has no `isFirstLoad`: an update must not make it unreadable.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        phase = try values.decode(Phase.self, forKey: .phase)
        startedAt = try values.decode(Date.self, forKey: .startedAt)
        detail = try values.decodeIfPresent(String.self, forKey: .detail)
        isFirstLoad = try values.decodeIfPresent(Bool.self, forKey: .isFirstLoad) ?? false
    }
}
