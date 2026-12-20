import Foundation

/// Decides when a movement log should store another row.
/// Location is the source of truth: a trip across town has to keep
/// writing new coordinates even if the phone is locked.
enum RecordingPolicy {
    static let minimumMoveMeters = 20.0
    static let preferredAccuracyMeters = 100.0
    static let motionInterval: TimeInterval = 15
    static let motionMagnitude = 0.2
    static let maximumLocationAge: TimeInterval = 60

    /// Record when the phone has moved far enough that the new fix is
    /// meaningfully different from the last stored row.
    /// A coarse fix is kept only after the phone has moved at least as
    /// far as the reported uncertainty, so a long trip still lands.
    static func shouldRecordLocation(
        accuracy: Double,
        movedMeters: Double?,
        secondsSinceLastSample: TimeInterval
    ) -> Bool {
        guard accuracy >= 0 else { return false }
        guard secondsSinceLastSample >= 0 else { return false }
        let moved = movedMeters ?? .infinity
        if accuracy > preferredAccuracyMeters {
            return moved >= accuracy
        }
        return moved >= minimumMoveMeters
    }

    /// Motion may fill a gap while the app is open, but only with a
    /// fresh coordinate. A stale fix would hide that the phone moved.
    static func shouldRecordMotion(
        magnitude: Double,
        secondsSinceLastSample: TimeInterval,
        locationAge: TimeInterval
    ) -> Bool {
        magnitude >= motionMagnitude
            && secondsSinceLastSample >= motionInterval
            && locationAge >= 0
            && locationAge <= maximumLocationAge
    }
}
