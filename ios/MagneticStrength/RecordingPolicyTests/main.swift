import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

func movedFarEnough(_ meters: Double, accuracy: Double = 10) -> Bool {
    RecordingPolicy.shouldRecordLocation(
        accuracy: accuracy,
        movedMeters: meters,
        secondsSinceLastSample: 30
    )
}

expect(
    RecordingPolicy.shouldRecordLocation(accuracy: 12, movedMeters: nil, secondsSinceLastSample: 0),
    "the first valid fix is stored"
)
expect(
    !RecordingPolicy.shouldRecordLocation(accuracy: -1, movedMeters: nil, secondsSinceLastSample: 0),
    "an invalid fix is ignored"
)
expect(!movedFarEnough(8), "a short walk under 20 metres is not a new row")
expect(movedFarEnough(20), "about 20 metres stores a row")
expect(movedFarEnough(1500), "moving to another place stores a row")
expect(
    !RecordingPolicy.shouldRecordLocation(accuracy: 450, movedMeters: 80, secondsSinceLastSample: 30),
    "a coarse fix is ignored until the phone has moved past the uncertainty"
)
expect(
    RecordingPolicy.shouldRecordLocation(accuracy: 450, movedMeters: 1200, secondsSinceLastSample: 30),
    "a coarse fix is stored after a long move"
)
expect(
    RecordingPolicy.shouldRecordMotion(magnitude: 0.4, secondsSinceLastSample: 16, locationAge: 5),
    "motion stores a row when the coordinate is fresh"
)
expect(
    !RecordingPolicy.shouldRecordMotion(magnitude: 0.4, secondsSinceLastSample: 16, locationAge: 180),
    "motion does not store a stale coordinate"
)
expect(
    !RecordingPolicy.shouldRecordMotion(magnitude: 0.05, secondsSinceLastSample: 16, locationAge: 5),
    "small motion is ignored"
)

print("RecordingPolicy tests passed")
