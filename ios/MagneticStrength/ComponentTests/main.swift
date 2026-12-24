import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let same = FieldDelta.compare(
    phoneNorth: 20,
    phoneEast: 2,
    phoneDown: 40,
    modelNorth: 20,
    modelEast: 2,
    modelDown: 40
)
expect(same.rms == 0, "matching components give a zero delta")
expect(same.maxComponent == 0, "matching components give a zero max")

let shifted = FieldDelta.compare(
    phoneNorth: 23,
    phoneEast: 2,
    phoneDown: 40,
    modelNorth: 20,
    modelEast: 2,
    modelDown: 40
)
let expected = (9.0 / 3.0).squareRoot()
expect(abs(shifted.rms - expected) < 1e-12, "delta is the RMS of the component differences")
expect(shifted.maxComponent == 3, "max component keeps the largest signed difference")

let mixed = FieldDelta.compare(
    phoneNorth: 21,
    phoneEast: -2,
    phoneDown: 43,
    modelNorth: 20,
    modelEast: 2,
    modelDown: 40
)
expect(mixed.maxComponent == -4, "max component keeps the largest signed difference")

let overhead = ISSGeometry.elevationDegrees(
    observerLatitude: 47.62,
    observerLongitude: -122.35,
    observerAltitudeM: 0,
    issLatitude: 47.62,
    issLongitude: -122.35,
    issAltitudeKm: 420
)
expect(overhead > 89, "the ISS directly overhead is near 90 degrees")
expect(ISSGeometry.isAbove(elevationDegrees: overhead), "an overhead pass counts as above the iPhone")
expect(
    ISSGeometry.aboveChoices == [0, 1, 2, 3, 4, 5],
    "the ISS angle menu runs from 0 to 5 in steps of 1"
)
expect(ISSGeometry.sanitizedAboveDegrees(0) == 0, "0 degrees stays on the menu")
expect(ISSGeometry.sanitizedAboveDegrees(5) == 5, "5 degrees stays on the menu")
expect(ISSGeometry.sanitizedAboveDegrees(3) == 3, "3 degrees stays on the menu")
expect(ISSGeometry.sanitizedAboveDegrees(-1) == 5, "a negative angle falls back to 5")
expect(ISSGeometry.sanitizedAboveDegrees(10) == 5, "an angle outside the menu falls back to 5")
expect(
    ISSGeometry.isAbove(elevationDegrees: 3, thresholdDegrees: 2),
    "a station above the chosen angle counts as above"
)
expect(
    !ISSGeometry.isAbove(elevationDegrees: 1, thresholdDegrees: 2),
    "a station below the chosen angle is not above"
)
expect(
    ISSGeometry.isAbove(elevationDegrees: 2, thresholdDegrees: 2),
    "the chosen angle itself counts as above"
)
expect(
    !ISSGeometry.isAbove(elevationDegrees: -1, thresholdDegrees: 0),
    "a negative elevation stays below a 0 degree threshold"
)

let opposite = ISSGeometry.elevationDegrees(
    observerLatitude: 47.62,
    observerLongitude: -122.35,
    observerAltitudeM: 0,
    issLatitude: -47.62,
    issLongitude: 57.65,
    issAltitudeKm: 420
)
expect(opposite < 0, "the ISS on the far side of Earth is below the horizon")
expect(!ISSGeometry.isAbove(elevationDegrees: opposite), "a station below the horizon is not above the iPhone")

expect(
    ISSPassLog.event(wasAbove: nil, isAbove: true) == .started,
    "opening the app while the ISS is already up starts a pass"
)
expect(
    ISSPassLog.event(wasAbove: nil, isAbove: false) == .none,
    "the first check below 10 degrees is not a pass"
)
expect(
    ISSPassLog.event(wasAbove: false, isAbove: true) == .started,
    "rising through 10 degrees starts a pass"
)
expect(
    ISSPassLog.event(wasAbove: true, isAbove: true) == .continued,
    "staying above 10 degrees continues the same pass"
)
expect(
    ISSPassLog.event(wasAbove: true, isAbove: false) == .ended,
    "dropping below 10 degrees ends the pass"
)
expect(
    ISSPassLog.event(wasAbove: false, isAbove: false) == .none,
    "staying below 10 degrees is not a pass"
)

print("Component tests passed")
