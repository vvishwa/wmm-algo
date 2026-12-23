import Foundation

/// Decides when an ISS pass over this iPhone starts and ends.
/// A pass is the same condition as the blinking light: elevation at or above the chosen angle.
enum ISSPassLog {
    enum Event: Equatable {
        case none
        case started
        case continued
        case ended
    }

    /// `wasAbove` is nil until the first successful elevation check.
    /// Opening the app while the station is already up starts a pass.
    static func event(wasAbove: Bool?, isAbove: Bool) -> Event {
        switch (wasAbove, isAbove) {
        case (nil, true), (false, true):
            return .started
        case (true, true):
            return .continued
        case (true, false):
            return .ended
        default:
            return .none
        }
    }
}
