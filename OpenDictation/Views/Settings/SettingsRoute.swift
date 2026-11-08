import Foundation

/// The screens Settings can push. Values, so a screen can also be opened from outside,
/// such as the main screen's "add your key" hint.
enum SettingsRoute: Hashable {
    case provider(SpeechModel)
    case style
    case vocabulary
    case setupGuide
    /// One guide from "Ways to start". It has to be a route too: a stack with a typed path
    /// ignores links whose value is not of that type.
    case tutorial(Tutorial)
    case stats
    case advanced
    case about
    case acknowledgements
}
